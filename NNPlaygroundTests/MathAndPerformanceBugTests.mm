//
//  MathAndPerformanceBugTests.mm
//  NNPlaygroundTests
//

#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <cmath>
#include <vector>

// 宿主二进制（BUNDLE_LOADER=$(TEST_HOST)）导出的全局状态与数据集函数
extern double *rawy;
extern double *trainx1;
extern double *trainx2;
extern double *trainy;
extern double *testx1;
extern double *testx2;
extern double *testy;
extern int trainNum;
extern int testNum;
extern bool always;
extern int speed;
extern double lastEpochTime;
extern double lastTrainTime;
extern int epoch;
extern int lastEpoch;
extern double trainLoss;
extern double testLoss;
extern bool isShowTestData;
extern void dataset_twoGaussData();

static const int kDatasetSampleCount = 500;

@protocol LossViewBugTesting <NSObject>
@property (nonatomic, copy) NSArray<NSNumber *> *train;
@property (nonatomic, copy) NSArray<NSNumber *> *test;
- (void)addLoss:(double)a b:(double)b;
- (void)clearData;
@end

@protocol HeatMapViewBugTesting <NSObject>
@property (nonatomic, strong) CALayer *backgroundLayer;
@property (nonatomic, strong) CALayer *dataLayer;
- (void)setData:(double *)x1 x2:(double *)x2 y:(double *)y size:(NSInteger)size;
- (void)setTestData:(double *)x1 x2:(double *)x2 y:(double *)y size:(NSInteger)size;
@end

@protocol RunButtonBugTesting <NSObject>
@property (nonatomic) BOOL isRunButton;
@end

@protocol ViewControllerBugTesting <NSObject>
- (void)runNN:(id)sender;
- (void)onestep;
- (void)updateDataset;
- (void)resetNetwork;
- (void)updateLabel;
@end

static NSInteger gTrackedResetNetworkCount = 0;
static __weak id gTrackedViewController = nil;
static void (*gOriginalResetNetworkIMP)(id, SEL) = nullptr;

static void CountingResetNetworkIMP(id self, SEL _cmd) {
    if (self == gTrackedViewController) {
        gTrackedResetNetworkCount++;
    }
    if (gOriginalResetNetworkIMP != nullptr) {
        gOriginalResetNetworkIMP(self, _cmd);
    }
}

@interface MathAndPerformanceBugTests : XCTestCase
@end

@implementation MathAndPerformanceBugTests

- (UIViewController *)hostViewController {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow && window.rootViewController != nil) {
                return window.rootViewController;
            }
        }
    }
    XCTFail(@"未找到测试宿主视图控制器");
    return nil;
}

- (void)drainMainQueue {
    XCTestExpectation *exp = [self expectationWithDescription:@"等待主队列异步任务完成"];
    dispatch_async(dispatch_get_main_queue(), ^{
        [exp fulfill];
    });
    [self waitForExpectations:@[exp] timeout:5.0];
}

// 1. LossView 长时间训练后应限制历史长度，避免数组无限增长
- (void)testLossViewCapsHistoryLength {
    Class lossClass = NSClassFromString(@"NNPlayground.LossView");
    XCTAssertNotNil(lossClass, @"未找到 NNPlayground.LossView 类");

    UIView<LossViewBugTesting> *lossView = [[lossClass alloc] initWithFrame:CGRectMake(0, 0, 160, 80)];
    XCTAssertNotNil(lossView);

    const NSUInteger totalSamples = 10000;
    for (NSUInteger i = 0; i < totalSamples; i++) {
        double trainVal = 1.0 / (double)(i + 1);
        double testVal = 1.2 / (double)(i + 1);
        [lossView addLoss:trainVal b:testVal];
    }

    NSUInteger trainCount = lossView.train.count;
    NSUInteger testCount = lossView.test.count;
    XCTAssertGreaterThan(trainCount, 0U, @"连续追加损失后 train 历史不应为空");
    XCTAssertEqual(trainCount, testCount, @"train 与 test 损失历史长度应保持一致");
    XCTAssertLessThanOrEqual(trainCount, 2000U,
                             @"LossView 应限制训练损失历史长度不超过 2000，当前为 %lu（无限增长将持续占用内存）",
                             (unsigned long)trainCount);
    XCTAssertLessThanOrEqual(testCount, 2000U,
                             @"LossView 应限制测试损失历史长度不超过 2000，当前为 %lu（无限增长将持续占用内存）",
                             (unsigned long)testCount);
}

// 2. FPS 计算不应因 (int) 强转截断亚秒精度，且在非正或极小时间差下不应出现负值或溢出
- (void)testFpsCalculationAvoidsTruncatedTimestampAndZeroDivision {
    UIViewController *vc = [self hostViewController];
    XCTAssertNotNil(vc);
    id<ViewControllerBugTesting> target = (id<ViewControllerBugTesting>)vc;
    UIButton<RunButtonBugTesting> *runButton = (UIButton<RunButtonBugTesting> *)[vc valueForKey:@"runButton"];
    UIView<LossViewBugTesting> *lossView = (UIView<LossViewBugTesting> *)[vc valueForKey:@"lossView"];
    XCTAssertNotNil(runButton, @"未获取到宿主 ViewController.runButton");
    XCTAssertNotNil(lossView, @"未获取到宿主 ViewController.lossView");

    bool savedAlways = always;
    BOOL savedIsRunButton = runButton.isRunButton;
    double savedLastEpochTime = lastEpochTime;
    double savedLastTrainTime = lastTrainTime;
    int savedSpeed = speed;
    int savedEpoch = epoch;
    int savedLastEpoch = lastEpoch;
    double savedTrainLoss = trainLoss;
    double savedTestLoss = testLoss;
    NSArray<NSNumber *> *savedTrainHistory = [lossView.train copy];
    NSArray<NSNumber *> *savedTestHistory = [lossView.test copy];

    @try {
        // 阶段一：等待进入当前整秒的 [0.15, 0.65] 区间，确保相隔 50ms 的两次 runNN: 位于同一整秒内。
        double wallNow = [NSDate date].timeIntervalSince1970;
        double frac = wallNow - floor(wallNow);
        if (frac < 0.15) {
            [NSThread sleepForTimeInterval:(0.16 - frac)];
        } else if (frac > 0.65) {
            [NSThread sleepForTimeInterval:(1.16 - frac)];
        }

        // 推后 lastTrainTime，防止后台 train 线程在读取前调用 onestep 改写 lastEpochTime。
        lastTrainTime = [NSDate date].timeIntervalSince1970 + 10.0;
        runButton.isRunButton = YES;
        [target runNN:runButton];
        double firstInitTime = lastEpochTime;
        always = false;
        [NSThread sleepForTimeInterval:0.05];

        lastTrainTime = [NSDate date].timeIntervalSince1970 + 10.0;
        runButton.isRunButton = YES;
        [target runNN:runButton];
        double secondInitTime = lastEpochTime;
        always = false;
        [NSThread sleepForTimeInterval:0.02];

        double initDelta = secondInitTime - firstInitTime;
        XCTAssertGreaterThan(initDelta, 0.02,
                             @"runNN: 相隔 50ms 初始化的 lastEpochTime 应保留亚秒精度（两次差值 %.6fs，疑似 (int) 强转截断小数部分）",
                             initDelta);

        // 阶段二：验证 onestep 在时间差非正时 speed 保持非负且在合理范围内。
        [target onestep];
        double baselineEpochTime = lastEpochTime;

        lastEpochTime = baselineEpochTime + 0.5;
        [target onestep];
        int speedWithNonPositiveDt = speed;
        XCTAssertGreaterThanOrEqual(speedWithNonPositiveDt, 0,
                                    @"onestep 在时间差非正时计算的 speed 不应为负数或溢出，当前为 %d",
                                    speedWithNonPositiveDt);
        XCTAssertLessThanOrEqual(speedWithNonPositiveDt, 10000,
                                 @"onestep 在时间差非正时计算的 speed 应限制在 10000 以内，当前为 %d",
                                 speedWithNonPositiveDt);

        // 阶段三：验证 onestep 在极小时间差（零样本连续步进）下 speed 不越界或溢出。
        int savedTrainNum = trainNum;
        int savedTestNum = testNum;
        @try {
            trainNum = 0;
            testNum = 0;
            double t0 = CACurrentMediaTime();
            [target onestep];
            double stepElapsed = CACurrentMediaTime() - t0;
            lastEpochTime += stepElapsed;

            [target onestep];
            int speedWithTinyDt = speed;
            XCTAssertGreaterThanOrEqual(speedWithTinyDt, 0,
                                        @"onestep 在极小时间差下计算的 speed 不应为负数或溢出，当前为 %d",
                                        speedWithTinyDt);
            XCTAssertLessThanOrEqual(speedWithTinyDt, 10000,
                                     @"onestep 在极小时间差下计算的 speed 应限制在 10000 以内，当前为 %d",
                                     speedWithTinyDt);
        } @finally {
            trainNum = savedTrainNum;
            testNum = savedTestNum;
        }
    } @finally {
        always = false;
        [NSThread sleepForTimeInterval:0.02];
        [self drainMainQueue];

        always = savedAlways;
        runButton.isRunButton = savedIsRunButton;
        lastEpochTime = savedLastEpochTime;
        lastTrainTime = savedLastTrainTime;
        speed = savedSpeed;
        epoch = savedEpoch;
        lastEpoch = savedLastEpoch;
        trainLoss = savedTrainLoss;
        testLoss = savedTestLoss;
        lossView.train = savedTrainHistory ?: @[];
        lossView.test = savedTestHistory ?: @[];
        [target updateLabel];
        [self drainMainQueue];
    }
}

// 3. 双高斯数据集正负两类样本应严格均衡（各 250 个）
- (void)testTwoGaussianDatasetHasBalancedClasses {
    UIViewController *vc = [self hostViewController];
    XCTAssertNotNil(vc);
    id<ViewControllerBugTesting> target = (id<ViewControllerBugTesting>)vc;

    @try {
        dataset_twoGaussData();
        int posCount = 0;
        int negCount = 0;
        for (int i = 0; i < kDatasetSampleCount; i++) {
            if (rawy[i] > 0) {
                posCount++;
            } else if (rawy[i] < 0) {
                negCount++;
            }
        }
        XCTAssertEqual(posCount + negCount, kDatasetSampleCount,
                       @"双高斯数据集应生成 %d 个有效二分类样本", kDatasetSampleCount);
        XCTAssertEqual(posCount, kDatasetSampleCount / 2,
                       @"双高斯数据集正类样本数应为 250，当前为 %d（负类 %d，疑似 i > DATA_NUM/2 边界偏移）",
                       posCount, negCount);
        XCTAssertEqual(negCount, kDatasetSampleCount / 2,
                       @"双高斯数据集负类样本数应为 250，当前为 %d（正类 %d，疑似 i > DATA_NUM/2 边界偏移）",
                       negCount, posCount);
    } @finally {
        [target updateDataset];
        [self drainMainQueue];
    }
}

// 4. HeatMapView 渲染 500 个样本点时不应创建上千个独立 CAShapeLayer
- (void)testHeatMapDataLayerDoesNotCreateHundredsOfSublayers {
    UIViewController *vc = [self hostViewController];
    XCTAssertNotNil(vc);
    UIView<HeatMapViewBugTesting> *heatMap = (UIView<HeatMapViewBugTesting> *)[vc valueForKey:@"heatMap"];
    XCTAssertNotNil(heatMap, @"未获取到宿主 ViewController.heatMap");

    const int sampleCount = 250;
    std::vector<double> tx1(sampleCount), tx2(sampleCount), ty(sampleCount);
    std::vector<double> vx1(sampleCount), vx2(sampleCount), vy(sampleCount);
    for (int i = 0; i < sampleCount; i++) {
        double coord = -0.8 + 1.6 * (double)i / (double)(sampleCount - 1);
        tx1[i] = coord;
        tx2[i] = ((i % 2) == 0) ? 0.4 : -0.4;
        ty[i] = ((i % 2) == 0) ? 1.0 : -1.0;

        vx1[i] = -coord;
        vx2[i] = ((i % 2) == 0) ? -0.3 : 0.3;
        vy[i] = ((i % 2) == 0) ? -1.0 : 1.0;
    }

    @try {
        [heatMap setData:tx1.data() x2:tx2.data() y:ty.data() size:(NSInteger)sampleCount];
        [heatMap setTestData:vx1.data() x2:vx2.data() y:vy.data() size:(NSInteger)sampleCount];

        NSUInteger sublayerCount = heatMap.dataLayer.sublayers.count;
        XCTAssertLessThanOrEqual(sublayerCount, 10U,
                                 @"HeatMapView 渲染 250 个训练点与 250 个测试点后，dataLayer 子图层数量应不超过 10，当前为 %lu（逐点创建独立 CAShapeLayer 导致离屏与合成开销激增）",
                                 (unsigned long)sublayerCount);
    } @finally {
        [heatMap setData:trainx1 x2:trainx2 y:trainy size:(NSInteger)trainNum];
        if (isShowTestData) {
            [heatMap setTestData:testx1 x2:testx2 y:testy size:(NSInteger)testNum];
        }
    }
}

// 5. HeatMapView 尺寸变化触发 layoutSubviews 时，backgroundLayer 与 dataLayer 的 frame 应同步更新为 bounds
- (void)testHeatMapSublayersSyncBoundsOnLayoutSubviews {
    Class heatMapClass = NSClassFromString(@"NNPlayground.HeatMapView");
    XCTAssertNotNil(heatMapClass, @"未找到 NNPlayground.HeatMapView 类");

    UIView *templateView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 160, 160)];
    NSError *archiveError = nil;
    NSData *archivedData = [NSKeyedArchiver archivedDataWithRootObject:templateView
                                                 requiringSecureCoding:NO
                                                                 error:&archiveError];
    XCTAssertNil(archiveError, @"归档模板视图失败: %@", archiveError);
    XCTAssertNotNil(archivedData);

    NSError *unarchiveError = nil;
    NSKeyedUnarchiver *unarchiver = [[NSKeyedUnarchiver alloc] initForReadingFromData:archivedData
                                                                                error:&unarchiveError];
    XCTAssertNil(unarchiveError, @"创建反归档器失败: %@", unarchiveError);
    unarchiver.requiresSecureCoding = NO;
    [unarchiver setClass:heatMapClass forClassName:@"UIView"];
    UIView<HeatMapViewBugTesting> *heatMap = [unarchiver decodeObjectForKey:NSKeyedArchiveRootObjectKey];
    [unarchiver finishDecoding];

    XCTAssertNotNil(heatMap, @"应能通过 coder 初始化 HeatMapView");
    XCTAssertTrue([heatMap isKindOfClass:heatMapClass], @"反归档实例类型应为 HeatMapView");
    XCTAssertTrue(CGRectEqualToRect(heatMap.bounds, CGRectMake(0, 0, 160, 160)));

    CGRect enlargedFrame = CGRectMake(0, 0, 240, 240);
    heatMap.frame = enlargedFrame;
    [heatMap setNeedsLayout];
    [heatMap layoutIfNeeded];

    CGRect expectedBounds = heatMap.bounds;
    XCTAssertTrue(CGRectEqualToRect(expectedBounds, CGRectMake(0, 0, 240, 240)),
                  @"测试前置条件：HeatMapView.bounds 应已调整为 240x240");
    XCTAssertTrue(CGRectEqualToRect(heatMap.backgroundLayer.frame, expectedBounds),
                  @"HeatMapView 尺寸变化后 backgroundLayer.frame 应同步匹配 bounds（期望 %@，实际 %@）",
                  NSStringFromCGRect(expectedBounds), NSStringFromCGRect(heatMap.backgroundLayer.frame));
    XCTAssertTrue(CGRectEqualToRect(heatMap.dataLayer.frame, expectedBounds),
                  @"HeatMapView 尺寸变化后 dataLayer.frame 应同步匹配 bounds（期望 %@，实际 %@）",
                  NSStringFromCGRect(expectedBounds), NSStringFromCGRect(heatMap.dataLayer.frame));
}

// 6. 冷启动 viewDidLoad 期间 resetNetwork 应仅执行一次，避免重复构建网络与节点图层
- (void)testColdLaunchViewDidLoadResetsNetworkOnlyOnce {
    UIViewController *hostVC = [self hostViewController];
    XCTAssertNotNil(hostVC);
    Class vcClass = NSClassFromString(@"ViewController");
    XCTAssertNotNil(vcClass, @"未找到 ViewController 类");

    SEL resetSelector = @selector(resetNetwork);
    Method resetMethod = class_getInstanceMethod(vcClass, resetSelector);
    XCTAssertTrue(resetMethod != NULL, @"未找到 ViewController.resetNetwork 方法");

    UIStoryboard *storyboard = [UIStoryboard storyboardWithName:@"Main"
                                                         bundle:[NSBundle bundleForClass:vcClass]];
    UIViewController *freshVC = [storyboard instantiateInitialViewController];
    XCTAssertNotNil(freshVC, @"无法从 Main.storyboard 实例化 ViewController");
    XCTAssertTrue([freshVC isKindOfClass:vcClass], @"Main.storyboard 初始控制器应为 ViewController");
    XCTAssertFalse(freshVC.isViewLoaded, @"触发 loadViewIfNeeded 前不应已加载视图");

    gOriginalResetNetworkIMP = (void (*)(id, SEL))method_getImplementation(resetMethod);
    gTrackedViewController = freshVC;
    gTrackedResetNetworkCount = 0;
    BOOL swizzled = NO;

    @try {
        method_setImplementation(resetMethod, (IMP)CountingResetNetworkIMP);
        swizzled = YES;

        [freshVC loadViewIfNeeded];
        NSInteger resetCount = gTrackedResetNetworkCount;
        XCTAssertEqual(resetCount, 1,
                       @"冷启动 viewDidLoad 期间 resetNetwork 应仅调用 1 次，当前重复调用了 %ld 次（updateDataset->reset 与 viewDidLoad 直接调用重叠）",
                       (long)resetCount);
    } @finally {
        if (swizzled && resetMethod != NULL && gOriginalResetNetworkIMP != nullptr) {
            method_setImplementation(resetMethod, (IMP)gOriginalResetNetworkIMP);
        }
        gOriginalResetNetworkIMP = nullptr;
        gTrackedViewController = nil;
        gTrackedResetNetworkCount = 0;

        [self drainMainQueue];
        // 解除 SpreadView 闭包对临时 ViewController 的强引用循环
        [freshVC setValue:nil forKey:@"spreadView"];
        // 恢复宿主 ViewController 的全局 network 与节点图层
        [(id<ViewControllerBugTesting>)hostVC resetNetwork];
        [self drainMainQueue];
    }
}

@end
