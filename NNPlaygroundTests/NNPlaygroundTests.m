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
