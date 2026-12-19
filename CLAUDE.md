# PodsBridge — 项目协作指南（CLAUDE.md）

## 项目是什么

PodsBridge v2：Android 专用的 AirPods 控制工具（AAP over L2CAP、降噪/自适应/对话感知、电量与佩戴、点头/摇头手势、系统音效与耳机 EQ、媒体会话与正在播放、Shizuku 特权通道、HyperOS 3/4 适配）。项目已完成从 `legacy/` 的 Kotlin/Compose 工程到 Flutter + Dart 的迁移，**当前处于持续优化、修复与迭代阶段**：

- **Dart 负责全部协议、状态、算法、持久化语义与 UI**；
- **Kotlin 只做薄 Android 平台通道**（系统 API 封装、前台服务、通知/磁贴/开机、媒体监听等）。
- 包名 `app.podsbridge`，当前版本 `2.5.0+8`（每次更新必须递增，见 `SIGNING.md`），minSdk 29 / compileSdk & targetSdk 35。
- Flutter 3.29.3 / Dart 3.7.2（语言版本 3.6）。运行时仅依赖 Flutter SDK；dev 依赖 `flutter_test`、`flutter_lints`、`args`。不要为小功能随意引入第三方包。

## 当前目标：优化与修改已迁移项目

现在的 Flutter 工程本身就是工作对象，不是待完成的迁移。Claude Code 的主要目标是围绕现有工程做增量优化、问题修复和功能修改：

- 常见方向：协议/连接稳定性、Android 与 HyperOS 适配、UI/UX 打磨（液态玻璃、个性化、Now Playing、响应式、无障碍）、性能与耗电（backdrop/shader 数量、Widget 重建范围、事件队列）、代码清理重构、测试与 CI/文档完善。
- 优先保持现有对外契约与测试契约（通道协议、prefs 键、语义行为、Widget 类型约定）；只做与目标相关的改动，不顺手大改无关模块。
- `legacy/` 不再作为改造对象或追赶目标；只有需要核对旧版协议或既有行为来源时才查阅。
- 可以按 Flutter/Dart 惯例新增功能、抽象与测试，不必复刻 legacy 结构；但不要破坏仍被依赖的核心行为。
- 若优化或修改会有意改变既有行为（尤其涉及黄金夹具、持久化格式、通道 Method/事件、用户可见语义），先向用户说明影响并确认，再同步契约文档、测试与 `PROGRESS.md`。

## 仓库地图

| 路径 | 职责 |
|---|---|
| `legacy/` | 原始 Kotlin/Android 工程，**只读参考（行为/协议基准），禁止任何修改**；不再作为迁移或日常开发目标 |
| `lib/core/` | 纯 Dart 核心：`aap/`（proto_reader、head_codec、aap_protocol）、`audio/effects`、`ble/ble_battery`、`gestures/gestures`、`media/now_playing`、`store/pods_state`、`service/pods_engine`、`storage/`、`format/java_format`、`clock`、`diagnostics/log_sink`。**不得 import Flutter** |
| `lib/platform/` | 平台端口：`PlatformService` 接口 + `AndroidPlatformService`（`MethodChannel('app.podsbridge/platform')` / `EventChannel('app.podsbridge/events')`） |
| `lib/app/` | `PodsAppViewModel` 具体接线（prefs、引擎、串行事件队列、权限、HyperOS/Shizuku 加固）、`platform_effects_backend.dart`、`podsbridge_app.dart`、入口 `lib/main.dart` |
| `lib/ui/` | `app_view_model.dart` 抽象 + `theme/`、`shell/`、`screens/`、`widgets/`、`glass/`（液态玻璃渲染与物理）。Widget 只通过 `AppViewModel` 访问状态与动作 |
| `android/app/src/main/kotlin/app/podsbridge/` | 24 个 Kotlin 文件：`platform/PodsBridgeHost.kt`（52 个 Method）、`PlatformEvents.kt`（18 种事件）、`platform/AudioQualityController.kt`、`aap/AapLink.kt`、`shizuku/`、`audio/`、`media/`、`service/`、`AppIconController.kt`、`HyperOsCompat.kt` 等 |
| `test/` | `core/` 单测与黄金回放、`ui/` Widget 测试（`FakeAppViewModel` + `test_harness.dart`）、`test/fixtures/` 黄金夹具 |
| `tool/` | `legacy_harness/`（JVM 采集器）、`diff_runner.dart` + `diff/` 适配器、`corpus/` 生成脚本、`local_pure_check.py`、`check_version_bump.py` |
| 文档 | `MIGRATION.md`（行为契约）、`OPEN_QUESTIONS.md`（决策）、`PROGRESS.md`（进度与验证记录）、`SIGNING.md`（版本与固定签名）、`android/PLATFORM_CHANNEL.md`（通道协议）、`tool/README.md` |
| `.claude/skills/` | 项目级已安装 skills（Flutter/Dart 架构、测试、UI/UX、响应式、动画等） |

## 硬性规则

- `legacy/` 只读：不修改、不格式化、不重命名；不要改 `.gitattributes`（`* -text`，保留旧文件字节）。
- 黄金夹具 `test/fixtures/**` 由真实 legacy Kotlin 经 `tool/legacy_harness` 生成，是核心行为的回归保护，**期望值不可手改，不可为了通过而放宽**。不改变外部行为的优化/重构必须继续通过 strict 差分；若有意改变旧行为，先向用户确认，再更新契约与测试，不要猜。
- 不为通过测试修改/删除测试或断言；怀疑测试有错先说明。
- `lib/core/**` 与 `tool/diff/**` 保持纯 Dart（不 import Flutter），以便脱离 Flutter SDK 跑差分。
- **完成定义**：对应测试全过 + `flutter analyze` 零告警 + strict 差分通过 + `dart format` 无变更 + 更新 `PROGRESS.md` + 应用改动递增 `pubspec.yaml` 版本，才允许提交。仅文档、`.github/`、`tool/` 等非应用文件改动按 `tool/check_version_bump.py` 规则可跳过版本递增。
- **版本与签名**：每次应用更新必须递增 `pubspec.yaml` 的 `X.Y.Z+N`（CI 由 `tool/check_version_bump.py` 强制）；禁止把 keystore（`.p12`/`.jks`/`.keystore`）、口令或 `android/key.properties` 提交进仓库；发布 APK 只能由 CI 用固定 release key 签名（artifact `PodsBridge-release-apk`，流程见 `SIGNING.md`）。
- 提交信息末尾加 `Co-Authored-By: Claude Code <noreply@anthropic.com>`。不要 `git push`，除非用户明确要求（用户通常通过 GitHub 网页上传同步）；结束时列出需要上传的文件清单。
- 不要声称未实际运行的验证（Android Kotlin 编译、真机行为等）已通过。

## 验证门禁

CI 配置 `.github/workflows/ci.yml`（Flutter 3.29.3 / Java 17 / Gradle 8.10.2）有三个 job：

1. `flutter`：版本递增检查 → `flutter analyze` → `flutter test` →（仅非 PR）解码 GitHub Secrets 中的固定 release keystore、`flutter build apk --release`、`apksigner` 校验签名/固定证书指纹、上传 artifact `PodsBridge-release-apk` → 清理临时 keystore → `dart format` 检查；
2. `legacy-harness`：重新编译旧代码并 `--verify` 全部夹具；
3. `diff`：夹具 schema 校验 + 严格回放。

提交前在本地运行（有 SDK 时）：

```bash
flutter pub get
flutter analyze
flutter test
dart run tool/diff_runner.dart --check-fixtures --fixtures test/fixtures
dart run tool/diff_runner.dart --fixtures test/fixtures        # strict：pending 或差异即失败
dart format --language-version=3.6 --output=none --set-exit-if-changed lib test tool
```

`dart format` 必须加 `--language-version=3.6`：Dart 3.7 formatter 默认 tall style，与仓库现行格式不一致。

本机（Windows，便携工具链在仓库外）：

- Flutter 3.29.3：`D:\Games\deepseek\flutter-local\flutter\bin\flutter.bat`
- Dart 3.7.2：`D:\Games\deepseek\dart-sdk-3.7.2-local\bin\dart.exe`
- JDK 22：`D:\Program Files\Java\jdk-22`；Gradle 用 `~/.gradle/wrapper/dists/gradle-8.9-bin/.../gradle`（或 `gradle`）。用户级 `~/.gradle/gradle.properties` 有失效代理 `127.0.0.1:12000`，构建 harness 时加 `-Dhttp.nonProxyHosts="*" -Dhttps.nonProxyHosts="*"` 并设置 `JAVA_HOME`。
- 校验夹具（与 CI 等价）：

```bash
JAVA_HOME="D:/Program Files/Java/jdk-22" <gradle> -p tool/legacy_harness --no-daemon \
  -Dhttp.nonProxyHosts="*" -Dhttps.nonProxyHosts="*" installDist
for f in test/fixtures/*/*.json; do
  tool/legacy_harness/build/install/legacy-harness/bin/legacy-harness --verify "$f"
done
```

- 本机无 Android SDK，APK 只能由 CI 构建（`flutter build apk --release` 需要 `SIGNING.md` 中的 Secrets）；Android 改动要明确标注「待 CI/真机验证」。纯 Dart 无 Flutter SDK 时可备用 `python tool/local_pure_check.py --dart <dart.exe> --strict-diff`。

## 黄金用例与差分（回归保护）

- 5 份夹具共 **1025 条**：`aap_core.json` 749（proto/head/aap）+ `gestures.json` 63 + `effects.json` 87 + `ble.json` 65 + `media.json` 61；20 个适配命令注册在 `tool/diff/adapters.dart`。当前 strict 回放 1025/1025。
- 修改核心行为：先读现有 Dart 实现、对应测试与 `MIGRATION.md` 契约；`legacy/` 仅用于核对旧行为/协议来源。不改变外部行为的重构或优化必须让 strict 差分继续通过；新增的 Dart 原生逻辑用单测/Widget 测试覆盖。需要新增或重新生成 legacy 夹具时，用 `tool/corpus/gen_aap_fixtures.py` / `gen_core_fixtures.py` 经 harness 生成，不要手工编辑 `expected`。
- 以下 Java/Kotlin 语义差异已在实现中处理，改动时不要退化：数字解析/格式化走 `JavaFormat`（Dart `int.tryParse` 接受前导空白而 Kotlin `toIntOrNull` 不接受）；Float32/Double 位模式与最短十进制；UTF-8 `allowMalformed` 替换字符；`Effects` session 升序（模拟 Java HashMap 迭代）；BLE 只匹配厂商 ID `0x004C`；JSON 中 fixed32 超界按 Gson 窄化为 Int32。
- `--allow-pending` 已废弃，本地与 CI 一律 strict。

## 编码约定

### Dart

- Material 3 + `flutter_lints`；密封类 + switch 表达式表达事件/结果；数据类不可变。
- 平台事件在 `PodsAppViewModel` 中经 `_eventQueue` 串行处理，保持订阅顺序与缓存刷新时机（EarDet/CaLevel 前先刷新音乐活跃/音量）。
- 优化时优先缩小重建/重绘范围、及时释放 controller/spring/shader 资源、避免无意义的 prefs 写入；不要为了局部优化绕过 `AppViewModel`/`PlatformService` 抽象或破坏事件顺序。
- 中文文案硬编码；时间用设备本地时区；数字/十六进制固定 ASCII 点号（不复刻 Locale 逗号小数）。

### UI 设计系统（FlClash 风格，基于已安装 Flutter UI skills）

- 主题在 `lib/ui/theme/app_theme.dart`：通过 `colorsOf(context)` 读取 `AppColors` ThemeExtension 的 `page/card/block/inset/success/warning/error/...`，使用圆角 token（`cardRadius` 26、`largeCardRadius` 30、`blockRadius` 20、`controlRadius` 16、`sheetRadius` 28、`pillRadius`）、`cardDecoration(...)`、`cardShape`、`controlShape`。不要在组件里硬编码颜色/圆角。
- 表面靠 tone 层级而非边框；大圆角卡片 + 柔和阴影；状态色固定（success 绿 / warning 橙 / error 红），不随封面 seed 漂移；seed 主色做明度夹紧，保证深色下对比度；数字使用 tabular figures。
- 响应式：壳层宽度 ≥900 从浮动胶囊底部 dock（`NavigationBar`）切换为侧边 `NavigationRail`；控制页宽度 ≥800 切换双列；内容区有最大宽度约束。测试会按类型查找 `NavigationBar` / `NavigationRail` / `ChoiceChip`，不要随意替换这些组件类型。
- 改 UI 必须在 `test/ui/` 补/改 Widget 测试（用 `FakeAppViewModel` + `test_harness.dart`，默认 800×600 检查 overflow）；改主题或布局时同时检查深色主题与宽/窄屏。
- 独立的 Now Playing 页采用“封面舞台 + 玻璃控制甲板”布局（宽屏 ≥760 双列、窄屏单列）：模糊封面液态玻璃背景（无封面时 seed 渐变回退）、只读波形进度轨（`CustomPaint`，不是 `Slider`）、玻璃音量条（`AppViewModel.musicVolume*`，原生 `audioGetMusicVolumeInfo`/`audioSetMusicVolume`）与“音频音质”卡片（`AppViewModel.audioQuality` / `refreshAudioQuality`，原生 `audioGetAudioQuality` + `audioQuality` 事件，展示 A2DP 编码/采样率/位深/声道与输出路由，缺数据时诚实显示 `音质未检测` + 原因，不伪造码率）。保持恰好一个 `ArtworkBox`、一个 `AppSlider`/`Slider`、既有 `IconButton`/`ProgressRing` 测试契约。
- 噪声控制使用 `GlassNoiseControl`（`lib/ui/glass/glass_noise_control.dart`）：四站连续液态玻璃滑块 通透 → 自适应·低 → 自适应·高 → 降噪，中间两站之间连续映射 `adaptiveLevel` 0..100；自适应模式下长按或向下拉动进入微调（上下移动调整强度，松开提交一次）；`关闭` 是 `SectionCard.trailing` 上独立的 `ModeChip`。保持 `ModeChip` 标签/禁用态与“拖动/长按期间不重复下发、松开提交”的语义。
- 已安装 skills 位于 `.claude/skills/`，不要删除；按任务使用：`flutter-ui-ux`、`flutter-improve-design`、`flutter-adaptive-ui`、`flutter-build-responsive-layout`、`flutter-animations`、`flutter-add-widget-test`、`dart-add-unit-test`、`dart-run-static-analysis`、`flutter-apply-architecture-best-practices` 等。

### 液态玻璃（Liquid Glass，参考 bilalgursen/liquid-glass）

- 着色器 `shaders/liquid_glass.frag` 通过 `pubspec.yaml` 的 `flutter.shaders` 注册；uniform 索引集中在 `lib/ui/glass/glass_shader.dart` 的 `GlassUniformIndex`，必须与 shader 声明顺序一致（`uSize`、`uBack` 由引擎/`ImageFilter.shader` 填充；`uRect` 由 `RenderLiquidGlassFilter` 写入）。不要添加未使用的 uniform、`vec3` 或 uniform 数组（SkSL/Vulkan 布局/索引会变）；`textureLod`、UBO、`fwidth`（SkSL 运行时不支持）不可用。
- `ImageFilter.shader` 仅在 Impeller 可用；`uSize`/`FlutterFragCoord()` 是整个父 pass 的物理像素空间，因此玻璃 rect 必须在 `paint()` 用 `getTransformTo(null) * dpr` 计算并经 `uRect` 传入。uniform/rect 变化必须创建新的 `FragmentShader` + `ImageFilter`，旧 shader 帧后释放。
- 不要在 live backdrop 玻璃外包裹 `Opacity`/`FadeTransition`/`Transform.scale` 或嵌套 `BackdropFilter`（会改变 pass 原点或导致 rect 过期）；页面切换用 `LiquidGlassScope(enabled: false)` 临时回退，press 形变走 `uShapeScale`。特别注意：`RenderOpacity` 即使 opacity=1 也是 repaint boundary，包住移动中的 live lens 会让 `Positioned` 平移只改层 offset 而不重跑 `paint()`，`uRect` 冻结在旧位置，表现为“滑到一定程度被遮挡/消失”；enabled 状态禁止用它包裹透镜（禁用态因 `forceFallback` 才可包）。
- 任何会移动/缩放 live 玻璃面的组件（`GlassSegmentedControl`、`GlassNoiseControl`、`GlassSwitch`、`AppSlider`）都必须传入 `geometryKey`（如 `(left, top, width, height)`），`RenderLiquidGlassFilter` 在同一 uniforms 下几何变化时强制重绘刷新 pass-space `uRect`；同时透镜尺寸与位置必须夹紧在控件/自身列范围内，禁止靠 `Clip.none` 越界滑出屏幕。
- 真实 backdrop 折射只给少量关键控件（dock 面板+移动透镜、宽屏 rail、Hero 按钮、选中的噪声 chip、拖动中的 slider lens/switch knob、NowPlaying 播放键）；其余小控件用 painted 玻璃（`useBackdrop: false`），避免每个控件一次全屏 backdrop flip。
- 测试环境（flutter_tester/Skia）`ImageFilter.isShaderFilterSupported == false`，默认走 `_GlassFallbackPainter`；shader 数学用 `Paint.shader` + `tester.runAsync` 做像素测试，Android 目标用本地 `impellerc.exe` 编译检查。改动后运行 `test/ui/glass_*.dart` 与相关 Widget 测试，并保持 `NavigationBar`/`NavigationRail`/`ChoiceChip`/`Slider`/`IconButton` 等既有类型契约。

### 个性化与外观

- `PersonalizationScreen` 通过 AppBar 的调色板 `IconButton`（tooltip `个性化与外观`）以及控制页顶部的“个性化与外观”卡片两个入口打开（不新增第 5 个 Tab）；设置由 `AppViewModel` 暴露并由 `PodsAppViewModel` 写入 `_prefs`（`main()` 首帧前 `preloadPersonalization()`）：强调色（默认跟随封面，`accent_hex` 按 `#RRGGBB` 字符串持久化，避免 ARGB int 被原生 Int 窄化）、主题模式（system/light/dark）、应用图标（`default`/`glass`/`wave`/`pods`，Android `activity-alias` + `AppIconController`）、减少动画、液态玻璃折射强度（0–150%）与实时背景折射开关（`LiquidGlassConfig`）。“恢复默认个性化”同时重置玻璃设置并处理图标切换失败提示。
- `PodsBridgeApp` 只在 effective seed / themeMode / reduceMotion / glass 配置变化时重建 `MaterialApp`；reduce motion 通过 `MediaQuery.disableAnimations` 与各弹簧组件联动，不覆盖系统无障碍设置（OR 合并）。

### Android 宿主

- 通道契约见 `android/PLATFORM_CHANNEL.md`：`StandardMethodCodec`；字节统一为 `List<int>`（元素 0..255，无符号）；事件为带 `type` 的 JSON map；所有 `EventSink.success` 在主线程调用；无监听时事件进容量 256 的 FIFO 队列。增删 Method/事件必须同步更新该文档。
- 原生保持薄封装，业务逻辑留在 Dart。通知渠道 `pods_status`，偏好文件沿用 `podsbridge`（兼容旧数据）。桌面图标切换使用 `AndroidManifest.xml` 的 4 个 `activity-alias`（`.LauncherDefault/Glass/Wave/Pods`，`MainActivity` 保留为 target）与 `AppIconController`；`audioGetMusicVolumeInfo` 返回 `{ok,volume,min,max,fixed}`；`audioGetAudioQuality` 返回输出路由 + A2DP 编码快照（`AudioQualityController`，A2DP `CODEC_CONFIG_CHANGED` 广播 + 限频反射初始查询；普通 App 不可得的码率/LE Audio 详情不伪造），并发送 `audioQuality` 事件。
- HyperOS 3/4 与 Android 15/16/17（API 37）：保留 `HyperOsCompat` 的版本检测/自启动/电池优化引导、Shizuku 加固、前台服务异常兜底，以及 `aap/AapLink.kt` 的 Android 17 兼容路径（`HiddenApiBypass.newInstance` + 7/9 参 `BluetoothSocket(BluetoothAdapter, BluetoothDevice, ..., ParcelUuid)`，安全通道 `auth/encrypt=true` 并携带 Apple AAP 服务 UUID `74ec2172-0bad-4d01-8f77-997b2be0722a`，再回退旧签名与经典 `createL2capSocket/createInsecureL2capSocket`；`createL2capChannel` 属 LE CoC，不用于 AirPods）。不要移除这些回退。

## 文档与流程

- 开工前先读 `PROGRESS.md` 与相关契约/代码；完成后在 `PROGRESS.md` 如实记录改动、验证结果与未验证项。
- 可并行的工作（调研、审计等）用子代理分担，但改动与验证由自己收口。
- 本地生成的临时测试/截图不要留在仓库（`build/` 已忽略；`test/ui/failures/` 不应提交）。
