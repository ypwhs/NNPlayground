#import <XCTest/XCTest.h>

@interface NNPlaygroundUITests : XCTestCase
@end

@implementation NNPlaygroundUITests

- (void)capturePhase:(NSString *)phase {
    // 给 Debug 诊断快照留出刷新时间；宿主脚本在标记后捕获带硬件遮罩的屏幕。
    [NSThread sleepForTimeInterval:0.6];
    NSLog(@"LAYOUT_CAPTURE_READY %@", phase);
    [NSThread sleepForTimeInterval:6];
}

- (void)exerciseOrientation:(NSInteger)orientation name:(NSString *)name {
    self.continueAfterFailure = NO;
    // 界面左右横屏与设备左右朝向相反；同步物理方向，避免 iPad 截图内容倒置。
    UIDeviceOrientation deviceOrientation = UIDeviceOrientationPortrait;
    if (orientation == UIInterfaceOrientationLandscapeLeft) deviceOrientation = UIDeviceOrientationLandscapeRight;
    if (orientation == UIInterfaceOrientationLandscapeRight) deviceOrientation = UIDeviceOrientationLandscapeLeft;
    XCUIDevice.sharedDevice.orientation = deviceOrientation;
    XCUIApplication *app = [[XCUIApplication alloc] init];
    app.launchArguments = @[@"-AppleLanguages", @"(zh-Hans)", @"-AppleLocale", @"zh_CN",
                           @"-NNPReviewOrientation", [@(orientation) stringValue]];
    [app launch];
    XCUIElement *run = app.buttons[@"reviewRun"];
    XCTAssertTrue([run waitForExistenceWithTimeout:10]);

    [app.buttons[@"reviewStep"] tap];
    [app.buttons[@"reviewSpeed"] tap];
    XCTAssertTrue([app.staticTexts[@"reviewSpeedLabel"] waitForExistenceWithTimeout:3]);
    [app.buttons[@"reviewSpeed"] tap];
    XCTAssertFalse(app.staticTexts[@"reviewSpeedLabel"].isHittable);
    [run tap];
    [NSThread sleepForTimeInterval:3];
    [run tap];
    [self capturePhase:[name stringByAppendingString:@"-trained"]];

    [app.buttons[@"reviewConfigure"] tap];
    XCTAssertTrue([app.buttons[@"reviewXor"] waitForExistenceWithTimeout:5]);
    [app.buttons[@"reviewXor"] tap];
    [app.buttons[@"reviewCircle"] tap];
    [app.buttons[@"reviewAddLayer"] tap];
    [app.buttons[@"reviewSubLayer"] tap];
    [self capturePhase:[name stringByAppendingString:@"-settings"]];

    // 以已显示的控件为坐标基准，避免折叠设备 app.frame 仍是旧屏幕范围。
    // 点击数据按钮右侧空白，走原有关闭手势，不新增测试专用关闭操作。
    XCUICoordinate *blank = [[app.buttons[@"reviewCircle"] coordinateWithNormalizedOffset:CGVectorMake(1, 0.5)]
                             coordinateWithOffset:CGVectorMake(8, 0)];
    [blank tap];
    XCTAssertTrue([run waitForExistenceWithTimeout:5]);
    [app.buttons[@"reviewReset"] tap];
    [self capturePhase:[name stringByAppendingString:@"-reset"]];
}

- (void)testLeft { [self exerciseOrientation:UIInterfaceOrientationLandscapeLeft name:@"left"]; }
- (void)testRight { [self exerciseOrientation:UIInterfaceOrientationLandscapeRight name:@"right"]; }
- (void)testPortrait { [self exerciseOrientation:UIInterfaceOrientationPortrait name:@"portrait"]; }

// 商店路径与既有布局诊断分开；只操作真实控件，不注入模型或改变生产布局。
- (XCUIApplication *)launchStoreLanguage:(NSString *)language {
    self.continueAfterFailure = NO;
    XCUIDevice.sharedDevice.orientation = UIDeviceOrientationLandscapeRight;
    XCUIApplication *app = [[XCUIApplication alloc] init];
    BOOL chinese = [language isEqualToString:@"zh-Hans"];
    app.launchArguments = @[@"-AppleLanguages", chinese ? @"(zh-Hans)" : @"(en)",
                           @"-AppleLocale", chinese ? @"zh_CN" : @"en_US",
                           @"-NNPReviewOrientation", @"4"];
    [app launch];
    XCTAssertTrue([app.buttons[@"reviewRun"] waitForExistenceWithTimeout:15]);
    [NSThread sleepForTimeInterval:1];
    NSString *loss = chinese ? @"训练误差" : @"Train loss";
    XCUIElement *lossLabel = [app.staticTexts matchingPredicate:[NSPredicate predicateWithFormat:@"label CONTAINS[c] %@", loss]].firstMatch;
    XCTAssertTrue(lossLabel.exists);
    NSLog(@"STORE_LANGUAGE %@", language);
    return app;
}

- (void)captureStoreLanguage:(NSString *)language phase:(NSString *)phase {
    [NSThread sleepForTimeInterval:0.8];
    NSLog(@"STORE_CAPTURE_READY %@ %@", language, phase);
    [NSThread sleepForTimeInterval:5];
}

- (void)tapStoreCheck:(NSString *)kind app:(XCUIApplication *)app language:(NSString *)language {
    BOOL chinese = [language isEqualToString:@"zh-Hans"];
    NSString *title = [kind isEqualToString:@"test_data"]
        ? (chinese ? @"显示测试数据" : @"Show Test Data")
        : (chinese ? @"离散化输出" : @"Binary Output");
    XCUIElement *button = [app.buttons matchingPredicate:[NSPredicate predicateWithFormat:@"label CONTAINS %@", title]].firstMatch;
    XCTAssertTrue([button waitForExistenceWithTimeout:5]);
    XCTAssertTrue(button.isHittable);
    XCTAssertGreaterThan(button.frame.size.width, 0);
    XCTAssertGreaterThan(button.frame.size.height, 0);
    NSLog(@"STORE_CONTROL %@ label=%@ frame=%@", kind, button.label, NSStringFromCGRect(button.frame));
    // 自绘 Swift CheckButton 的复选框位于控件左侧；坐标始终基于本次可见元素的真实 frame。
    [[button coordinateWithNormalizedOffset:CGVectorMake(0.06, 0.5)] tap];
}

- (void)closeStoreSettings:(XCUIApplication *)app {
    XCUIElement *circle = app.buttons[@"reviewCircle"];
    XCTAssertTrue(circle.isHittable);
    [[[circle coordinateWithNormalizedOffset:CGVectorMake(1, 0.5)]
      coordinateWithOffset:CGVectorMake(8, 0)] tap];
    XCTAssertTrue(app.buttons[@"reviewRun"].isHittable);
}

- (void)trainStoreApp:(XCUIApplication *)app seconds:(NSTimeInterval)seconds {
    [app.buttons[@"reviewSpeed"] tap];
    [app.buttons[@"reviewRun"] tap];
    [NSThread sleepForTimeInterval:seconds];
    [app.buttons[@"reviewRun"] tap];
    [app.buttons[@"reviewSpeed"] tap];
}

- (void)exerciseStoreLanguage:(NSString *)language {
    XCUIApplication *app = [self launchStoreLanguage:language];
    [self trainStoreApp:app seconds:6];
    [self captureStoreLanguage:language phase:@"01-circle-trained"];

    [app.buttons[@"reviewConfigure"] tap];
    XCTAssertTrue([app.buttons[@"reviewXor"] waitForExistenceWithTimeout:5]);
    [app.buttons[@"reviewXor"] tap];
    [app.buttons[@"reviewAddLayer"] tap];
    [self captureStoreLanguage:language phase:@"02-network-settings"];
    [self closeStoreSettings:app];

    [self trainStoreApp:app seconds:6];
    [self tapStoreCheck:@"test_data" app:app language:language];
    [self captureStoreLanguage:language phase:@"03-xor-test-data"];
    [self tapStoreCheck:@"binary" app:app language:language];
    [self captureStoreLanguage:language phase:@"04-binary-output"];
}

- (void)testStoreChinese { [self exerciseStoreLanguage:@"zh-Hans"]; }
- (void)testStoreEnglish { [self exerciseStoreLanguage:@"en"]; }

- (void)testStoreVideoChinese {
    XCUIApplication *app = [self launchStoreLanguage:@"zh-Hans"];
    NSLog(@"STORE_VIDEO_BEGIN zh-Hans");
    // 主机收到标记后启动明确显示器录屏；此处保留真正应用静止画面作开场。
    [NSThread sleepForTimeInterval:2];
    [app.buttons[@"reviewRun"] tap];
    [NSThread sleepForTimeInterval:4];
    [app.buttons[@"reviewSpeed"] tap];
    [NSThread sleepForTimeInterval:3];
    [app.buttons[@"reviewRun"] tap];
    [self tapStoreCheck:@"test_data" app:app language:@"zh-Hans"];
    [NSThread sleepForTimeInterval:2];
    [self tapStoreCheck:@"binary" app:app language:@"zh-Hans"];
    [NSThread sleepForTimeInterval:2];
    [app.buttons[@"reviewConfigure"] tap];
    XCTAssertTrue([app.buttons[@"reviewXor"] waitForExistenceWithTimeout:5]);
    [NSThread sleepForTimeInterval:2];
    [app.buttons[@"reviewXor"] tap];
    [app.buttons[@"reviewAddLayer"] tap];
    [NSThread sleepForTimeInterval:2];
    [self closeStoreSettings:app];
    [app.buttons[@"reviewRun"] tap];
    [NSThread sleepForTimeInterval:4];
    [app.buttons[@"reviewRun"] tap];
    [NSThread sleepForTimeInterval:2];
    NSLog(@"STORE_VIDEO_END zh-Hans");
    [NSThread sleepForTimeInterval:2];
}

- (void)testStoreIPadSaveSheetCancel {
    XCUIApplication *app = [self launchStoreLanguage:@"zh-Hans"];
    XCUIElement *testData = [app.buttons matchingPredicate:
        [NSPredicate predicateWithFormat:@"label CONTAINS %@", @"显示测试数据"]].firstMatch;
    XCTAssertTrue(testData.isHittable);
    CGRect frame = testData.frame;
    // 热图与该按钮等宽，紧贴其上方8pt；由真实可见frame推导中心，不硬编码iPad尺寸。
    CGFloat offsetY = -(frame.size.width / 2 + frame.size.height / 2 + 8);
    XCUICoordinate *heatCenter = [[testData coordinateWithNormalizedOffset:CGVectorMake(0.5, 0.5)]
                                 coordinateWithOffset:CGVectorMake(0, offsetY)];
    NSLog(@"STORE_IPAD_SAVE_BEGIN testData=%@ offsetY=%.2f", NSStringFromCGRect(frame), offsetY);
    [heatCenter pressForDuration:1.0];
    XCUIElement *sheet = app.sheets[@"保存到相册"];
    XCUIElement *confirm = app.buttons[@"确定"];
    BOOL appeared = [sheet waitForExistenceWithTimeout:8] && [confirm waitForExistenceWithTimeout:3];
    NSLog(@"STORE_IPAD_SAVE_RESULT sheet=%d confirm=%d appState=%lu", sheet.exists, confirm.exists, (unsigned long)app.state);
    XCTAssertTrue(appeared, @"长按热图应弹出「保存到相册」菜单与「确定」按钮；若应用已退出，检查原始崩溃日志");
    XCTAssertEqual(app.state, XCUIApplicationStateRunningForeground);
    XCTAttachment *sheetAttachment = [XCTAttachment attachmentWithScreenshot:XCUIScreen.mainScreen.screenshot];
    sheetAttachment.name = @"iPad-save-sheet";
    sheetAttachment.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:sheetAttachment];
    NSLog(@"STORE_IPAD_SAVE_HIERARCHY %@", app.debugDescription);

    XCUIElement *cancel = app.buttons[@"取消"];
    if (cancel.exists) {
        [cancel tap];
    } else {
        // iPadOS Popover 样式 ActionSheet 默认隐藏取消按钮，点击外部遮罩关闭。
        XCUIElement *dismissRegion = app.otherElements[@"PopoverDismissRegion"];
        XCTAssertTrue([dismissRegion waitForExistenceWithTimeout:3]);
        [[dismissRegion coordinateWithNormalizedOffset:CGVectorMake(0.1, 0.5)] tap];
    }
    XCTAssertTrue([sheet waitForNonExistenceWithTimeout:5]);
    XCTAssertTrue(app.buttons[@"reviewRun"].isHittable);
    NSLog(@"STORE_IPAD_SAVE_CANCELLED");
}

- (void)exerciseGuideLanguage:(NSString *)language {
    XCUIApplication *app = [self launchStoreLanguage:language];
    [app.buttons[@"reviewConfigure"] tap];
    XCUIElement *infoButton = app.buttons[@"introduceButton"];
    XCTAssertTrue([infoButton waitForExistenceWithTimeout:5]);
    [infoButton tap];

    XCUIElement *segments = app.segmentedControls[@"guideSegmentedControl"];
    XCUIElement *done = app.buttons[@"guideDone"];
    XCTAssertTrue([segments waitForExistenceWithTimeout:5]);
    XCTAssertTrue([done waitForExistenceWithTimeout:5]);
    XCTAssertEqual(segments.buttons.count, 4);

    XCUIElement *scrollView = app.scrollViews[@"guideScrollView"];
    XCTAssertTrue([scrollView waitForExistenceWithTimeout:5]);

    [NSThread sleepForTimeInterval:0.5];
    NSLog(@"GUIDE_CAPTURE_READY %@-overview", language);
    [NSThread sleepForTimeInterval:1.0];

    // 验证首页「更多 →」应用内跳转按钮直接切到「激活函数」页
    XCUIElement *moreAct = app.buttons[@"guideMoreActivation"];
    [scrollView swipeUp];
    XCTAssertTrue([moreAct waitForExistenceWithTimeout:5]);
    [moreAct tap];
    [NSThread sleepForTimeInterval:0.5];
    NSLog(@"GUIDE_CAPTURE_READY %@-activation", language);
    [NSThread sleepForTimeInterval:1.0];

    // 验证点击原图可打开全屏双指缩放查看器并正常关闭
    XCUIElement *actImage = app.images[@"guideActivationImage"];
    XCTAssertTrue([actImage waitForExistenceWithTimeout:5]);
    [actImage tap];
    XCUIElement *zoomDone = app.buttons[@"guideZoomDone"];
    XCTAssertTrue([zoomDone waitForExistenceWithTimeout:5]);
    [NSThread sleepForTimeInterval:0.5];
    NSLog(@"GUIDE_CAPTURE_READY %@-zoom", language);
    [NSThread sleepForTimeInterval:0.8];
    [zoomDone tap];
    XCTAssertTrue([segments waitForExistenceWithTimeout:5]);

    XCUIElement *regTab = [segments.buttons elementBoundByIndex:2];
    XCTAssertTrue(regTab.exists);
    [regTab tap];
    [NSThread sleepForTimeInterval:0.5];
    NSLog(@"GUIDE_CAPTURE_READY %@-regularization", language);
    [NSThread sleepForTimeInterval:1.0];

    XCUIElement *lrTab = [segments.buttons elementBoundByIndex:3];
    XCTAssertTrue(lrTab.exists);
    [lrTab tap];
    [NSThread sleepForTimeInterval:0.5];
    NSLog(@"GUIDE_CAPTURE_READY %@-learning_rate", language);
    [NSThread sleepForTimeInterval:1.0];
    [scrollView swipeUp];
    [NSThread sleepForTimeInterval:0.5];
    NSLog(@"GUIDE_CAPTURE_READY %@-learning_rate_image", language);
    [NSThread sleepForTimeInterval:1.0];

    [done tap];
    XCTAssertTrue([app.buttons[@"reviewRun"] waitForExistenceWithTimeout:5]);
    XCTAssertTrue(app.buttons[@"reviewRun"].isHittable);
    NSLog(@"GUIDE_TEST_DONE %@", language);
}

- (void)testGuideChinese { [self exerciseGuideLanguage:@"zh-Hans"]; }
- (void)testGuideEnglish { [self exerciseGuideLanguage:@"en"]; }

- (void)testCustomDrawnDatasetChinese {
    XCUIApplication *app = [self launchStoreLanguage:@"zh-Hans"];
    XCUIElement *drawEntry = app.buttons[@"drawDatasetButton"];
    XCTAssertTrue([drawEntry waitForExistenceWithTimeout:5]);
    [drawEntry tap];

    XCUIElement *canvas = app.otherElements[@"drawCanvasView"];
    XCTAssertTrue([canvas waitForExistenceWithTimeout:5]);
    XCUIElement *clearBtn = app.buttons[@"drawClearButton"];
    if (clearBtn.exists && clearBtn.isEnabled) {
        [clearBtn tap];
    }
    XCUIElement *countLabel = app.staticTexts[@"drawCountLabel"];
    XCTAssertTrue(countLabel.exists);
    NSString *initialCount = countLabel.label;

    // 蓝点绘制（弧形外环上侧与左下）
    XCUICoordinate *b1 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.20, 0.28)];
    XCUICoordinate *b2 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.50, 0.16)];
    XCUICoordinate *b3 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.80, 0.28)];
    [b1 pressForDuration:0.05 thenDragToCoordinate:b2];
    [b2 pressForDuration:0.05 thenDragToCoordinate:b3];
    XCUICoordinate *b4 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.20, 0.72)];
    XCUICoordinate *b5 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.50, 0.84)];
    XCUICoordinate *b6 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.80, 0.72)];
    [b4 pressForDuration:0.05 thenDragToCoordinate:b5];
    [b5 pressForDuration:0.05 thenDragToCoordinate:b6];

    // 切换到橙色工具绘制（中间横向 S 型岛屿）
    XCUIElement *orangeTool = app.buttons[@"drawToolOrange"];
    XCTAssertTrue([orangeTool waitForExistenceWithTimeout:3]);
    [orangeTool tap];
    XCUICoordinate *o1 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.32, 0.50)];
    XCUICoordinate *o2 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.50, 0.44)];
    XCUICoordinate *o3 = [canvas coordinateWithNormalizedOffset:CGVectorMake(0.68, 0.56)];
    [o1 pressForDuration:0.05 thenDragToCoordinate:o2];
    [o2 pressForDuration:0.05 thenDragToCoordinate:o3];

    XCTAssertNotEqualObjects(countLabel.label, initialCount, @"绘制后点数应更新");

    // 测试撤销并补画
    NSString *beforeUndo = countLabel.label;
    XCUIElement *undoBtn = app.buttons[@"drawUndoButton"];
    XCTAssertTrue(undoBtn.isEnabled);
    [undoBtn tap];
    XCTAssertNotEqualObjects(countLabel.label, beforeUndo, @"撤销后点数应变化");
    [o2 pressForDuration:0.05 thenDragToCoordinate:o3];

    [NSThread sleepForTimeInterval:0.4];
    XCTAttachment *editorShot = [XCTAttachment attachmentWithScreenshot:XCUIScreen.mainScreen.screenshot];
    editorShot.name = @"custom-draw-editor";
    editorShot.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:editorShot];
    NSLog(@"CUSTOM_DRAW_CAPTURE_READY editor");

    // 应用并开始训练
    XCUIElement *applyTrain = app.buttons[@"drawApplyTrainButton"];
    XCTAssertTrue(applyTrain.isEnabled);
    [applyTrain tap];
    XCTAssertTrue([app.buttons[@"reviewRun"] waitForExistenceWithTimeout:5]);
    [app.buttons[@"reviewSpeed"] tap];
    [NSThread sleepForTimeInterval:3.5];
    [app.buttons[@"reviewRun"] tap];

    [NSThread sleepForTimeInterval:0.4];
    XCTAttachment *trainedShot = [XCTAttachment attachmentWithScreenshot:XCUIScreen.mainScreen.screenshot];
    trainedShot.name = @"custom-draw-trained";
    trainedShot.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:trainedShot];
    NSLog(@"CUSTOM_DRAW_CAPTURE_READY trained");

    // 打开设置面板查看第 5 个手绘数据集缩略图并用原空白点击方式关闭
    [app.buttons[@"reviewConfigure"] tap];
    XCUIElement *customDataBtn = app.buttons[@"reviewCustomData"];
    XCTAssertTrue([customDataBtn waitForExistenceWithTimeout:5]);
    XCTAssertTrue(customDataBtn.isHittable);
    [NSThread sleepForTimeInterval:0.4];
    XCTAttachment *settingsShot = [XCTAttachment attachmentWithScreenshot:XCUIScreen.mainScreen.screenshot];
    settingsShot.name = @"custom-draw-settings";
    settingsShot.lifetime = XCTAttachmentLifetimeKeepAlways;
    [self addAttachment:settingsShot];
    NSLog(@"CUSTOM_DRAW_CAPTURE_READY settings");

    [self closeStoreSettings:app];
    XCTAssertTrue(app.buttons[@"reviewRun"].isHittable);
}
@end
