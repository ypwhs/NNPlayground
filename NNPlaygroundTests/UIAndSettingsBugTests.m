//
//  UIAndSettingsBugTests.m
//  NNPlaygroundTests
//

#import <XCTest/XCTest.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

@protocol SpreadViewBugTesting <NSObject>
@property (nonatomic) CGFloat buttonWidth;
@property (nonatomic) CGFloat subNodeButtonY;
@property (nonatomic, strong) UISlider *setRatioSlider;
@property (nonatomic, strong) UIButton *learningRateButton;
@property (nonatomic, strong) UIView *learningRateDropView;
@property (nonatomic, copy) NSArray<UIButton *> *addNodeButton;
@property (nonatomic, copy) NSArray<UIButton *> *subNodeButton;
- (NSInteger)setSpacing:(UISlider *)sender total:(float)total;
- (void)Regenerate:(UIButton *)sender;
- (void)learningRateDrop:(UIButton *)sender;
@end

@protocol DropDownButtonBugTesting <NSObject>
@property (nonatomic, strong) UIColor *fillColor;
@end

@protocol GuideVCBugTesting <NSObject>
+ (UINavigationController *)makeNavigationController;
@end

@protocol CustomDatasetVCBugTesting <NSObject>
+ (UINavigationController *)makeNavigationControllerWithInitialX1:(NSArray<NSNumber *> *)initialX1
                                                        initialX2:(NSArray<NSNumber *> *)initialX2
                                                         initialY:(NSArray<NSNumber *> *)initialY
                                                          onApply:(void (^)(NSArray<NSNumber *> *, NSArray<NSNumber *> *, NSArray<NSNumber *> *, BOOL))onApply;
@end

@protocol ViewControllerBugTesting <NSObject>
- (void)resetNetwork;
- (void)initNodeLayer;
@end

static IMP gOriginalResetNetworkIMP = NULL;
static NSInteger gResetNetworkCallCount = 0;

static void CountingResetNetwork(id self, SEL _cmd) {
    gResetNetworkCallCount += 1;
    if (gOriginalResetNetworkIMP != NULL) {
        ((void (*)(id, SEL))gOriginalResetNetworkIMP)(self, _cmd);
    }
}

static BOOL ResolveColorLuminance(UIColor *color, UITraitCollection *traits, CGFloat *outLuminance, CGFloat *outAlpha) {
    if (!color || !outLuminance) {
        return NO;
    }
    UIColor *resolved = color;
    if (@available(iOS 13.0, *)) {
        resolved = [color resolvedColorWithTraitCollection:traits];
    }
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        *outLuminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        if (outAlpha) *outAlpha = a;
        return YES;
    }
    CGFloat white = 0;
    if ([resolved getWhite:&white alpha:&a]) {
        *outLuminance = white;
        if (outAlpha) *outAlpha = a;
        return YES;
    }
    return NO;
}

static UITableView *FindFirstTableView(UIView *root) {
    if ([root isKindOfClass:[UITableView class]]) {
        return (UITableView *)root;
    }
    for (UIView *subview in root.subviews) {
        UITableView *found = FindFirstTableView(subview);
        if (found) {
            return found;
        }
    }
    return nil;
}

static UIImage *RenderViewSnapshot(UIView *view) {
    if (!view || view.bounds.size.width <= 0 || view.bounds.size.height <= 0) {
        return nil;
    }
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 2.0;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:view.bounds.size format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        if (view.window != nil || [view isKindOfClass:[UIWindow class]]) {
            BOOL ok = [view drawViewHierarchyInRect:view.bounds afterScreenUpdates:YES];
            if (!ok) {
                [view.layer renderInContext:ctx.CGContext];
            }
        } else {
            [view.layer renderInContext:ctx.CGContext];
        }
    }];
}

static void AttachPNGSnapshot(XCTestCase *testCase, UIImage *image, NSString *name) {
    if (!image || name.length == 0) {
        return;
    }
    NSData *pngData = UIImagePNGRepresentation(image);
    if (!pngData) {
        return;
    }
    XCTAttachment *attachment = [XCTAttachment attachmentWithData:pngData uniformTypeIdentifier:@"public.png"];
    attachment.name = name;
    attachment.lifetime = XCTAttachmentLifetimeKeepAlways;
    [testCase addAttachment:attachment];
}

@interface UIAndSettingsBugTests : XCTestCase
@end

@implementation UIAndSettingsBugTests

- (UIViewController *)hostViewController {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow && window.rootViewController != nil) {
                return window.rootViewController;
            }
        }
    }
    XCTFail(@"未找到测试宿主根视图控制器");
    return nil;
}

- (UIView<SpreadViewBugTesting> *)loadFreshSpreadView {
    NSArray *objects = [[NSBundle mainBundle] loadNibNamed:@"SpreadView" owner:nil options:nil];
    UIView<SpreadViewBugTesting> *spreadView = objects.firstObject;
    XCTAssertNotNil(spreadView, @"应能从 SpreadView.xib 加载全新的 SpreadView 实例");
    return spreadView;
}

// 1. 深色模式外观一致性：要么 Info.plist 显式锁定浅色，要么主界面/说明页/自定义数据页/下拉面板统一呈现深色背景。
- (void)testAppearanceConsistencyInDarkMode {
    id style = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"UIUserInterfaceStyle"];
    if ([style isKindOfClass:[NSString class]] && [(NSString *)style isEqualToString:@"Light"]) {
        return;
    }

    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);

    UITraitCollection *darkTraits = [UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];

    Class<GuideVCBugTesting> guideClass = (Class<GuideVCBugTesting>)NSClassFromString(@"NNPlayground.GuideViewController");
    XCTAssertNotNil(guideClass);
    UINavigationController *guideNav = [guideClass makeNavigationController];
    UIViewController *guideVC = guideNav.topViewController;
    [guideVC loadViewIfNeeded];

    Class<CustomDatasetVCBugTesting> customClass = (Class<CustomDatasetVCBugTesting>)NSClassFromString(@"NNPlayground.CustomDatasetViewController");
    XCTAssertNotNil(customClass);
    UINavigationController *customNav = [customClass makeNavigationControllerWithInitialX1:@[]
                                                                                 initialX2:@[]
                                                                                  initialY:@[]
                                                                                   onApply:^(NSArray<NSNumber *> *x1, NSArray<NSNumber *> *x2, NSArray<NSNumber *> *y, BOOL autoTrain) {}];
    UIViewController *customVC = customNav.topViewController;
    [customVC loadViewIfNeeded];

    Class dropDownClass = NSClassFromString(@"NNPlayground.DropDownView");
    XCTAssertNotNil(dropDownClass);
    UIView *dropDownContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 240)];
    UIView *dropDownView = [[dropDownClass alloc] initWithFrame:dropDownContainer.bounds];
    UITableView *dropDownTable = nil;
    UIWindow *hostWindow = host.view.window;
    UIUserInterfaceStyle originalWindowStyle = hostWindow ? hostWindow.overrideUserInterfaceStyle : UIUserInterfaceStyleUnspecified;
    UIView *spreadBackdrop = nil;
    UIView<SpreadViewBugTesting> *spreadViewForSnapshot = nil;
    UIView *openedDropView = nil;
    UIView *editorHostContainer = nil;
    @try {
        [dropDownContainer addSubview:dropDownView];
        [dropDownContainer layoutIfNeeded];
        dropDownTable = FindFirstTableView(dropDownView);
        XCTAssertNotNil(dropDownTable, @"DropDownView 添加到容器后应创建内部的 UITableView");

        UIView<SpreadViewBugTesting> *spreadView = [self loadFreshSpreadView];
        UIButton *dropDownButton = spreadView.learningRateButton;
        XCTAssertNotNil(dropDownButton, @"SpreadView 应包含 learningRateButton 下拉按钮");
        XCTAssertTrue([dropDownButton respondsToSelector:@selector(fillColor)], @"DropDownButton 应公开 fillColor 属性");
        UIColor *buttonFillColor = [(id<DropDownButtonBugTesting>)dropDownButton fillColor];

        // 采集深色模式下的三张实拍证据图：主界面、展开下拉菜单、手绘数据编辑器
        if (hostWindow != nil) {
            hostWindow.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            [hostWindow setNeedsLayout];
            [hostWindow layoutIfNeeded];
            [host.view setNeedsLayout];
            [host.view layoutIfNeeded];
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.08]];
            AttachPNGSnapshot(self, RenderViewSnapshot(hostWindow), @"bug-darkmode-main.png");

            // 临时挂载 SpreadView 并展开 learningRateDropView，展示深色模式下“白按钮 + 黑下拉列表”
            spreadBackdrop = [[UIView alloc] initWithFrame:hostWindow.bounds];
            spreadBackdrop.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
            spreadBackdrop.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            [hostWindow addSubview:spreadBackdrop];

            spreadViewForSnapshot = [self loadFreshSpreadView];
            spreadViewForSnapshot.frame = spreadBackdrop.bounds;
            spreadViewForSnapshot.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [spreadBackdrop addSubview:spreadViewForSnapshot];
            [spreadBackdrop layoutIfNeeded];
            [spreadViewForSnapshot layoutIfNeeded];

            if ([spreadViewForSnapshot respondsToSelector:@selector(learningRateDrop:)]) {
                [spreadViewForSnapshot learningRateDrop:spreadViewForSnapshot.learningRateButton];
                openedDropView = [spreadViewForSnapshot valueForKey:@"learningRateDropView"];
                [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.35]];
                UITableView *openedTable = openedDropView ? FindFirstTableView(openedDropView) : nil;
                [openedTable reloadData];
                [openedTable layoutIfNeeded];
                [hostWindow layoutIfNeeded];
            }
            AttachPNGSnapshot(self, RenderViewSnapshot(hostWindow), @"bug-darkmode-dropdown.png");

            [openedDropView removeFromSuperview];
            openedDropView = nil;
            [spreadViewForSnapshot removeFromSuperview];
            spreadViewForSnapshot = nil;
            [spreadBackdrop removeFromSuperview];
            spreadBackdrop = nil;

            // 临时渲染 CustomDatasetViewController（760x420 横屏），展示深色背景与白底主界面的割裂
            editorHostContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 760, 420)];
            editorHostContainer.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            customNav.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            customNav.view.frame = editorHostContainer.bounds;
            customNav.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            [editorHostContainer addSubview:customNav.view];
            [hostWindow addSubview:editorHostContainer];
            editorHostContainer.center = CGPointMake(CGRectGetMidX(hostWindow.bounds), CGRectGetMidY(hostWindow.bounds));
            [editorHostContainer setNeedsLayout];
            [editorHostContainer layoutIfNeeded];
            [customNav.view setNeedsLayout];
            [customNav.view layoutIfNeeded];
            [customVC.view setNeedsLayout];
            [customVC.view layoutIfNeeded];
            [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.08]];
            AttachPNGSnapshot(self, RenderViewSnapshot(customNav.view), @"bug-darkmode-editor.png");

            [customNav.view removeFromSuperview];
            [editorHostContainer removeFromSuperview];
            editorHostContainer = nil;
        }

        NSArray<NSDictionary *> *checks = @[
            @{@"name": @"主界面 ViewController.view", @"color": host.view.backgroundColor ?: UIColor.clearColor},
            @{@"name": @"说明页 GuideViewController.view", @"color": guideVC.view.backgroundColor ?: UIColor.clearColor},
            @{@"name": @"自定义数据页 CustomDatasetViewController.view", @"color": customVC.view.backgroundColor ?: UIColor.clearColor},
            @{@"name": @"下拉列表 DropDownView.tableView", @"color": dropDownTable.backgroundColor ?: UIColor.clearColor},
            @{@"name": @"下拉按钮 DropDownButton.fillColor", @"color": buttonFillColor ?: UIColor.clearColor},
        ];

        NSMutableArray<NSString *> *lightItems = [NSMutableArray array];
        NSMutableArray<NSString *> *darkItems = [NSMutableArray array];
        NSMutableArray<NSString *> *unresolvedItems = [NSMutableArray array];
        for (NSDictionary *entry in checks) {
            NSString *name = entry[@"name"];
            UIColor *color = entry[@"color"];
            CGFloat lum = -1.0;
            CGFloat alpha = 0.0;
            if (!ResolveColorLuminance(color, darkTraits, &lum, &alpha) || alpha < 0.01) {
                [unresolvedItems addObject:[NSString stringWithFormat:@"%@(未解析/透明)", name]];
            } else if (lum >= 0.3) {
                [lightItems addObject:[NSString stringWithFormat:@"%@(亮度 %.2f)", name, lum]];
            } else {
                [darkItems addObject:[NSString stringWithFormat:@"%@(亮度 %.2f)", name, lum]];
            }
        }

        XCTAssertTrue(lightItems.count == 0 && unresolvedItems.count == 0,
                      @"Info.plist 未设置 UIUserInterfaceStyle=Light，但在深色模式下出现浅色/深色混搭。浅色项：%@；深色项：%@；异常项：%@",
                      [lightItems componentsJoinedByString:@"、"],
                      [darkItems componentsJoinedByString:@"、"],
                      [unresolvedItems componentsJoinedByString:@"、"]);
    } @finally {
        [openedDropView removeFromSuperview];
        [spreadViewForSnapshot removeFromSuperview];
        [spreadBackdrop removeFromSuperview];
        [customNav.view removeFromSuperview];
        [editorHostContainer removeFromSuperview];
        [dropDownView removeFromSuperview];
        if (hostWindow != nil) {
            hostWindow.overrideUserInterfaceStyle = originalWindowStyle;
            [hostWindow setNeedsLayout];
            [hostWindow layoutIfNeeded];
        }
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
}

// 2. 滑条吸附应按四舍五入就近取档，而非向下截断。
- (void)testSpreadViewSliderSnappingUsesRounding {
    UIView<SpreadViewBugTesting> *spreadView = [self loadFreshSpreadView];
    UISlider *slider = spreadView.setRatioSlider;
    XCTAssertNotNil(slider, @"SpreadView 应包含 setRatioSlider");
    slider.minimumValue = 0.0f;
    slider.maximumValue = 1.0f;

    slider.value = 0.12f;
    NSInteger ratioIndex = [spreadView setSpacing:slider total:8.0f];
    XCTAssertEqual(ratioIndex, 1,
                   @"total=8（档距 0.125）且滑条值为 0.12 时应四舍五入吸附到第 1 档，实际返回 %ld",
                   (long)ratioIndex);

    slider.value = 0.095f;
    NSInteger noiseIndex = [spreadView setSpacing:slider total:10.0f];
    XCTAssertEqual(noiseIndex, 1,
                   @"total=10（档距 0.1）且滑条值为 0.095 时应四舍五入吸附到第 1 档，实际返回 %ld",
                   (long)noiseIndex);
}

// 3. 点击设置面板的重置（Regenerate:）应合并参数更新，最多只触发 1 次 resetNetwork。
- (void)testRegenerateTriggersAtMostOneNetworkReset {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);
    UIView<SpreadViewBugTesting> *spreadView = [host valueForKey:@"spreadView"];
    XCTAssertNotNil(spreadView, @"宿主 ViewController 应已初始化 spreadView");

    Method resetMethod = class_getInstanceMethod([host class], @selector(resetNetwork));
    XCTAssertNotEqual(resetMethod, NULL, @"ViewController 应实现 resetNetwork 方法");

    gResetNetworkCallCount = 0;
    gOriginalResetNetworkIMP = method_setImplementation(resetMethod, (IMP)CountingResetNetwork);
    @try {
        UIButton *dummySender = [UIButton buttonWithType:UIButtonTypeSystem];
        [spreadView Regenerate:dummySender];
        XCTAssertLessThanOrEqual(gResetNetworkCallCount, 1,
                                 @"调用一次 Regenerate: 最多应触发 1 次 resetNetwork，实际连续触发了 %ld 次",
                                 (long)gResetNetworkCallCount);
    } @finally {
        method_setImplementation(resetMethod, gOriginalResetNetworkIMP);
        gOriginalResetNetworkIMP = NULL;
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
}

// 4. HeatMapView 上只应保留一个有效的长按手势识别器。
- (void)testHeatMapHasSingleLongPressGestureRecognizer {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);
    UIView *heatMap = [host valueForKey:@"heatMap"];
    XCTAssertNotNil(heatMap, @"宿主 ViewController 应包含 heatMap");

    NSMutableArray<NSNumber *> *durations = [NSMutableArray array];
    for (UIGestureRecognizer *recognizer in heatMap.gestureRecognizers) {
        if ([recognizer isKindOfClass:[UILongPressGestureRecognizer class]]) {
            UILongPressGestureRecognizer *longPress = (UILongPressGestureRecognizer *)recognizer;
            [durations addObject:@(longPress.minimumPressDuration)];
        }
    }
    XCTAssertEqual(durations.count, (NSUInteger)1,
                   @"heatMap 上应只有 1 个 UILongPressGestureRecognizer，实际有 %lu 个（minimumPressDuration=%@）",
                   (unsigned long)durations.count,
                   durations);
}

// 5. SpreadView 尺寸变化重新布局时，隐藏层节点加减按钮应跟随新边界更新位置。
- (void)testSpreadViewRelayoutsNodeButtonsWhenBoundsChange {
    UIView<SpreadViewBugTesting> *spreadView = [self loadFreshSpreadView];
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 667, 375)];
    @try {
        spreadView.frame = container.bounds;
        spreadView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [container addSubview:spreadView];
        [container layoutIfNeeded];
        [spreadView layoutIfNeeded];

        NSArray<UIButton *> *addButtons = spreadView.addNodeButton;
        NSArray<UIButton *> *subButtons = spreadView.subNodeButton;
        XCTAssertGreaterThan(addButtons.count, (NSUInteger)0);
        XCTAssertGreaterThan(subButtons.count, (NSUInteger)0);

        CGRect sliderBefore = spreadView.setRatioSlider.frame;
        CGRect addBefore = addButtons[0].frame;
        CGRect subBefore = subButtons[0].frame;

        container.frame = CGRectMake(0, 0, 950, 670);
        spreadView.frame = container.bounds;
        [container setNeedsLayout];
        [container layoutIfNeeded];
        [spreadView setNeedsLayout];
        [spreadView layoutIfNeeded];

        CGRect sliderAfter = spreadView.setRatioSlider.frame;
        CGRect addAfter = addButtons[0].frame;
        CGRect subAfter = subButtons[0].frame;

        // 衬半透明深底渲染放大后的 SpreadView，直观展示节点增减按钮未随滑条重排
        container.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.88];
        AttachPNGSnapshot(self, RenderViewSnapshot(container), @"bug-spread-relayout.png");

        XCTAssertGreaterThan(fabs(CGRectGetMinY(sliderAfter) - CGRectGetMinY(sliderBefore)), 1.0,
                             @"容器从 667x375 变为 950x670 后，锚点滑条 setRatioSlider.minY 应发生变化（before=%.1f, after=%.1f）",
                             CGRectGetMinY(sliderBefore),
                             CGRectGetMinY(sliderAfter));
        XCTAssertEqualWithAccuracy(CGRectGetMinY(subAfter), CGRectGetMinY(sliderAfter), 1.0,
                                   @"容器从 667x375 变为 950x670 后，subNodeButton[0] 的 Y 坐标未随布局更新（before=%.1f, after=%.1f, 期望跟随 slider=%.1f；addNodeButton[0] before=%.1f after=%.1f）",
                                   CGRectGetMinY(subBefore),
                                   CGRectGetMinY(subAfter),
                                   CGRectGetMinY(sliderAfter),
                                   CGRectGetMinY(addBefore),
                                   CGRectGetMinY(addAfter));
    } @finally {
        [spreadView removeFromSuperview];
    }
}

// 6. initNodeLayer 应在设置节点按钮 frame 之前更新 spreadView.buttonWidth，避免使用初始旧值 30 计算间距。
- (void)testSpreadViewInitialButtonWidthAndNodeButtonFrameConsistency {
    UIViewController *host = [self hostViewController];
    XCTAssertNotNil(host);
    UIView<SpreadViewBugTesting> *spreadView = [host valueForKey:@"spreadView"];
    XCTAssertNotNil(spreadView);
    XCTAssertTrue([host respondsToSelector:@selector(initNodeLayer)], @"ViewController 应实现 initNodeLayer 方法");

    CGFloat originalButtonWidth = spreadView.buttonWidth;
    @try {
        // 模拟 SpreadView 刚创建时的默认初始 buttonWidth（30）
        spreadView.buttonWidth = 30.0;
        [(id<ViewControllerBugTesting>)host initNodeLayer];

        NSArray<UIButton *> *addButtons = spreadView.addNodeButton;
        NSArray<UIButton *> *subButtons = spreadView.subNodeButton;
        XCTAssertGreaterThan(addButtons.count, (NSUInteger)0);
        XCTAssertGreaterThan(subButtons.count, (NSUInteger)0);

        CGFloat updatedButtonWidth = spreadView.buttonWidth;
        CGFloat expectedGap = 2.0 * updatedButtonWidth;
        CGFloat actualGap = CGRectGetMinY(addButtons[0].frame) - CGRectGetMinY(subButtons[0].frame);
        XCTAssertEqualWithAccuracy(actualGap, expectedGap, 0.5,
                                   @"initNodeLayer 在更新 buttonWidth(30 -> %.1f) 之前就计算了节点按钮坐标，导致垂直间距为 %.1fpt，与期望值 2*buttonWidth=%.1fpt 不一致",
                                   updatedButtonWidth,
                                   actualGap,
                                   expectedGap);
    } @finally {
        spreadView.buttonWidth = originalButtonWidth;
        [(id<ViewControllerBugTesting>)host initNodeLayer];
        [[NSRunLoop mainRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
}

@end
