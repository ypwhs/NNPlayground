# NNPlayground 发布与上架手册

本文记录版本号、构建、素材规格、App Store Connect 填写项和发布检查清单。实现细节见 [INTERNALS.md](INTERNALS.md)，代码修改约束见 [AGENTS.md](../AGENTS.md)。

## 1. 发布目标

| 项 | 值 |
|---|---|
| App Store 名称 | 神经网络-在你的手机上训练神经网络 |
| App Store id | 1116487840 |
| Bundle ID | `com.yangpeiwen.NNPlayground2` |
| 开发者 | 杨培文（Team `W26WBSVK66`） |
| 支持设备 | iPhone / iPad，iOS 17.0+；普通手机和 iPad 横屏，iOS 27+ phone regular/regular 场景额外支持竖屏 |
| 价格 | 免费，无内购、无广告、无账号 |
| 主分类 | 教育 |

iPad 独立应用 `神经网络`（id 1115132797，bundle `com.yangpeiwen.NNPlayground`）是另一条 App Store 记录，不要与本项目混淆。本项目本次更新会让 iPhone 版变成 iPhone/iPad 通用应用。

## 2. 版本规则

- `MARKETING_VERSION` 用日期式 `YYYY.MM.DD`，例如 `2026.10.24`。
- `CURRENT_PROJECT_VERSION` 目前与 `MARKETING_VERSION` 相同，都用 `YYYY.MM.DD`，例如 `2026.10.24`；App Store 允许 version 与 build 相同。
- 同一天需要第二次上传时，不能加第四段（`2026.10.24.1` 非法）；改用更大的三段 build，例如 `2026.10.2401`，或次日日期 `2026.10.25`。首次上传前确认好后续策略。
- 两个值都在 `NNPlayground.xcodeproj/project.pbxproj` 的 Debug/Release 两处同步修改。
- App Store Connect 的版本号必须大于线上已批准版本（线上是 `1.2`），构建号必须唯一且递增；`2026.10.24` 大于旧 build `2022.11.5`。

## 3. 发布前检查

1. `git status` 干净，版本号与 `Info.plist` 变量正确。
2. `Info.plist` 包含：`ITSAppUsesNonExemptEncryption=false`、`NSPhotoLibraryAddUsageDescription`、横屏 orientations、`UIRequiresFullScreen=true`；无 `UIRequiredDeviceCapabilities`。
3. `Assets.xcassets/AppIcon.appiconset/icon-1024.png` 为 1024×1024、无 alpha。
4. Debug 与 Release 都能构建；有条件时用 Xcode Cloud 或 Distribution 证书归档。
5. iPhone 6.9" 与 iPad 13" 横屏截图齐全，尺寸分别是 2868×1320、2752×2064；中文、英文各一套。
6. App Preview 如提供，时长 15–30 秒，6.9" 规格 1920×886，H.264。
7. 隐私政策 URL、支持 URL 可访问；隐私政策内容与“不收集数据、纯离线运行”一致；应用内无外部网页跳转与网络请求。
8. App 隐私问卷选择“不收集数据”；出口合规选择“不使用非豁免加密”；内容版权与开源致谢已确认。
9. 审核备注写清使用步骤、无账号、无内购/广告、全应用纯本地离线运行、内置使用说明页（无外部网页跳转与网络请求）、相册权限只在长按保存时触发。
10. 提交前在真机/模拟器完整走一遍：启动、训练、暂停、切换数据集、增删层/神经元、保存图片、中英文。

## 4. 构建与上传

2026-10-26 已实测：即使本地钥匙串只有 Apple Development 身份，现有 Xcode Apple 账户仍可通过 **Cloud Managed Apple Distribution** 完成 App Store 分发签名。不能仅凭 `security find-identity` 没有本地 Distribution 身份就判定无法上传。归档、导出和上传均需检查实际退出码与服务端回执；当时账户可用不保证以后一直有效。可选：

### 4.1 Xcode 归档

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild archive \
  -project NNPlayground.xcodeproj \
  -scheme NNPlayground \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath /tmp/NNPlayground.xcarchive
```

在 Xcode 的 Organizer 中 Validate App → Distribute App → App Store Connect。首次需要登录 Apple Developer 账号并让 Xcode 自动管理签名。

### 4.2 Xcode Cloud

工程已有 `NNPlayground.xcodeproj/xcshareddata/xcodecloud/manifest.json`，target 名称为“神经网络”。在 App Store Connect → Xcode Cloud 新建/运行工作流，归档后可直接分发到 TestFlight/App Store。

### 4.3 命令行验证

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
xcodebuild -project NNPlayground.xcodeproj -scheme NNPlayground \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/nnp-release CODE_SIGNING_ALLOWED=NO build
```

## 5. 截图与视频规格

### 5.1 截图

| 设备槽位 | 横屏像素 | 来源模拟器 |
|---|---|---|
| iPhone 6.9" | 2868×1320 | iPhone 18 Pro Max |
| iPad 13" | 2752×2064 | iPad Pro 13-inch (M5) |

- 仅横屏，PNG，RGB，无 alpha，单张 < 8 MB。
- 建议每个语言 3–4 张：训练后的主界面、参数面板、测试数据/二值化输出。
- 截图顺序：主界面 → 参数面板 → 测试数据；第一张放最有代表性的训练结果。
- 中文、英文各一套；App Store Connect 分别上传到对应本地化。

### 5.2 App Preview

- 6.9" 横屏：1920×886，H.264，15–30 秒，无设备边框。
- 建议内容：主界面 → 参数面板选螺旋数据集/加隐藏层 → 10× 训练 → 暂停。
- 视频里出现 Dynamic Island 是屏幕录制的一部分，可保留；不要加真人、手势或第三方素材。

### 5.3 采集方法

1. 用 `simctl` 启动对应模拟器，`status_bar override` 把时间固定为 9:41。
2. 用 XCUITest 把设备方向设为 `landscapeLeft`，驱动真实 UI；iPad 必须先转横屏，否则 `self.view.bounds` 仍是 1024×1366，节点布局会挤在顶部。
3. 截图可用 `XCUIScreen.mainScreen.screenshot` 附件；导出的 PNG 带 EXIF orientation 8，需转置后才是 2868×1320/2752×2064。
4. 视频用 `simctl io recordVideo --codec=h264`，后期裁到 15–30 秒并缩放到 1920×886。
5. 截图和视频不提交仓库，放到发布素材目录或 PR 附件。

## 6. App Store Connect 填写项

| 字段 | 中文 | 英文 |
|---|---|---|
| 名称 | 神经网络-在你的设备上训练神经网络（或保持原名“手机”） | Neural Network Playground |
| 副标题 | 可视化训练，看懂神经网络 | Train & visualize neural nets |
| 关键词 | 神经网络,深度学习,机器学习,AI,人工智能,教学,可视化,训练,模型 | neural network,deep learning,machine learning,AI,education,visualization,training,playground |
| 宣传文本 | 见发布素材 `03_元数据` | 同左 |
| 描述 | 见发布素材 `03_元数据` | 同左 |
| 版本说明 | 见发布素材 `03_元数据` | 同左 |
| 支持 URL | `https://ypw.io/nnplayground/support/` | 同左 |
| 营销 URL | 留空（不再依赖 GitBook） | 同左 |
| 隐私政策 URL | `https://ypw.io/nnplayground/privacy/` | 同左 |
| 版权 | `© 2016-2026 杨培文` | 同左 |

隐私问卷：Data Not Collected；Tracking：No；第三方 SDK：无。
出口合规：`ITSAppUsesNonExemptEncryption=false`，选择“不使用非豁免加密”。
年龄分级：4+。
审核备注：说明无需登录、无内购/广告、全应用纯本地离线运行（内置使用说明页，无外部网页跳转与网络请求）、相册权限只在长按保存时触发。

## 7. 2026-10-24 发布记录

- 版本：`2026.10.24`，build `2026.10.24`（version 与 build 相同，沿用旧工程写法）。
- 变更：iPhone/iPad 通用支持、iPhone Duo 横屏适配、Duo 内屏右上角为状态栏/灵动岛/通知/定位指示预留 80pt（按 size class 区分内屏与折叠外屏）、UIScene 生命周期、安全区布局、英文文案优化、相册写入权限、出口合规声明。
- 已验证：Debug/Release 构建通过；iPhone 18 Pro Max、iPhone 17e、iPhone SE 3、iPhone Duo、iPad Air 13-inch (M4)、iPad Pro 13-inch (M5) 安装启动；中英文截图与中文 App Preview 已生成。
- 未完成：本机无 Distribution 证书，尚未归档上传；iPad 端参数面板为拉伸布局；iPhone 6.9" 横屏下右侧 loss 数字标签被压缩，只显示 loss 曲线（不影响提交）。
- 素材目录：桌面 `2026-10-24/`，包含截图、视频、元数据、隐私政策、审核备注、构建说明和校验清单。

## 8. 2026-10-26 适配复查补充

- 已修复双向横屏的左右安全区、Duo 内屏竖屏黑边及紧凑屏幕统计文字/曲线被压缩的问题。版本仍保持已确认的 `2026.10.24`，未自动改变营销或构建版本。
- 当前六台模拟器（18 Pro Max、17e、SE3、iPad Pro 13 M5、Duo 内屏、Duo 外屏）完成三种方向请求和实际操作，共 18 项 UI 测试、54 张带系统黑色遮罩原图；自动断言通过，全部原图逐张目视复核。另 10 项单元测试通过，Release 模拟器构建成功。
- iPad 左右横屏截图均正向；物理设备竖持但应用保持横屏时，portrait 请求的三张原始屏幕截图为竖画布、内容侧转 90°，不作为可直接上传的正向商店图片。普通手机和 Duo 外屏的 portrait 请求不表示启用了竖屏。
- 截图和原始日志保存在桌面 `2026-10-26/全机型最终复查/`。复用流程见 [测试说明](../tests/README.md)，必须明确选择当前点亮显示器并保留 `--mask=black`；不能用无遮罩截图判定摄像头适配。
- 以上是模拟器逐方向启动验证，不涵盖连续折叠/训练中旋转/真机。此前商店截图与视频仍为旧布局，上架前需按最终版本重新生成中英文商店截图和中文视频；此批中文调试证据不能直接替代整套上架素材。
- 54 张最新原图已作为 GitHub 附件发布至 [PR #7](https://github.com/ypwhs/NNPlayground/pull/7)，统一为每行最多两图、等宽保比例；其余状态按机型折叠，旧版截图独立保留。全部附件已逐张核验公开可读且 SHA-256 与原图一致。画廊生成器见 [build_layout_gallery.py](../tests/build_layout_gallery.py)，离线画廊和完整原图压缩包保存在本轮桌面目录。
- GitHub CLI 本身未单独登录，但已使用本仓库现有 Git 凭据完成 API 上传与正文更新。master 同条件图像对照、Distribution 签名和 App Store 上传仍未完成。未经明确授权不合并 PR。

## 9. 2026-11-21 4.3(a) 图标重复处理

- 2026-11-20 提交 `2026.10.24`（build `2026.10.24`）；审核于 2026-11-21 以 **4.3(a)** 拒绝：图标与商店中另一款 App 完全相同。
- 核实：另一款是同一开发者 2020 年上架的 iPad 独立版《神经网络》（id `1115132797`）。iPhone 版 1.2 商店图标、iPad 版商店图标与 `2026.10.24` 构建图标是同一张图；iPhone 版在 2020 年改图标前使用的独立图标仍在仓库历史中。
- 处理：恢复 iPhone 版原始图标（`93a3bbc^` 的 `Icon-60@3x.png`），1024 主图与全部尺寸由该 180px 素材重采样；构建号改为 `2026.11.21`，版本号保持 `2026.10.24` 以复用已建版本、截图与预览；审核备注补充 4.3(a) 说明后重新提审。
- 版本规则补充：重新上传同一版本时 `CURRENT_PROJECT_VERSION` 可单独递增，不必与 `MARKETING_VERSION` 相同。
- 2026-11-21 12:50 重新提交成功：版本 `2026.10.24`、构建 `2026.11.21`、手动发布，reviewSubmission `121605cf-4de6-40aa-983c-0db225b1f792` 状态 `WAITING_FOR_REVIEW`。

## 10. 2026-12-25 离线内置说明页与 TestFlight 提测记录

- 版本：`2026.12.25`，构建号：`2026.12.25`（Debug 与 Release 同步更新）。
- 变更摘要：
  - 新增纯原生离线内置使用说明页（完整还原原版 4 篇图文说明与 2 张原图，支持点击原图双指缩放），移除外部网页跳转与网络权限（`com.apple.security.network.client`）。
  - 隐私政策与支持页面切换至 `https://ypw.io/nnplayground/privacy/` 与 `https://ypw.io/nnplayground/support/`。
  - 修复正则化切换未生效、内存泄漏、后台导图并发安全与 iPad 保存相册弹窗兼容问题，并补齐中英文存图及权限提示。
- 归档与校验：`NNPlaygroundTests` 17/17 通过；Release 真机归档成功；`Info.plist` 内嵌 `ITSAppUsesNonExemptEncryption=false`；`otool -L` 确认零网络框架链接；签名权限不含 `com.apple.security.network.client`。
- TestFlight 分发：通过 Cloud Managed Apple Distribution 上传至 App Store Connect；构建 `dee8518d-21e7-44e2-aa5a-fc4d3d032992` 处理状态为 `VALID`，`usesNonExemptEncryption=false`，已写入中英文测试说明并进入内部测试组 `IN_BETA_TESTING`（`autoNotifyEnabled=true`），已触发测试员邀请通知，待实机测试通过后再提交审核与合并 PR #10。

## 11. 2026-12-28 手绘数据分布功能与 TestFlight 提测记录

- 版本：`2026.12.28`，构建号：`2026.12.28`（Debug 与 Release 同步更新）。
- 变更摘要：
  - 新增纯原生手绘数据分布编辑器（`CustomDatasetViewController.swift`），支持蓝（+1）/橙（-1）绘制、橡皮擦、三档笔刷散布、撤销/清空与本地持久化，主界面热图左上角新增快捷入口。
  - 设置面板 `SpreadView` 左侧单列新增第 5 个手绘数据集缩略图按钮，并按可用高度动态缩放 5 个数据集按钮尺寸与间距。
  - `ViewController.mm` 支持 `Custom` 数据集、按类别分层洗牌切分训练/测试集、可选抖动噪声与小样本（少于 batch）梯度冲刷修复及除零保护。
  - 补齐中英文 `draw.*` 本地化文案，新增 6 项单元测试与多机型界面测试。
- 归档与校验：`NNPlaygroundTests` 23/23 通过；`iPhone 18 Pro Max`（`testCustomDrawnDatasetChinese`、`testLeft`、`testGuideChinese`）、`iPhone 17e`（`testCustomDrawnDatasetChinese`）、`iPad Pro 13-inch (M5)`（`testCustomDrawnDatasetChinese`、`testStoreIPadSaveSheetCancel`）全部通过；Release 真机归档成功；`Info.plist` 内嵌 `ITSAppUsesNonExemptEncryption=false`；`otool -L` 确认零网络框架链接；签名权限不含 `com.apple.security.network.client`。
- TestFlight 上传状态：通过 Cloud Managed Apple Distribution 上传至 App Store Connect 成功（`EXPORT SUCCEEDED`）；`buildUpload` `5ce6b653-b260-47e0-8da2-d9bb71bf457b` 已处理完成（`COMPLETE` / `VALID`）。

### 11.1 构建 `2026.12.2801`（手绘入口位置优化）

- 版本：`2026.12.28`，构建号：`2026.12.2801`（Debug 与 Release 同步更新）。
- 变更摘要：移除热图左上角悬浮手绘按钮，避免遮挡热图与样本点；将 `36×36` 圆形手绘入口按钮移至热图下方「显示测试数据 / 离散化输出」复选框右侧并与热图右齐，为中英文复选框文案添加最小 `0.82` 缩放保护。
- 归档与校验：`NNPlaygroundTests` 23/23 通过；`iPhone 18 Pro Max`（手绘、`testLeft`、`testStoreEnglish`）、`iPhone 17e`（手绘）、`iPad Pro 13-inch (M5)`（手绘、`testStoreIPadSaveSheetCancel`）全通过；Release 真机归档成功；`ITSAppUsesNonExemptEncryption=false`；`otool -L` 确认零网络框架链接；entitlements 不含 `com.apple.security.network.client`。
- TestFlight 上传状态：通过 Cloud Managed Apple Distribution 上传至 App Store Connect 成功（`EXPORT SUCCEEDED`）；构建 `212f05c9-388a-4c2f-bf2b-cf21eb06abcc`（`2026.12.2801`）处理状态为 `VALID`，`usesNonExemptEncryption=false`，已补齐中英文测试说明。
- App Store 提审记录：2026-12-29 01:26 已创建并提交 `2026.12.28`（构建 `2026.12.2801`、`versionId` `8ef28b14-449d-4385-b2d3-6bca4933bf3e`、`AFTER_APPROVAL` 过审自动发布），同步更新中英文版本说明、简介与审核备注；`reviewSubmission` `b7dbfe1c-3cb6-4c3e-99a5-64645d6a09aa` 与版本状态均为 `WAITING_FOR_REVIEW`。
