//
//  ConcurrencyAndLifecycleBugTests.mm
//  NNPlaygroundTests
//
//  并发与生命周期已知缺陷复现测试（TDD 红灯基线）
//

#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

#include <atomic>
#include <cstdint>
#include <vector>

#import "../NNPlayground/Network.h"
#import "../NNPlayground/MBProgressHUD.h"

// 来自宿主 App (ViewController.mm) 的全局符号，通过 BUNDLE_LOADER=$(TEST_HOST) 链接。
extern Network *network;
extern NSLock *networkLock;
extern int layers;
extern bool always;
extern bool discretize;
extern int bigOutputImageWidth;
extern unsigned int *outputBitmap;
extern UIImage *bigOutputImage;
extern MBProgressHUD *hud;

@protocol NNPConcurrencyTestViewController <NSObject>
- (void)runNN:(id)sender;
- (void)oneStep:(id)sender;
- (void)onestep;
- (void)train;
- (void)getHeatData;
- (void)generateBigOutputImage;
- (void)imageSavedToPhotosAlbum:(UIImage *)image
       didFinishSavingWithError:(NSError *)error
                    contextInfo:(void *)contextInfo;
@end

typedef void (*NNPVoidMethodIMP)(id, SEL);

// testRapidRunToggleDoesNotSpawnOverlappingTrainLoops 使用的 swizzle 状态
static NNPVoidMethodIMP gOriginalTrainIMP = NULL;
static std::atomic<int> gActiveTrainLoops(0);
static std::atomic<int> gMaxConcurrentTrainLoops(0);
static std::atomic<int> gTotalTrainEntries(0);

static void NNPSwizzledTrain(id self, SEL _cmd) {
    int current = gActiveTrainLoops.fetch_add(1, std::memory_order_acq_rel) + 1;
    gTotalTrainEntries.fetch_add(1, std::memory_order_relaxed);
    int prevMax = gMaxConcurrentTrainLoops.load(std::memory_order_relaxed);
    while (current > prevMax &&
           !gMaxConcurrentTrainLoops.compare_exchange_weak(prevMax, current, std::memory_order_acq_rel)) {
    }
    NNPVoidMethodIMP orig = gOriginalTrainIMP;
    if (orig != NULL) {
        orig(self, _cmd);
    }
    gActiveTrainLoops.fetch_sub(1, std::memory_order_acq_rel);
}

// testOneStepDoesNotRunHeavyHeatDataSynchronouslyOnMainThread 使用的 swizzle 状态
static NNPVoidMethodIMP gOriginalGetHeatDataIMP = NULL;
static std::atomic<bool> gInsideOneStepCall(false);
static std::atomic<bool> gHeatDataRanSyncOnMainDuringOneStep(false);
static std::atomic<int> gHeatDataCallCount(0);
static std::atomic<int> gActiveGetHeatDataCalls(0);

static void NNPSwizzledGetHeatData(id self, SEL _cmd) {
    gActiveGetHeatDataCalls.fetch_add(1, std::memory_order_acq_rel);
    gHeatDataCallCount.fetch_add(1, std::memory_order_relaxed);
    if (gInsideOneStepCall.load(std::memory_order_acquire) && [NSThread isMainThread]) {
        gHeatDataRanSyncOnMainDuringOneStep.store(true, std::memory_order_release);
    }
    NNPVoidMethodIMP orig = gOriginalGetHeatDataIMP;
    if (orig != NULL) {
        orig(self, _cmd);
    }
    gActiveGetHeatDataCalls.fetch_sub(1, std::memory_order_acq_rel);
}

@interface ConcurrencyAndLifecycleBugTests : XCTestCase
@end

@implementation ConcurrencyAndLifecycleBugTests

#pragma mark - 通用辅助

- (UIViewController *)hostViewController {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow && window.rootViewController != nil) {
                return window.rootViewController;
            }
        }
    }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIViewController *root = ((UIWindowScene *)scene).windows.firstObject.rootViewController;
        if (root != nil) {
            return root;
        }
    }
    XCTFail(@"未找到测试宿主根控制器");
    return nil;
}

- (void)pumpMainRunLoopFor:(NSTimeInterval)seconds {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

- (void)flushMainQueueWithTimeout:(NSTimeInterval)timeout {
    __block BOOL flushed = NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        flushed = YES;
    });
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (!flushed && [deadline timeIntervalSinceNow] > 0) {
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                 beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
}

- (void)stopTrainingAndDrainOnController:(UIViewController *)controller {
    always = false;
    id runButton = [controller valueForKey:@"runButton"];
    if (runButton != nil) {
        [runButton setValue:@YES forKey:@"isRunButton"];
    }
    [self pumpMainRunLoopFor:0.05];
    [networkLock lock];
    [networkLock unlock];
    [self flushMainQueueWithTimeout:1.0];
}

- (UIImage *)renderImageOfView:(UIView *)view {
    if (view == nil || CGRectIsEmpty(view.bounds)) {
        return nil;
    }
    [view layoutIfNeeded];
    [CATransaction flush];
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 2.0;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithBounds:view.bounds format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *rendererContext) {
        BOOL drew = [view drawViewHierarchyInRect:view.bounds afterScreenUpdates:YES];
        if (!drew) {
            [view.layer renderInContext:rendererContext.CGContext];
        }
    }];
}

- (void)attachPNGImage:(UIImage *)image named:(NSString *)name {
    if (image == nil) {
        return;
    }
    XCTAttachment *attachment = [XCTAttachment attachmentWithImage:image];
    attachment.name = name;
    attachment.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:attachment];
}

- (void)setUp {
    [super setUp];
    initColor();
    UIViewController *host = [self hostViewController];
    if (host != nil) {
        [self stopTrainingAndDrainOnController:host];
    }
}

- (void)tearDown {
    UIViewController *host = [self hostViewController];
    if (host != nil) {
        [self stopTrainingAndDrainOnController:host];
    }
    [super tearDown];
}

#pragma mark - 1. 应用失活或进入后台时应自动暂停训练

- (void)testTrainingPausesWhenAppResignsActiveOrEntersBackground {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);
    id runButton = [host valueForKey:@"runButton"];
    XCTAssertNotNil(runButton, @"未获取到宿主 ViewController 的 runButton");

    @try {
        always = false;
        [runButton setValue:@YES forKey:@"isRunButton"];

        [(id<NNPConcurrencyTestViewController>)host runNN:runButton];
        XCTAssertTrue(always, @"点击运行后全局训练状态 always 应为 true");
        XCTAssertFalse([[runButton valueForKey:@"isRunButton"] boolValue],
                       @"点击运行后运行按钮应切换为暂停态");

        [self pumpMainRunLoopFor:0.03];

        UIApplication *app = UIApplication.sharedApplication;
        id<UIApplicationDelegate> appDelegate = app.delegate;
        if ([appDelegate respondsToSelector:@selector(applicationWillResignActive:)]) {
            [appDelegate applicationWillResignActive:app];
        }
        if ([appDelegate respondsToSelector:@selector(applicationDidEnterBackground:)]) {
            [appDelegate applicationDidEnterBackground:app];
        }

        UIWindowScene *windowScene = host.view.window.windowScene;
        if (windowScene != nil && [windowScene.delegate respondsToSelector:@selector(sceneWillResignActive:)]) {
            [windowScene.delegate sceneWillResignActive:windowScene];
        }

        [[NSNotificationCenter defaultCenter] postNotificationName:UIApplicationWillResignActiveNotification
                                                            object:app];
        if (windowScene != nil) {
            [[NSNotificationCenter defaultCenter] postNotificationName:UISceneWillDeactivateNotification
                                                                object:windowScene];
        }

        [self pumpMainRunLoopFor:0.08];
        [self flushMainQueueWithTimeout:1.0];

        XCTAssertFalse(always,
                       @"应用失活或进入后台后应自动停止后台训练循环，避免在后台持续空转耗电");
        XCTAssertTrue([[runButton valueForKey:@"isRunButton"] boolValue],
                      @"应用失活或进入后台自动暂停训练后，运行按钮状态应同步恢复为可运行态");
    } @finally {
        [self stopTrainingAndDrainOnController:host];
    }
}

#pragma mark - 2. 快速连续切换运行按钮不应派生重叠训练循环

- (void)testRapidRunToggleDoesNotSpawnOverlappingTrainLoops {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);
    id runButton = [host valueForKey:@"runButton"];
    XCTAssertNotNil(runButton, @"未获取到宿主 ViewController 的 runButton");

    Method trainMethod = class_getInstanceMethod([host class], @selector(train));
    XCTAssertTrue(trainMethod != NULL, @"未找到 ViewController 的 train 方法");
    if (trainMethod == NULL) {
        return;
    }

    gActiveTrainLoops.store(0, std::memory_order_release);
    gMaxConcurrentTrainLoops.store(0, std::memory_order_release);
    gTotalTrainEntries.store(0, std::memory_order_release);
    gOriginalTrainIMP = (NNPVoidMethodIMP)method_getImplementation(trainMethod);
    method_setImplementation(trainMethod, (IMP)NNPSwizzledTrain);

    @try {
        always = false;
        [runButton setValue:@YES forKey:@"isRunButton"];

        // 连续快速触发 on -> off -> on，不做 8ms 等待
        id<NNPConcurrencyTestViewController> vc = (id<NNPConcurrencyTestViewController>)host;
        [vc runNN:runButton];
        [vc runNN:runButton];
        [vc runNN:runButton];

        // 让后台并发队列运行片刻，同时驱动主队列避免 UI 回调积压
        [self pumpMainRunLoopFor:0.15];

        int totalEntries = gTotalTrainEntries.load(std::memory_order_acquire);
        int maxConcurrent = gMaxConcurrentTrainLoops.load(std::memory_order_acquire);

        XCTAssertGreaterThanOrEqual(totalEntries, 1, @"启动训练后 train 循环至少应进入一次");
        XCTAssertLessThanOrEqual(maxConcurrent, 1,
                                 @"快速连续切换 runNN: 不应同时派生多个重叠运行的 train 循环（实测最大并发数：%d）",
                                 maxConcurrent);
    } @finally {
        always = false;
        [runButton setValue:@YES forKey:@"isRunButton"];

        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
        while (gActiveTrainLoops.load(std::memory_order_acquire) > 0 &&
               [deadline timeIntervalSinceNow] > 0) {
            [self pumpMainRunLoopFor:0.01];
        }

        if (gOriginalTrainIMP != NULL) {
            method_setImplementation(trainMethod, (IMP)gOriginalTrainIMP);
            gOriginalTrainIMP = NULL;
        }
        [self stopTrainingAndDrainOnController:host];
    }
}

#pragma mark - 3. 导出 512x512 大图应遵循 discretize 离散化开关

- (void)testBigOutputImageHonorsDiscretizeFlag {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);

    bool originalDiscretize = discretize;
    MBProgressHUD *previousHud = hud;

    @try {
        initColor();
        unsigned int positiveColorValue = getColor(1.0);
        unsigned int negativeColorValue = getColor(-1.0);
        XCTAssertNotEqual(positiveColorValue, negativeColorValue,
                          @"离散化正负两端的基准颜色不应相同");

        discretize = true;
        [(id<NNPConcurrencyTestViewController>)host getHeatData];
        [self flushMainQueueWithTimeout:1.0];
        // 等待 backgroundLayer.contents 默认 0.25s 隐式动画完成，并用模型层渲染抓取真实二值离散画面
        [self pumpMainRunLoopFor:0.35];

        UIView *heatMap = [host valueForKey:@"heatMap"];
        [heatMap layoutIfNeeded];
        [CATransaction flush];
        UIGraphicsImageRendererFormat *heatFormat = [UIGraphicsImageRendererFormat defaultFormat];
        heatFormat.scale = 2.0;
        heatFormat.opaque = YES;
        UIGraphicsImageRenderer *heatRenderer = [[UIGraphicsImageRenderer alloc] initWithBounds:heatMap.bounds
                                                                                         format:heatFormat];
        UIImage *screenHeatImage = [heatRenderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [heatMap.layer renderInContext:ctx.CGContext];
        }];
        [self attachPNGImage:screenHeatImage named:@"bug-discretize-screen.png"];

        [(id<NNPConcurrencyTestViewController>)host generateBigOutputImage];
        [self flushMainQueueWithTimeout:1.0];

        [self attachPNGImage:bigOutputImage named:@"bug-discretize-export.png"];

        XCTAssertNotNil(bigOutputImage, @"generateBigOutputImage 应生成非空输出图像");
        XCTAssertEqual(bigOutputImageWidth, 512, @"导出大图边长应为 512");
        XCTAssertTrue(outputBitmap != NULL, @"outputBitmap 缓冲区不应为空");

        size_t totalPixels = (size_t)bigOutputImageWidth * (size_t)bigOutputImageWidth;
        size_t nonDiscreteCount = 0;
        unsigned int firstUnexpectedPixel = 0;
        for (size_t i = 0; i < totalPixels; i++) {
            unsigned int pixel = outputBitmap[i];
            if (pixel != positiveColorValue && pixel != negativeColorValue) {
                if (nonDiscreteCount == 0) {
                    firstUnexpectedPixel = pixel;
                }
                nonDiscreteCount++;
            }
        }

        XCTAssertEqual(nonDiscreteCount, (size_t)0,
                       @"开启 discretize 后导出 512x512 大图的所有像素均应严格等于 getColor(1) 或 getColor(-1)，不应输出连续过渡色（发现 %zu/%zu 个非离散像素，首个异常像素=0x%08x，期望 0x%08x 或 0x%08x）",
                       nonDiscreteCount, totalPixels, firstUnexpectedPixel, positiveColorValue, negativeColorValue);
    } @finally {
        discretize = originalDiscretize;
        [(id<NNPConcurrencyTestViewController>)host getHeatData];
        if (hud != nil && hud != previousHud) {
            [hud hideAnimated:NO];
        }
        hud = previousHud;
        [self flushMainQueueWithTimeout:1.0];
    }
}

#pragma mark - 4. 保存相册失败提示应使用友好本地化文案而非 NSError.description

- (void)testSavePhotoErrorUsesLocalizedMessageNotRawDescription {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);

    MBProgressHUD *previousHud = hud;
    MBProgressHUD *testHud = nil;

    @try {
        testHud = [MBProgressHUD showHUDAddedTo:host.view animated:NO];
        testHud.mode = MBProgressHUDModeAnnularDeterminate;
        testHud.progress = 1.0f;
        hud = testHud;

        NSString *customDomain = @"NNPlaygroundMockPhotosErrorDomain";
        NSError *mockError = [NSError errorWithDomain:customDomain
                                                 code:3311
                                             userInfo:@{
            NSLocalizedDescriptionKey: @"无法访问系统相册"
        }];

        [(id<NNPConcurrencyTestViewController>)host imageSavedToPhotosAlbum:nil
                                                   didFinishSavingWithError:mockError
                                                                contextInfo:NULL];
        [self flushMainQueueWithTimeout:2.0];

        [testHud setNeedsLayout];
        [testHud layoutIfNeeded];
        UIView *captureRoot = host.view.window ?: host.view;
        [self attachPNGImage:[self renderImageOfView:captureRoot] named:@"bug-save-error-hud.png"];

        NSString *displayedText = testHud.label.text;
        XCTAssertGreaterThan(displayedText.length, (NSUInteger)0,
                             @"保存相册失败时 HUD 应显示非空提示文案");
        XCTAssertNotEqualObjects(displayedText, [mockError description],
                                 @"保存相册失败提示不应直接展示 NSError.description 原始调试文本（当前文案：%@）",
                                 displayedText);
        XCTAssertFalse([displayedText containsString:@"Error Domain="],
                       @"保存相册失败提示不应包含原始 \"Error Domain=\" 调试前缀（当前文案：%@）",
                       displayedText);
        XCTAssertFalse([displayedText containsString:customDomain],
                       @"保存相册失败提示不应直接暴露内部错误域（当前文案：%@）",
                       displayedText);
        XCTAssertFalse([displayedText containsString:@"UserInfo="],
                       @"保存相册失败提示不应暴露原始 UserInfo 字典信息（当前文案：%@）",
                       displayedText);
    } @finally {
        if (testHud != nil) {
            [testHud hideAnimated:NO];
        }
        [MBProgressHUD hideHUDForView:host.view animated:NO];
        hud = previousHud;
        [self flushMainQueueWithTimeout:1.0];
    }
}

#pragma mark - 5. getHeatData 应在持锁期间生成不可变快照，防止解锁后数据竞争

- (void)testHeatDataCreatesImmutableSnapshotUnderLock {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);

    UIView *heatMap = [host valueForKey:@"heatMap"];
    CALayer *backgroundLayer = [heatMap valueForKey:@"backgroundLayer"];
    XCTAssertNotNil(backgroundLayer, @"未获取到 heatMap.backgroundLayer");

    @try {
        // 先抓取一张正常的原始热力图作为前后对比证据
        [(id<NNPConcurrencyTestViewController>)host getHeatData];
        [self flushMainQueueWithTimeout:2.0];
        id beforeContents = backgroundLayer.contents;
        if (beforeContents != nil &&
            CFGetTypeID((__bridge CFTypeRef)beforeContents) == CGImageGetTypeID()) {
            UIImage *beforeImage = [UIImage imageWithCGImage:(__bridge CGImageRef)beforeContents];
            [self attachPNGImage:beforeImage named:@"bug-race-before.png"];
        }

        backgroundLayer.contents = nil;

        // 从后台队列调用 getHeatData，同时主线程在信号量上阻塞，
        // 保证 getHeatData 派发到主队列的 UI 更新块在解锁后才执行。
        dispatch_semaphore_t bgFinished = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            [(id<NNPConcurrencyTestViewController>)host getHeatData];
            dispatch_semaphore_signal(bgFinished);
        });

        long waitResult = dispatch_semaphore_wait(bgFinished,
                                                  dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)));
        XCTAssertEqual(waitResult, 0L, @"后台队列执行 getHeatData 超时（可能存在主线程同步等待死锁）");
        if (waitResult != 0L) {
            return;
        }

        // getHeatData 已返回且释放 networkLock，但主队列尚未执行 UI 回调：
        // 此时覆写 outputNode->outputBitmap 为高饱和品红哨兵色（R=255, G=0, B=255，
        // 而合法热力色调色板的 G 通道始终 >= 167，不可能误命中）。
        const unsigned int sentinelColor = 0x00FF00FFu;
        [networkLock lock];
        Node *outputNode = (*network->network[layers - 1])[0];
        size_t pixelCount = (size_t)outputNode->imageWidth * (size_t)outputNode->imageWidth;
        for (size_t i = 0; i < pixelCount; i++) {
            outputNode->outputBitmap[i] = sentinelColor;
        }
        [networkLock unlock];

        // 放行主队列，执行 getHeatData 派发的图层更新块
        [self flushMainQueueWithTimeout:2.0];

        id contents = backgroundLayer.contents;
        XCTAssertNotNil(contents, @"放行主队列后 heatMap.backgroundLayer.contents 应已更新");
        if (contents == nil) {
            return;
        }
        XCTAssertEqual(CFGetTypeID((__bridge CFTypeRef)contents), CGImageGetTypeID(),
                       @"heatMap.backgroundLayer.contents 应为 CGImageRef");

        CGImageRef cgImage = (__bridge CGImageRef)contents;
        [self attachPNGImage:[UIImage imageWithCGImage:cgImage] named:@"bug-race-corrupted.png"];

        size_t imgWidth = CGImageGetWidth(cgImage);
        size_t imgHeight = CGImageGetHeight(cgImage);
        XCTAssertGreaterThan(imgWidth, (size_t)0);
        XCTAssertGreaterThan(imgHeight, (size_t)0);

        std::vector<uint8_t> rgba(imgWidth * imgHeight * 4, 0);
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx = CGBitmapContextCreate(rgba.data(),
                                                 imgWidth,
                                                 imgHeight,
                                                 8,
                                                 imgWidth * 4,
                                                 colorSpace,
                                                 kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(colorSpace);
        XCTAssertTrue(ctx != NULL, @"应能创建位图上下文解析热力图内容");
        if (ctx != NULL) {
            CGContextDrawImage(ctx, CGRectMake(0, 0, (CGFloat)imgWidth, (CGFloat)imgHeight), cgImage);
            CGContextRelease(ctx);
        }

        size_t sentinelPixelHits = 0;
        for (size_t i = 0; i < imgWidth * imgHeight; i++) {
            uint8_t r = rgba[i * 4 + 0];
            uint8_t g = rgba[i * 4 + 1];
            uint8_t b = rgba[i * 4 + 2];
            if (r > 240 && g < 15 && b > 240) {
                sentinelPixelHits++;
            }
        }

        XCTAssertEqual(sentinelPixelHits, (size_t)0,
                       @"getHeatData 应在持有 networkLock 期间创建不可变图像快照；解锁后修改 outputBitmap 不应污染主线程渲染出的热力图（检出 %zu/%zu 个解锁后写入的哨兵像素）",
                       sentinelPixelHits, imgWidth * imgHeight);
    } @finally {
        [(id<NNPConcurrencyTestViewController>)host getHeatData];
        [self flushMainQueueWithTimeout:2.0];
    }
}

#pragma mark - 6. 单步训练 oneStep: 不应在主线程同步执行 100x100 热力图重计算

- (void)testOneStepDoesNotRunHeavyHeatDataSynchronouslyOnMainThread {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);
    XCTAssertTrue([NSThread isMainThread], @"本测试应在主线程发起 oneStep:");

    Method heatMethod = class_getInstanceMethod([host class], @selector(getHeatData));
    XCTAssertTrue(heatMethod != NULL, @"未找到 ViewController 的 getHeatData 方法");
    if (heatMethod == NULL) {
        return;
    }

    gInsideOneStepCall.store(false, std::memory_order_release);
    gHeatDataRanSyncOnMainDuringOneStep.store(false, std::memory_order_release);
    gHeatDataCallCount.store(0, std::memory_order_release);
    gActiveGetHeatDataCalls.store(0, std::memory_order_release);
    gOriginalGetHeatDataIMP = (NNPVoidMethodIMP)method_getImplementation(heatMethod);
    method_setImplementation(heatMethod, (IMP)NNPSwizzledGetHeatData);

    @try {
        gInsideOneStepCall.store(true, std::memory_order_release);
        [(id<NNPConcurrencyTestViewController>)host oneStep:nil];
        gInsideOneStepCall.store(false, std::memory_order_release);

        // 若修复后改为异步后台执行，短暂等待其触发 getHeatData 并完成
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1.0];
        while ((gHeatDataCallCount.load(std::memory_order_acquire) == 0 ||
                gActiveGetHeatDataCalls.load(std::memory_order_acquire) > 0) &&
               [deadline timeIntervalSinceNow] > 0) {
            [self pumpMainRunLoopFor:0.01];
        }

        XCTAssertGreaterThanOrEqual(gHeatDataCallCount.load(std::memory_order_acquire), 1,
                                    @"执行 oneStep: 后应触发热力图刷新");
        XCTAssertFalse(gHeatDataRanSyncOnMainDuringOneStep.load(std::memory_order_acquire),
                       @"主线程点击 oneStep: 不应同步在主线程执行 100x100 的 getHeatData 重计算，避免阻塞 UI 渲染");
    } @finally {
        gInsideOneStepCall.store(false, std::memory_order_release);
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
        while (gActiveGetHeatDataCalls.load(std::memory_order_acquire) > 0 &&
               [deadline timeIntervalSinceNow] > 0) {
            [self pumpMainRunLoopFor:0.01];
        }
        [networkLock lock];
        [networkLock unlock];
        if (gOriginalGetHeatDataIMP != NULL) {
            method_setImplementation(heatMethod, (IMP)gOriginalGetHeatDataIMP);
            gOriginalGetHeatDataIMP = NULL;
        }
        [self flushMainQueueWithTimeout:1.0];
    }
}

@end
