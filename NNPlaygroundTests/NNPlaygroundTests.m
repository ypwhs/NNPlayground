//
//  NNPlaygroundTests.m
//  NNPlaygroundTests
//
//  Created by 杨培文 on 16/4/21.
//  Copyright © 2016年 杨培文. All rights reserved.
//

#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>

// 通过 Objective-C 接口测试 Swift 视图的纯几何计算，不依赖模拟器机型。
@protocol LossPlotGeometry <NSObject>
+ (CGRect)plotBoundsForBounds:(CGRect)bounds
              safeAreaInsets:(UIEdgeInsets)safeAreaInsets
        windowSafeAreaInsets:(UIEdgeInsets)windowSafeAreaInsets;
@end

@protocol GuideControllerTesting <NSObject>
+ (UINavigationController *)makeNavigationController;
@property (nonatomic, readonly) NSInteger currentSectionIndex;
@property (nonatomic, readonly) NSInteger sectionCount;
- (void)selectSection:(NSInteger)index;
- (NSArray<NSString *> *)renderedTextsForCurrentSection;
- (NSArray<NSNumber *> *)renderedImageAspectRatioDiffsForCurrentSection;
@end

@protocol AppOrientationPolicy <NSObject>
+ (UIInterfaceOrientationMask)supportedOrientationsForWindowScene:(UIWindowScene *)scene;
@end

@protocol RegularizationVerification <NSObject>
+ (NSDictionary<NSString *, NSNumber *> *)verifyRegularizationDeltaForRate:(double)rate;
@end

@protocol LossViewTesting <NSObject>
@property (nonatomic, copy) NSArray<NSNumber *> *train;
@property (nonatomic, copy) NSArray<NSNumber *> *test;
@end

@protocol CustomDatasetHelperTesting <NSObject>
+ (CGPoint)normalizedPointFrom:(CGPoint)location in:(CGRect)bounds;
+ (CGPoint)viewPointFromX1:(double)x1 x2:(double)x2 in:(CGRect)bounds;
+ (UIImage *)renderThumbnailWithX1:(NSArray<NSNumber *> *)x1
                                x2:(NSArray<NSNumber *> *)x2
                                 y:(NSArray<NSNumber *> *)y
                              size:(CGFloat)size;
@end

@protocol CustomDatasetEditorTesting <NSObject>
+ (UINavigationController *)makeNavigationControllerWithInitialX1:(NSArray<NSNumber *> *)initialX1
                                                        initialX2:(NSArray<NSNumber *> *)initialX2
                                                         initialY:(NSArray<NSNumber *> *)initialY
                                                          onApply:(void (^)(NSArray<NSNumber *> *, NSArray<NSNumber *> *, NSArray<NSNumber *> *, BOOL))onApply;
@property (nonatomic, readonly) NSInteger currentPointCount;
- (void)testAddPointWithX1:(double)x1 x2:(double)x2 y:(double)y;
- (NSInteger)testEraseNearWithX1:(double)x1 x2:(double)x2 radius:(double)radius;
- (void)testUndo;
- (void)testClear;
- (void)testTriggerApplyWithAutoTrain:(BOOL)autoTrain;
@end

@protocol CustomDatasetLearningVerification <NSObject>
+ (NSDictionary<NSString *, NSNumber *> *)verifyCustomDatasetLearningForX1:(NSArray<NSNumber *> *)x1
                                                                        x2:(NSArray<NSNumber *> *)x2
                                                                         y:(NSArray<NSNumber *> *)y
                                                                    epochs:(NSInteger)epochs;
@end

@interface NNPlaygroundTests : XCTestCase

@end

@implementation NNPlaygroundTests

- (UIViewController *)layoutController {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow) return window.rootViewController;
        }
    }
    XCTFail(@"未找到测试宿主窗口");
    return nil;
}

- (void)assertSafeHorizontalLayout:(UIViewController *)controller {
    [controller.view layoutIfNeeded];
    UIView *heatMap = [controller valueForKey:@"heatMap"];
    UIView *stack = [controller valueForKey:@"controlStack"];
    XCTAssertNotNil(heatMap);
    XCTAssertNotNil(stack);
    UIEdgeInsets safe = controller.view.safeAreaInsets;
    XCTAssertEqualWithAccuracy(CGRectGetMaxX(heatMap.frame),
                              controller.view.bounds.size.width - MAX(28, safe.right), 0.5);
    XCTAssertEqualWithAccuracy(stack.frame.origin.x, MAX(24, safe.left), 0.5);
    NSNumber *nodeX = [controller valueForKey:@"nodeStartX"];
    XCTAssertEqualWithAccuracy(nodeX.doubleValue, MAX(25, safe.left), 0.5);
}

- (void)testHorizontalContentRespectsActualSafeArea {
    [self assertSafeHorizontalLayout:[self layoutController]];
}

- (void)testSameSizeSafeAreaChangeRelayoutsContent {
    UIViewController *controller = [self layoutController];
    UIEdgeInsets original = controller.additionalSafeAreaInsets;
    CGSize size = controller.view.bounds.size;
    @try {
        controller.additionalSafeAreaInsets = UIEdgeInsetsMake(0, 90, 0, 120);
        [self assertSafeHorizontalLayout:controller];
        XCTAssertTrue(CGSizeEqualToSize(size, controller.view.bounds.size));
        controller.additionalSafeAreaInsets = UIEdgeInsetsMake(0, 120, 0, 90);
        [self assertSafeHorizontalLayout:controller];
        XCTAssertTrue(CGSizeEqualToSize(size, controller.view.bounds.size));
    } @finally {
        controller.additionalSafeAreaInsets = original;
        [controller.view layoutIfNeeded];
    }
    [self assertSafeHorizontalLayout:controller];
}

- (CGRect)plotForWindow:(UIEdgeInsets)windowInsets localRight:(CGFloat)localRight {
    Class<LossPlotGeometry> lossView = (Class<LossPlotGeometry>)NSClassFromString(@"NNPlayground.LossView");
    XCTAssertNotNil(lossView);
    return [lossView plotBoundsForBounds:CGRectMake(0, 0, 160, 80)
                         safeAreaInsets:UIEdgeInsetsMake(0, 0, 0, localRight)
                   windowSafeAreaInsets:windowInsets];
}

- (void)testLossPlotAvoidsRightCamera {
    CGRect plot = [self plotForWindow:UIEdgeInsetsMake(0, 0, 34, 84) localRight:56];
    XCTAssertTrue(CGRectEqualToRect(plot, CGRectMake(0, 0, 104, 80)));
}

- (void)testLossPlotKeepsOppositeOrientation {
    for (NSNumber *localRight in @[@0, @20]) {
        CGRect plot = [self plotForWindow:UIEdgeInsetsMake(0, 84, 34, 0) localRight:localRight.doubleValue];
        XCTAssertTrue(CGRectEqualToRect(plot, CGRectMake(0, 0, 160, 80)));
    }
}

- (void)testLossPlotKeepsSymmetricPhoneInsets {
    for (NSNumber *inset in @[@44, @59, @62]) {
        CGFloat side = inset.doubleValue;
        CGRect plot = [self plotForWindow:UIEdgeInsetsMake(0, side, 21, side) localRight:side - 28];
        XCTAssertTrue(CGRectEqualToRect(plot, CGRectMake(0, 0, 160, 80)));
    }
}

- (void)testLossPlotKeepsUnobstructedScreens {
    for (NSNumber *bottom in @[@0, @20, @34]) {
        CGRect plot = [self plotForWindow:UIEdgeInsetsMake(0, 0, bottom.doubleValue, 0) localRight:0];
        XCTAssertTrue(CGRectEqualToRect(plot, CGRectMake(0, 0, 160, 80)));
    }
    CGRect nonoverlapping = [self plotForWindow:UIEdgeInsetsMake(0, 0, 34, 84) localRight:0];
    XCTAssertTrue(CGRectEqualToRect(nonoverlapping, CGRectMake(0, 0, 160, 80)));
}

- (void)testLossPlotClampsFullyObstructedWidth {
    CGRect plot = [self plotForWindow:UIEdgeInsetsMake(0, 0, 34, 200) localRight:200];
    XCTAssertEqual(plot.size.width, 0);
    XCTAssertEqual(plot.size.height, 80);
}

- (void)testLossPlotRestoresWidthAfterRotation {
    CGRect folded = [self plotForWindow:UIEdgeInsetsMake(0, 0, 34, 84) localRight:56];
    CGRect rotated = [self plotForWindow:UIEdgeInsetsMake(0, 84, 34, 0) localRight:0];
    CGRect unfolded = [self plotForWindow:UIEdgeInsetsZero localRight:0];
    XCTAssertEqual(folded.size.width, 104);
    XCTAssertEqual(rotated.size.width, 160);
    XCTAssertEqual(unfolded.size.width, 160);
}

- (void)testGuideControllerLoadsAllSectionsOffline {
    Class<GuideControllerTesting> guideClass = (Class<GuideControllerTesting>)NSClassFromString(@"NNPlayground.GuideViewController");
    XCTAssertNotNil(guideClass);
    UINavigationController *nav = [guideClass makeNavigationController];
    XCTAssertNotNil(nav);
    UIViewController<GuideControllerTesting> *guide = (UIViewController<GuideControllerTesting> *)nav.topViewController;
    XCTAssertNotNil(guide);
    [guide loadViewIfNeeded];
    XCTAssertEqual(guide.sectionCount, 4);

    NSArray<NSString *> *forbidden = @[@"http://", @"https://", @"gitbooks", @"gitbook"];
    for (NSInteger i = 0; i < guide.sectionCount; i++) {
        [guide selectSection:i];
        XCTAssertEqual(guide.currentSectionIndex, i);
        NSArray<NSString *> *texts = [guide renderedTextsForCurrentSection];
        XCTAssertGreaterThan(texts.count, 0, @"分段 %ld 应包含可展示文案", (long)i);
        for (NSString *text in texts) {
            NSString *lower = text.lowercaseString;
            for (NSString *token in forbidden) {
                XCTAssertFalse([lower containsString:token], @"分段 %ld 不应包含外部链接标记 %@", (long)i, token);
            }
        }
    }
}

- (void)testGuideOriginalAssetsAndAspectRatio {
    UIImage *activation = [UIImage imageNamed:@"GuideActivation"];
    UIImage *learningRate = [UIImage imageNamed:@"GuideLearningRate"];
    XCTAssertNotNil(activation);
    XCTAssertNotNil(learningRate);
    XCTAssertEqualWithAccuracy(activation.size.width * activation.scale, 941.0, 0.5);
    XCTAssertEqualWithAccuracy(activation.size.height * activation.scale, 632.0, 0.5);
    XCTAssertEqualWithAccuracy(learningRate.size.width * learningRate.scale, 2216.0, 0.5);
    XCTAssertEqualWithAccuracy(learningRate.size.height * learningRate.scale, 1748.0, 0.5);

    Class<GuideControllerTesting> guideClass = (Class<GuideControllerTesting>)NSClassFromString(@"NNPlayground.GuideViewController");
    UINavigationController *nav = [guideClass makeNavigationController];
    UIViewController<GuideControllerTesting> *guide = (UIViewController<GuideControllerTesting> *)nav.topViewController;
    guide.view.frame = CGRectMake(0, 0, 720, 600);
    [guide.view layoutIfNeeded];

    for (NSNumber *section in @[@1, @3]) {
        [guide selectSection:section.integerValue];
        guide.view.frame = CGRectMake(0, 0, 720, 600);
        [guide.view setNeedsLayout];
        [guide.view layoutIfNeeded];
        NSArray<NSNumber *> *diffs = [guide renderedImageAspectRatioDiffsForCurrentSection];
        XCTAssertEqual(diffs.count, 1, @"分段 %@ 应展示 1 张原图", section);
        XCTAssertLessThan(diffs.firstObject.doubleValue, 0.01, @"分段 %@ 原图应严格保持原始宽高比", section);
    }
}

- (void)testGuideNavigationControllerMatchesAppOrientations {
    Class<GuideControllerTesting> guideClass = (Class<GuideControllerTesting>)NSClassFromString(@"NNPlayground.GuideViewController");
    Class<AppOrientationPolicy> appDelegateClass = (Class<AppOrientationPolicy>)NSClassFromString(@"AppDelegate");
    XCTAssertNotNil(guideClass);
    XCTAssertNotNil(appDelegateClass);
    UINavigationController *nav = [guideClass makeNavigationController];
    UIViewController *host = [self layoutController];
    UIWindowScene *scene = host.view.window.windowScene;
    XCTAssertEqual([nav supportedInterfaceOrientations],
                   [appDelegateClass supportedOrientationsForWindowScene:scene]);
}

- (void)testGuidePresentationAndDismissalOnHost {
    Class<GuideControllerTesting> guideClass = (Class<GuideControllerTesting>)NSClassFromString(@"NNPlayground.GuideViewController");
    XCTAssertNotNil(guideClass);
    UIViewController *host = [self layoutController];
    XCTAssertNil(host.presentedViewController);
    UINavigationController *nav = [guideClass makeNavigationController];

    XCTestExpectation *presentExp = [self expectationWithDescription:@"guide presented"];
    [host presentViewController:nav animated:NO completion:^{
        [presentExp fulfill];
    }];
    [self waitForExpectations:@[presentExp] timeout:5.0];
    XCTAssertEqual(host.presentedViewController, nav);

    XCTestExpectation *dismissExp = [self expectationWithDescription:@"guide dismissed"];
    [host dismissViewControllerAnimated:NO completion:^{
        [dismissExp fulfill];
    }];
    [self waitForExpectations:@[dismissExp] timeout:5.0];
    XCTAssertNil(host.presentedViewController);
}

- (void)testRegularizationModesUpdateWeightsCorrectly {
    Class<RegularizationVerification> vcClass = (Class<RegularizationVerification>)NSClassFromString(@"ViewController");
    XCTAssertNotNil(vcClass);
    NSDictionary<NSString *, NSNumber *> *deltas = [vcClass verifyRegularizationDeltaForRate:1.0];
    XCTAssertEqualWithAccuracy(deltas[@"none"].doubleValue, 0.0, 1e-9);
    XCTAssertEqualWithAccuracy(deltas[@"l1"].doubleValue, 0.1, 1e-9);
    XCTAssertEqualWithAccuracy(deltas[@"l2"].doubleValue, 0.2, 1e-9);
}

- (void)testLossViewSinglePointDoesNotCrash {
    Class lossClass = NSClassFromString(@"NNPlayground.LossView");
    XCTAssertNotNil(lossClass);
    UIView<LossViewTesting> *view = [[lossClass alloc] initWithFrame:CGRectMake(0, 0, 160, 80)];
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:view.bounds.size];

    NSArray<NSArray<NSNumber *> *> *cases = @[@[], @[@0.5], @[@0.5, @0.5]];
    for (NSArray<NSNumber *> *sample in cases) {
        view.train = sample;
        view.test = sample;
        UIImage *rendered = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [view drawRect:view.bounds];
        }];
        XCTAssertNotNil(rendered);
    }
}

- (void)testSavePhotoLocalizationKeysExist {
    NSBundle *bundle = [NSBundle mainBundle];
    NSArray<NSString *> *keys = @[@"save.title", @"save.cancel", @"save.confirm", @"save.generating", @"save.success"];
    for (NSString *key in keys) {
        NSString *value = [bundle localizedStringForKey:key value:@"__MISSING__" table:@"Localizable"];
        XCTAssertNotEqualObjects(value, @"__MISSING__", @"缺少本地化键 %@", key);
        XCTAssertGreaterThan(value.length, 0);
    }
    NSString *usage = [bundle localizedStringForKey:@"NSPhotoLibraryAddUsageDescription" value:@"__MISSING__" table:@"InfoPlist"];
    XCTAssertNotEqualObjects(usage, @"__MISSING__");
    XCTAssertGreaterThan(usage.length, 0);
}

- (void)testCustomDatasetCoordinateRoundTripAndClamping {
    Class<CustomDatasetHelperTesting> helper = (Class<CustomDatasetHelperTesting>)NSClassFromString(@"NNPlayground.CustomDatasetHelper");
    XCTAssertNotNil(helper);
    CGRect bounds = CGRectMake(0, 0, 200, 200);
    CGPoint center = [helper normalizedPointFrom:CGPointMake(100, 100) in:bounds];
    XCTAssertEqualWithAccuracy(center.x, 0.0, 1e-6);
    XCTAssertEqualWithAccuracy(center.y, 0.0, 1e-6);

    CGPoint topLeft = [helper normalizedPointFrom:CGPointMake(-50, -50) in:bounds];
    XCTAssertEqualWithAccuracy(topLeft.x, -0.98, 1e-6);
    XCTAssertEqualWithAccuracy(topLeft.y, 0.98, 1e-6);

    CGPoint bottomRight = [helper normalizedPointFrom:CGPointMake(250, 250) in:bounds];
    XCTAssertEqualWithAccuracy(bottomRight.x, 0.98, 1e-6);
    XCTAssertEqualWithAccuracy(bottomRight.y, -0.98, 1e-6);

    CGPoint back = [helper viewPointFromX1:0.5 x2:-0.25 in:bounds];
    XCTAssertEqualWithAccuracy(back.x, 150.0, 1e-6);
    XCTAssertEqualWithAccuracy(back.y, 125.0, 1e-6);
}

- (void)testCustomDatasetThumbnailGeneration {
    Class<CustomDatasetHelperTesting> helper = (Class<CustomDatasetHelperTesting>)NSClassFromString(@"NNPlayground.CustomDatasetHelper");
    XCTAssertNotNil(helper);
    UIImage *emptyThumb = [helper renderThumbnailWithX1:@[] x2:@[] y:@[] size:200];
    XCTAssertNotNil(emptyThumb);
    XCTAssertEqualWithAccuracy(emptyThumb.size.width, 200.0, 0.5);
    XCTAssertEqualWithAccuracy(emptyThumb.size.height, 200.0, 0.5);

    UIImage *dataThumb = [helper renderThumbnailWithX1:@[@(-0.5), @0.5, @0.1]
                                                    x2:@[@0.5, @(-0.5), @0.2]
                                                     y:@[@1, @(-1), @1]
                                                  size:200];
    XCTAssertNotNil(dataThumb);
    XCTAssertEqualWithAccuracy(dataThumb.size.width, 200.0, 0.5);
    XCTAssertEqualWithAccuracy(dataThumb.size.height, 200.0, 0.5);
}

- (void)testCustomDatasetEditorAddEraseUndoClear {
    Class<CustomDatasetEditorTesting> editorClass = (Class<CustomDatasetEditorTesting>)NSClassFromString(@"NNPlayground.CustomDatasetViewController");
    XCTAssertNotNil(editorClass);
    __block NSArray<NSNumber *> *appliedX1 = nil;
    __block BOOL appliedAutoTrain = NO;
    UINavigationController *nav = [editorClass makeNavigationControllerWithInitialX1:@[]
                                                                           initialX2:@[]
                                                                            initialY:@[]
                                                                             onApply:^(NSArray<NSNumber *> *x1, NSArray<NSNumber *> *x2, NSArray<NSNumber *> *y, BOOL autoTrain) {
        appliedX1 = x1;
        appliedAutoTrain = autoTrain;
    }];
    UIViewController<CustomDatasetEditorTesting> *editor = (UIViewController<CustomDatasetEditorTesting> *)nav.topViewController;
    [editor loadViewIfNeeded];
    XCTAssertEqual(editor.currentPointCount, 0);

    [editor testAddPointWithX1:-0.5 x2:0.5 y:1.0];
    [editor testAddPointWithX1:0.5 x2:-0.5 y:-1.0];
    [editor testAddPointWithX1:-0.45 x2:0.48 y:1.0];
    XCTAssertEqual(editor.currentPointCount, 3);

    NSInteger removed = [editor testEraseNearWithX1:-0.5 x2:0.5 radius:0.2];
    XCTAssertEqual(removed, 2);
    XCTAssertEqual(editor.currentPointCount, 1);

    [editor testUndo];
    XCTAssertEqual(editor.currentPointCount, 3);

    [editor testTriggerApplyWithAutoTrain:YES];
    XCTAssertEqual(appliedX1.count, 3);
    XCTAssertTrue(appliedAutoTrain);

    [editor testClear];
    XCTAssertEqual(editor.currentPointCount, 0);
    [editor testUndo];
    XCTAssertEqual(editor.currentPointCount, 3);
}

- (void)testCustomDatasetOrientationPolicy {
    Class<CustomDatasetEditorTesting> editorClass = (Class<CustomDatasetEditorTesting>)NSClassFromString(@"NNPlayground.CustomDatasetViewController");
    Class<AppOrientationPolicy> appDelegateClass = (Class<AppOrientationPolicy>)NSClassFromString(@"AppDelegate");
    XCTAssertNotNil(editorClass);
    XCTAssertNotNil(appDelegateClass);
    UINavigationController *nav = [editorClass makeNavigationControllerWithInitialX1:@[] initialX2:@[] initialY:@[] onApply:^(NSArray<NSNumber *> *x1, NSArray<NSNumber *> *x2, NSArray<NSNumber *> *y, BOOL autoTrain) {}];
    UIViewController *host = [self layoutController];
    UIWindowScene *scene = host.view.window.windowScene;
    XCTAssertEqual([nav supportedInterfaceOrientations],
                   [appDelegateClass supportedOrientationsForWindowScene:scene]);
}

- (void)testCustomDatasetNetworkLearningLargeAndSmall {
    Class<CustomDatasetLearningVerification> vcClass = (Class<CustomDatasetLearningVerification>)NSClassFromString(@"ViewController");
    XCTAssertNotNil(vcClass);

    // 80 点非线性 XOR 分布
    NSMutableArray<NSNumber *> *lx1 = [NSMutableArray array];
    NSMutableArray<NSNumber *> *lx2 = [NSMutableArray array];
    NSMutableArray<NSNumber *> *ly = [NSMutableArray array];
    for (int i = 0; i < 80; i++) {
        double x1 = ((i % 4) < 2 ? -0.55 : 0.55) + ((i / 4) % 5 - 2) * 0.06;
        double x2 = ((i % 2) == 0 ? -0.55 : 0.55) + ((i / 20) - 1.5) * 0.06;
        [lx1 addObject:@(x1)];
        [lx2 addObject:@(x2)];
        [ly addObject:@(x1 * x2 > 0 ? 1.0 : -1.0)];
    }
    NSDictionary<NSString *, NSNumber *> *largeRes = [vcClass verifyCustomDatasetLearningForX1:lx1 x2:lx2 y:ly epochs:180];
    XCTAssertLessThan(largeRes[@"finalLoss"].doubleValue, largeRes[@"initialLoss"].doubleValue * 0.35);
    XCTAssertGreaterThanOrEqual(largeRes[@"accuracy"].doubleValue, 0.90);

    // 6 点小样本（少于默认 batch = 10），验证冲刷剩余梯度后也能收敛
    NSArray<NSNumber *> *sx1 = @[@(-0.7), @(-0.5), @(-0.6), @0.7, @0.5, @0.6];
    NSArray<NSNumber *> *sx2 = @[@0.4, @0.6, @(-0.2), @(-0.4), @(-0.6), @0.2];
    NSArray<NSNumber *> *sy = @[@1, @1, @1, @(-1), @(-1), @(-1)];
    NSDictionary<NSString *, NSNumber *> *smallRes = [vcClass verifyCustomDatasetLearningForX1:sx1 x2:sx2 y:sy epochs:100];
    XCTAssertLessThan(smallRes[@"finalLoss"].doubleValue, smallRes[@"initialLoss"].doubleValue * 0.25);
    XCTAssertGreaterThanOrEqual(smallRes[@"accuracy"].doubleValue, 1.0);
}

- (void)testCustomDatasetLocalizationKeysExist {
    NSBundle *bundle = [NSBundle mainBundle];
    NSArray<NSString *> *keys = @[
        @"draw.entry_label", @"draw.title", @"draw.cancel", @"draw.apply", @"draw.apply_and_train",
        @"draw.tool_title", @"draw.tool.blue", @"draw.tool.orange", @"draw.tool.eraser",
        @"draw.brush_title", @"draw.brush.fine", @"draw.brush.medium", @"draw.brush.wide",
        @"draw.undo", @"draw.clear", @"draw.empty_hint", @"draw.count_format",
        @"draw.status.empty", @"draw.status.need_more", @"draw.status.single_class",
        @"draw.status.ready", @"draw.status.full",
    ];
    for (NSString *key in keys) {
        NSString *value = [bundle localizedStringForKey:key value:@"__MISSING__" table:@"Localizable"];
        XCTAssertNotEqualObjects(value, @"__MISSING__", @"缺少本地化键 %@", key);
        XCTAssertGreaterThan(value.length, 0);
    }
}

- (void)setUp {
    [super setUp];
    // Put setup code here. This method is called before the invocation of each test method in the class.
}

- (void)tearDown {
    // Put teardown code here. This method is called after the invocation of each test method in the class.
    [super tearDown];
}

- (void)testExample {
    // This is an example of a functional test case.
    // Use XCTAssert and related functions to verify your tests produce the correct results.
}

- (void)testPerformanceExample {
    // This is an example of a performance test case.
    [self measureBlock:^{
        // Put the code you want to measure the time of here.
    }];
}

@end
