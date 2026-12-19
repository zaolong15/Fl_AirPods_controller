# 迁移进度（PROGRESS）

## 已确认决策（2026-12-19）

| 编号 | 决策 |
|---|---|
| Q1 | 仅 Android；Dart/Flutter 承担全部状态、协议、算法与 UI；Android 侧保留薄的原生平台通道（Kotlin）。Palette 取色优先原生通道，若不可行再走纯 Dart（M13 前定）。 |
| Q2 | `git init`；旧工程原样移动到 `legacy/`（40 个文件哈希核对一致）；Flutter 工程位于仓库根目录；旧 CI 留在 `legacy/.github/workflows/build.yml`。 |
| Q3 | 构建/测试/差分校验由 GitHub Actions 执行（`.github/workflows/ci.yml`）；本机不安装 Flutter/Dart/Android SDK。旧代码黄金采集器用本机 JDK 22 + 缓存 Gradle 8.9 可运行（生成黄金值时使用）。 |
| Q4 | UI 按新设计重构：现代简约、轻量化、Material Design 3、卡片式仪表盘（不做 Compose 像素级复刻）。数值/文案差分口径：字节/整数/字符串逐位一致；Float/颜色允许在 fixture 注明容差；lint = `flutter analyze` 零告警，`dart format` 检查。 |
| Q5（默认） | 保留 `app.podsbridge`、`2.3.0+4`、应用名 `PodsBridge`、通知渠道 `pods_status`；兼容读取旧 `podsbridge` SharedPreferences（一次性迁移，M13 实现）。 |
| Q6（默认） | 中文文案硬编码；时间用设备本地时区；数字/十六进制格式固定 ASCII/点号（不复刻 Locale 逗号小数点）。 |
| Q7（默认） | 不迁移旧死代码/半成品 API（`ShizukuBridge.hardenStandby`、`AapCtl.STEM_CONFIG`、`Ringer.ringing`），在模块记录中说明。 |

其余未特别确认的 Q8–Q39 按 `OPEN_QUESTIONS.md` 的「建议」执行（原样保留旧行为），进入对应模块前在 `PROGRESS.md` 记录。

## 阶段状态

| 阶段 | 状态 | 说明 |
|---|---|---|
| 阶段 1：只读摸底 | 完成 | 产出 `MIGRATION.md`、`OPEN_QUESTIONS.md`；未改动旧代码。 |
| 阶段 2：骨架 + 黄金用例 + 差分基建 | 进行中（本地可验证部分已验证，CI 待首次触发） | 见下。 |
| 阶段 3：逐模块迁移 | 进行中（M1 已实现，待 CI 验证） | 顺序：M1 ProtoReader → M2 HeadCodec → M3 AAP protocol → … |

## 阶段 2 交付清单

- [x] git 基线提交 `089e635`：原 Kotlin/Android 工程移入 `legacy/`（只移动不改内容），迁移文档与 `.claude/skills` 一并入库；`.gitattributes` 关闭换行规范化以保留旧字节。
- [x] Flutter 工程骨架（根目录）：`pubspec.yaml`（`2.3.0+4`，Flutter 3.29.3 / Dart ^3.6.0）、`analysis_options.yaml`（`flutter_lints`）、`lib/main.dart`、MD3 卡片仪表盘主题与四 Tab 壳、`android/` 宿主（AGP 8.7.3 / Kotlin 2.0.21 / Gradle wrapper 8.10.2 / compileSdk 35 / minSdk 29，权限与旧 Manifest 一致）。
- [x] M0 基础端口：`lib/core/storage/key_value_store.dart`（`KeyValueStore` + `InMemoryKeyValueStore`）、`lib/core/clock.dart`、`lib/core/diagnostics/log_sink.dart`，配套单测。
- [x] 只读旧代码采集器 `tool/legacy_harness/`（Kotlin/JVM + Gson）：Gradle 构建时把选定的旧源文件复制到 `build/legacy-src` 编译（不改 `legacy/`），仅用最小 `android.content.SharedPreferences/Context` 假实现支撑 `Prefs.kt`。支持 `--cases` 批量执行与 `--verify` 校验夹具。
- [x] 黄金夹具 `test/fixtures/aap/aap_core.json`：M1–M3 语料 **749 条**（边界 + 固定种子随机），由真实 legacy Kotlin 执行生成；本地 `--verify` 结果：`verified 749 case(s), 0 mismatch(es)`。
- [x] 确定性语料生成脚本 `tool/corpus/gen_aap_fixtures.py`（可重现生成上述夹具）。
- [x] 差分运行器 `tool/diff_runner.dart` + 适配器注册表 `tool/diff/adapters.dart`（当前无模块适配器，749 条显示为 pending；M1 起逐个接入）+ 自测 `test/tool/diff_runner_test.dart`。
- [x] GitHub Actions `.github/workflows/ci.yml`：`flutter`（analyze / test / debug APK / format）、`legacy-harness`（重新编译旧代码并逐条校验夹具）、`diff`（夹具 schema 校验 + 适配器回放）。

## 验证状态（如实记录）

- **已在本地实际运行**：
  - `git` 基线提交与 legacy 文件哈希校验；
  - `tool/legacy_harness` 编译（JDK 22 + Gradle 8.9，需 `-Dhttp.nonProxyHosts="*" -Dhttps.nonProxyHosts="*"` 绕过用户目录里失效的 127.0.0.1:12000 代理）；
  - `gen_aap_fixtures.py` 生成 749 条夹具，`--verify` 0 mismatch。
- **尚未实际运行（缺少 Flutter/Dart SDK；按 Q3 由 CI 执行）**：
  - `flutter pub get` / `flutter analyze` / `flutter test` / `flutter build apk --debug`；
  - `dart run tool/diff_runner.dart --check-fixtures` 与回放（待首次推送触发 CI 验证）；
  - `dart format` 检查（首次 CI 若报格式差异，按输出运行 `dart format lib test tool` 即可）。

## 模块迁移记录

### M1 `aap/proto` — ProtoReader

- 状态：**已实现并提交；CI 尚未实际运行**（本机无 Flutter/Dart，按 Q3 由 GitHub Actions 验证）。
- 实现：
  - `lib/core/aap/proto_reader.dart`：sealed `ProtoValue`（`ProtoVarint`/`ProtoFixed32`/`ProtoFixed64`/`ProtoBytes`）、`ProtoField`、`ProtoReader`。
  - 对应契约 `MIGRATION.md` §5.1：畸形/截断输入返回已解析部分；varint 最多 10 字节、第 10 字节只保留 bit0 到 bit63、带延续位时消耗后失败；field number 经 `>>> 3` 后按 Int32 截断、`<= 0` 停止；fixed32/fixed64 小端且有符号；bytes 长度须在 `[0, Int32.MAX]` 且不越界，切片为 `Uint8List`。
- 差分接入：`tool/diff/proto_adapter.dart` 注册 `proto.readAll`；`tool/diff/registry.dart` 拆分出注册表类型；`tool/diff/adapters.dart` 汇总注册。
- 测试：
  - `test/core/aap/proto_reader_test.dart`：手写边界单测（varint 边界/负值/10 字节/固定宽度/bytes/畸形截断/pos 与 end）。
  - `test/core/aap/proto_golden_test.dart`：回放夹具中全部 199 条 `proto.readAll` 黄金用例。
- 本地已做校验：用 Python 镜像逐条运行 199 条 `proto.readAll` 黄金用例 → 0 差异；仅验证算法逻辑，**不等同于 Dart 编译/analyze/test 通过**。dart format 也未在本地执行。
- 已知待 CI 确认：`flutter analyze` 零告警、`flutter test`、`diff_runner` 回放（199 executed / 550 pending）与格式检查。

### M2 `aap/head_codec` — HeadCodec

- 状态：**已实现并在本地纯 Dart 验证通过**（Dart 3.7.2 analyze/test/diff；CI 待网页补传后复验）。
- 实现：`lib/core/aap/head_codec.dart`：`HeadSample`、`FieldMap`（宽松 Int32 解析/encode）、`HeadCodec`（`loadMap/saveMap/numbers/decode/decodeWithMap/describe/calibrate`）。
- 差分接入：`tool/diff/aap_json.dart`（共享 JSON 转换、IEEE-754 bits、prefs→store）、`tool/diff/head_codec_adapter.dart` 注册 7 个 `head.*` 命令；`tool/diff/proto_adapter.dart` 改用共享 helpers。
- 本地验证结果：`dart analyze --fatal-infos --fatal-warnings` 无问题；30 个纯 Dart 测试全过；`diff summary: executed=275 passed=275 failed=0 pending=474 (adapters: 8)`（含 76 条 `head.*` + 199 条 `proto.*`）。
- 关键契约点：Fixed32 仅在有限且 `<1e5f`（Float32 比较）时按 float，否则按有符号 Int32 位值转 Double；`100000.0f` 走整数位值 1203982336；`q` 用 `(clamped*1000 + 0.5).floor()`；JSON 输入 fixed32 数字超出 Int32 时按 Gson 语义窄化为 Int32。
- 新增本地工具：`tool/local_pure_check.py`（无 Flutter SDK 时复制纯 Dart 代码到 scratch 包，替换 `flutter_test`→`test` 后跑 analyze/test/diff）。

### M3 `aap/protocol` — Aap / AapCtl / Transport

- 状态：**已实现并在本地纯 Dart 验证通过**（Dart 3.7.2 analyze/test/diff；CI 待补传后复验）。
- 实现：`lib/core/aap/aap_protocol.dart`（761 行）：`NoiseMode/Part/Charge/Ear/Transport/Battery/Meta`、密封 `AapEvent`（12 种事件）、`Aap`（常量帧/指令构造/`hex/unhex/parseHeadFields`/`parse/parseAll`，经 `HeadCodec` 读取持久化映射）、`AapCtl`。
- 差分接入：`tool/diff/aap_adapter.dart` 注册 7 个 `aap.*` 命令；`tool/diff/adapters.dart` 汇总。
- 测试：`test/core/aap/aap_protocol_test.dart`（聚焦边界单测）、`test/core/aap/aap_golden_test.dart`（回放全部 474 条 `aap.*`）。
- 本地验证结果：`dart analyze --fatal-infos --fatal-warnings` 无问题；63 个纯 Dart 测试全过；`diff summary: executed=749 passed=749 failed=0 pending=0 (adapters: 15)`（M1+M2+M3 共 749 条全过，strict 模式通过）。
- 契约说明：`unhex` 按 Int32 范围校验后取低 8 位；`parseMeta` 用 `utf8.decode(allowMalformed: true)` 对齐 Java 替换字符；Dart 枚举用小写命名（adapter 映射回旧 JSON 大写名）；`AapCtl.pkt` 接受 `List<int>`。

### M4–M7 — Gestures / Effects / BLE / MediaStore（核心 + 黄金差分）

- 状态：**已实现并通过真实 legacy 黄金差分**（本地 Dart 3.7.2 strict diff）。
- 采集器扩展：`tool/legacy_harness` 新增编译真实 `PodsStore.kt/Gestures.kt/Effects.kt/BleBattery.kt/MediaStore.kt` + JVM Android stubs（FakeAudio/FakeBLE/Compose Color 等），新增命令 `gestures.scenario`、`effects.scenario`、`ble.scenario`、`media.eval`、`media.scenario`；新增 `tool/corpus/gen_core_fixtures.py`（固定种子、可复现）。
- 黄金夹具：`test/fixtures/gestures/gestures.json`(63)、`effects/effects.json`(87)、`ble/ble.json`(65)、`media/media.json`(61)，合计 276 条；5 份夹具共 1025 条全部 `--verify` 0 mismatch。
- Dart 适配器：`tool/diff/{gestures,effects,ble,media}_adapter.dart` 注册 5 个命令（累计 20 个适配命令）；`lib/core/audio/effects.dart`、`lib/core/media/now_playing.dart`、`lib/core/ble/ble_battery.dart`、`lib/core/gestures/gestures.dart` 与夹具完全一致。
- 本地验证：`dart analyze --fatal-infos --fatal-warnings` 无问题；82 个纯 Dart 测试全过；`diff summary: executed=1025 passed=1025 failed=0 pending=0 (adapters: 20)`（strict 模式）。
- 发现并处理的 Kotlin/Dart 差异：Kotlin `toIntOrNull` 不接受前导空白而 Dart `int.tryParse` 接受 → 新增 `JavaFormat.parseIntOrNull`；legacy `Effects` 用 Java `HashMap` 存 chains（小 session id 按升序迭代）→ `_applyAll` 按键升序迭代；BLE 需按请求厂商 ID 匹配 `0x004C`；NowPlaying 输出 speed 用 Float32 最短十进制回读。

### M8 `store/pods_state` — PodsUi / PodsStore / PodsController

- 状态：**已实现并通过本地单测**（`lib/core/store/pods_state.dart`、`test/core/store/pods_state_test.dart`）。
- 实现：不可变 `PodsUi`（全部字段/copyWith/哨兵清空）、可监听 `PodsStore`（7 项设置全量落盘、默认值、本地时区日志 `[HH:mm:ss]`、保留 300 条）、`AapLinkPort` 与 `PodsController`（指令构造/日志/乐观状态/clamp 差异/cycleNoise/headTracking 语义均与 legacy 一致）。
- 本地验证：纳入 82 个纯 Dart 测试全过；`dart analyze` 零问题。
- 平台存储适配器：`lib/core/storage/platform_key_value_store.dart`（启动加载 + 写穿）与 `lib/platform/platform_service.dart` 端口定义已就位。

### M9 `service/pods_engine` — PodsService 行为引擎

- 状态：**已实现并通过本地纯 Dart 验证**（`lib/core/service/pods_engine.dart`、`test/core/service/pods_engine_test.dart` 51 个测试）。
- 实现：`PodsLinkPort`（继承 `AapLinkPort`）、`PodsPlatformPorts`（蓝牙/音频/通话/通知/BLE/Effects/Shizuku 端口）、`NotificationAction/NotificationContent`、`PodsServiceEngine`（`onCreate/connect/disconnect/handleMode/enterStandby/stopStandby/onLinkClosed/onAclConnected/onAclDisconnected/handle/onCtl/onEar/onConversation/onHead/onCallStateChanged/buildNotification/onShizukuAlive/onShizukuDead/onDestroy` 等）。
- 行为覆盖：连接重试与状态文案、断开/待命/ACL、事件处理、自动暂停/恢复、对话压低音量（含 `cur=0→1`）、Ctl 写回、头部 60ms 节流与手势/来电联动、通知文案（保留 BLE 不随左右交换的 legacy 行为）、Shizuku 掉线降级日志等。
- 本地验证：`dart analyze` 零问题；纯 Dart 测试 137 个全过；`diff summary: executed=1025 passed=1025 failed=0 pending=0`。

### M10–M12 新 UI（Material 3 卡片式仪表盘）

- 状态：**已完成并通过本地 Flutter 3.29.3 analyze / test**。
- 主题：`lib/ui/theme/app_theme.dart` 改为 `ColorScheme.fromSeed`（默认 seed `0xFF2B6EA6`，随封面主色动态更新，650ms 过渡），浅/深色，22dp 卡片圆角，轻量 tonal surface，无阴影。
- 组件与页面：`lib/ui/widgets/*`（SectionCard/LabeledSlider/AppSlider/ToggleRow/ModeChip/InfoBanner/BatteryBar/MetricTile/ArtworkBox/ProgressRing/NowPlayingEntryCard）；`lib/ui/screens/{control,effects,head,diagnostics}_tab.dart` 与 `now_playing_screen.dart`；`lib/ui/shell/dashboard_shell.dart`（4 Tab、权限卡、错误横幅、NowPlaying 全屏替换、PopScope 返回）。
- 功能覆盖：legacy 全部控制/音效/头部/诊断/正在播放功能与文案、公式（`JavaFormat`）、BLE 离线卡、配对设备、7 项自动化开关、Xiaomi/HyperOS 3/4 引导与设置入口、Shizuku 卡、日志复制/探测、通知监听入口。
- 接口与接线：`lib/ui/app_view_model.dart` 抽象 `AppViewModel`；`lib/app/pods_app_view_model.dart` 具体实现（约 1100 行）把纯 Dart 核心、`PodsServiceEngine`、`PlatformService`（`MethodChannel`/`EventChannel`）与 UI 打通；`lib/platform/{platform_service,android_platform_service}.dart`；`lib/app/platform_effects_backend.dart`；`lib/main.dart` 与 `lib/app/podsbridge_app.dart` 接入主题 seed 动画。
- 测试：`test/app_smoke_test.dart` 重写 + `test/ui/*`（8 个测试文件，使用 `FakeAppViewModel`，统一在 800×600 检查 overflow）。

### M13 Android 原生平台通道 + HyperOS 3/4 适配

- 状态：**已完成代码实现与静态检查；Kotlin/Android 尚未在本机编译**（无 Android SDK/kotlinc，需 CI `flutter build apk --debug` 复核）。
- 原生：`android/app/src/main/kotlin/app/podsbridge/**` 共 22 个 Kotlin 文件（约 3060 行）：
  - 平台入口：`platform/PodsBridgeHost.kt`（48 个 Method）、`PlatformEvents.kt`（17 种事件 + 256 容量队列）、`Prefs.kt`（沿用 `podsbridge` 偏好文件）、`HyperOsCompat.kt`。
  - 链路/Shizuku：`aap/AapLink.kt`（4 策略/8s watchdog/握手/2200ms verify）、`aap/SelfCheck.kt`、`shizuku/ShizukuBridge.kt`、`shizuku/PrivilegedBluetooth.kt`（L2CAP 能力缓存键 `shizuku_l2cap`）。
  - 系统能力：`audio/EffectsController.kt`、`audio/RingerController.kt`、`ble/BleController.kt`、`media/MediaListenerService.kt`（通知监听 + 320px 降采样 + androidx Palette 主色）、`platform/AudioController.kt`（媒体键/音量/通话/Telephony）。
  - 宿主：`service/PodsNativeService.kt`（前台服务/待命/通知动作）、`NcTileService.kt`、`BootReceiver.kt`、`platform/PodsNotificationManager.kt`；Manifest 注册组件与权限、新增依赖 palette-ktx/hiddenapibypass/shizuku。
- HyperOS 3/4 适配：HyperOS/MIUI 版本检测（`ro.mi.os.version.*`/`ro.miui.ui.version.name` + HiddenApiBypass）、自启动多候选 Intent + 回退应用详情、忽略电池优化弹窗与设置页、Shizuku doze/appops 加固（`shizukuHardening`，Dart 在待命开启且 Shizuku 已授权时自动调用并记日志）、Android 12+/14+/15+/16 前台服务异常全捕获、API 29/30 旧蓝牙权限兼容、API<33 通知权限映射；`android/PLATFORM_CHANNEL.md` 记录完整协议、HyperOS 引导清单与 15 项已知限制/待真机验证项。
- 集成注意：事件按顺序串行处理（`_eventQueue`）；EarDet/CaLevel 处理前刷新音乐活跃/音量缓存以匹配同步端口；原生重试日志已过滤避免与引擎日志重复；`spatializerInfo` 暂无原生查询接口，UI 显示说明文案（待后续补原生方法）；自动连接/开机待命：原生仅转发 ACL 事件，由 Dart 决策连接（离线引擎时事件队列上限 256，进程死亡丢失）。

### 真机修复：Android 17（API 37）L2CAP 建链

- 现象：Xiaomi 2605EPN8EC（HyperOS 4 / Android 17，API 37）上旧 6/8 参 `BluetoothSocket` 构造器全部 `NoSuchMethodException`；API 37 构造器签名首位多出 `BluetoothAdapter`。
- 修复 `android/.../aap/AapLink.kt`：
  - 隐藏构造器优先匹配 `(BluetoothAdapter, BluetoothDevice, type, auth, encrypt, psm, ParcelUuid[, mitm, min16DigitPin])`，旧签名回退；
  - 安全通道（`auth=true, encrypt=true`）传入 Apple AAP 服务 UUID `74ec2172-0bad-4d01-8f77-997b2be0722a`（API 37 上传 `null` 会连上后立即 EOF/read -1）；
  - 用 `HiddenApiBypass.newInstance` 绕过非 SDK 接口拦截，并把隐藏 API 豁免收窄为 `Landroid/bluetooth/BluetoothSocket;` 与 `Landroid/bluetooth/BluetoothDevice;`；
  - 设备方法兜底仅保留经典 L2CAP 的 `createL2capSocket` / `createInsecureL2capSocket`（`createL2capChannel` 属 LE CoC，不用于 AirPods AAP）。
- 验证：本地无 Android SDK，Kotlin 尚未编译；待 CI 构建 APK 后真机验证（新日志应出现 `尝试: Android 17 隐藏构造器加密（adapter+UUID）`）。

## UI 优化（参考 FlClash 设计语言，应用已安装 Flutter UI/UX skills）

- 参考：GitHub `chen08209/FlClash` 的 `.agents/surfaces.md`、`.agents/skills/ui-work`、`lib/views/dashboard/style.dart` 与预览图（Material You seeded accent + Apple 式交互：近中性 tone 层级表面、无结构边框、大圆角卡片、柔和阴影、浮动胶囊 dock、宽屏侧边 rail、hero 状态卡）。
- 主题（`lib/ui/theme/app_theme.dart`）：`AppColors` ThemeExtension 提供 FlClash 风格 page/card/block/inset 表面 token 与固定 success/warning/error 色板（不随 seed 漂移）；`DynamicSchemeVariant.content` + seed 主色明度夹紧（light 34–55% / dark 52–72%）与 onPrimary 自动切换；浅/深色近中性表面（不再被封面染色）；统一圆角 token（card 26 / hero 30 / block 20 / control 16 / sheet 28 / pill）；浅深色卡片与浮层阴影；Material 3 文本层级 + tabular figures；pill 按钮/输入框/浮层 SnackBar/底部 Sheet 组件主题；Switch 状态色。
- 壳层（`dashboard_shell.dart`）：透明 AppBar + 语义状态 pill（成功绿/警告橙/中性灰）+ 主题种子指示；手机浮动胶囊 dock（仍为 `NavigationBar`，浅色 card / 深色 block 填充、中性指示器、选中 primary）；宽度 >=900 自动切换圆角侧边 `NavigationRail`；内容最大宽度约束与 220ms 渐变+微位移切页；`PodsBridgeApp` 仅在 seed 变化时重建 MaterialApp（420ms easeOutCubic）。
- 首页（`control_tab.dart`）：FlClash 风格设备 Hero 卡（状态胶囊、大号设备名、主色圆形连接/断开按钮、径向主色光晕、块级电量条、元信息/佩戴、pill 操作按钮）；配对设备行卡片化；宽度 >=800 自动双列布局（左：播放入口/设备/配网/噪声，右：耳机调节/触控/听力保护/自动化/重命名）。
- 组件与页面：`SectionCard`/`ModeChip`（选中实心 primary、未选 block、无边框 pill）/`InfoBanner`（固定状态 wash）/`BatteryBar`（block tile + tabular）/`MetricTile`/`NowPlayingEntryCard`（柔和阴影 + 胶囊打开按钮）/`AppSlider`/`ArtworkBox` 统一；NowPlaying 背景径向主色 wash、封面软阴影、居中最大宽度 440、控制区 360；Effects/Head/Diagnostics 自动继承新表面/卡片/主题。
- 验证：`flutter analyze` 无问题；`flutter test` **177 个测试全部通过**（含新增 `test/ui/responsive_layout_test.dart`：390x844 浮动 dock、1200x800 侧边 rail、深色主色对比度）；`dart format` 0 changed；通过本地 widget 截图（390x844 浅/深色、四页、NowPlaying、1200x800 宽屏）人工核对视觉效果。

## 最终本地验证（2026-12-19，便携 Flutter 3.29.3 + Dart 3.7.2）

- `flutter analyze`：**No issues found!**
- `flutter test`：**174 个测试全部通过**（纯 Dart 137 + Widget/UI 测试）。
- `dart run tool/diff_runner.dart --fixtures test/fixtures`（严格模式）：`executed=1025 passed=1025 failed=0 pending=0 (adapters: 20)`。
- `dart format --language-version=3.6 --output=none --set-exit-if-changed lib test tool/...`：0 changed。
- `tool/legacy_harness --verify`：5 份夹具 1025 条全部 0 mismatch。
- **未在本机验证**：Android Kotlin 编译与 APK 构建（无 Android SDK/NDK；需推送后由 GitHub Actions 的 `flutter build apk --debug` 复核）；HyperOS 真机行为（自启动页、前台服务限制、LSPosed/Shizuku 反射、L2CAP 隐藏构造器）需真机验收。

## 下一步

1. 将本地最新改动同步到 GitHub（网页补丁目录 `D:\Games\deepseek\PodsBridge_web_upload`，同步脚本更新于提交后）。
2. 触发 CI：处理 `flutter build apk --debug` 可能暴露的 Android Kotlin/Kotlin DSL 编译问题；之后继续修复至三 job 全绿并导出 APK artifact。
3. 真机验证清单：权限授予、L2CAP 连接（Shizuku/反射回退）、噪音/自适应/耳机 EQ、媒体卡片与封面取色、BLE 兜底、待命/开机、通知与磁贴、HyperOS 自启动/省电白名单、手势与来电接听。

## UI 液态玻璃复刻（参考 bilalgursen/liquid-glass，2026-12-19）

- 参考：GitHub `bilalgursen/liquid-glass`（MIT）的 `controls/glass/runtime.ts`（FRAGMENT 着色器）、`controls/glass/physics.ts`（弹簧/`pressedLens`/光学参数）、`RangeSlider.tsx`、`Switch.tsx`、`engine.ts`（SPRINGS/GLOW/LIGHT）与 `glass-tabs.tsx`（travel 透镜）。调研参考 clone 在仓库外 `D:\Games\deepseek\liquid-glass-ref`。
- 新增 `shaders/liquid_glass.frag`（Flutter runtime shader，`pubspec.yaml` 注册到 `flutter.shaders`）：
  - 真实 backdrop 折射：圆角矩形/胶囊 SDF + bevel 高度场（`sqrt(1-(1-t^0.7142857)^2)`）+ 有限差分法线；向内的 `refr = -sdfDir * refract * pow(edge,1.6)`；R/G/B 色散偏移（`±0.35*disp`）；顶部反射、frosted 混合、内阴影、rim/fresnel、caustic、LIGHT 指针白光、GLOW 亮度闪、tint 与 press 形变缩放（`uShapeScale`）。
  - Impeller 语义适配：`ImageFilter.shader` 下 `uSize`/`FlutterFragCoord()` 为整个父 pass 物理像素空间，改由 `RenderLiquidGlassFilter` 在 `paint()` 通过 `getTransformTo(null) * dpr` 计算控件 rect 写入 `uRect`；每次 uniform/rect 变化创建新 `FragmentShader` + `ImageFilter`（native filter 快照 uniform 且按 shader 身份判等），旧 shader 在帧后 `dispose`；`ClipRect` 限定 `BackdropFilterLayer` 覆盖范围；backdrop 采样为最近邻，shader 内手写 4-tap 双线性；输出预乘 alpha，形状外保留原始 backdrop。
  - 全部 uniform 为标量/vec2/vec4 且无未使用项（SkSL/Vulkan 布局安全），索引集中在 `GlassUniformIndex`。
- 新增 `lib/ui/glass/`：
  - `glass_physics.dart`：`GlassSpring` 闭式阻尼弹簧、`GlassSprings`、`GlassOptics`、`pressedLens`（与参考 physics.ts 公式/默认值逐项一致）。
  - `glass_shader.dart`：`GlassShaders` 加载/能力探测、`GlassUniformIndex`、`GlassUniforms.apply`。
  - `render_liquid_glass.dart`：`RenderLiquidGlassFilter`（推送 `BackdropFilterLayer`）与 `LiquidGlassFilter`。
  - `liquid_glass.dart`：`LiquidGlassStyle`（clear/frosted/tinted、阴影、圆角）、`LiquidGlass`、`LiquidGlassBackdrop`（Impeller shader / 非 Impeller 与测试走手绘玻璃回退；`Scrollable` 监听滚动重绘；`LiquidGlassScope` 页面切换期间禁用折射）、`GlassPressRegion`（press/glow 双弹簧 + reduced-motion 瞬切）、`LiquidGlassButton`。
  - `glass_switch.dart`：`GlassSwitch`（移植 Switch.tsx：137×60 轨道、81×51 knob、travel 47、lensScale 1.55、refraction 26；knob 穿越时膨胀为 clear 玻璃透镜，静止为 frosted pill）。
- 应用集成：
  - 底部 dock（`dashboard_shell.dart`）：`Scaffold.extendBody` + 透明背景 + `_AmbientBackdrop`（seed 环境柔光供玻璃折射）；浮动胶囊为 live 玻璃面板 + 弹簧滑动/行进膨胀（+10% 宽 / +14% 高）的玻璃透镜，保留 `NavigationBar` 类型与透明 indicator；侧边 `NavigationRail` 外包玻璃面板；页面切换改为纯 Slide 并套 `LiquidGlassScope(enabled: !_switching)`，避免 opacity/transform 层破坏 backdrop pass；滚动底部预留 112dp 避开 dock。
  - `ModeChip`：ChoiceChip 保持类型/语义/禁用契约，外包玻璃胶囊（局部 `Theme(canvasColor: transparent)` 去掉 RawChip 默认不透明 Material，`NoSplash`）；选中态 primary 玻璃渐变 + 240ms 过渡；噪声控制卡加 seed 渐变底板，仅噪声选中 chip 使用 live backdrop 折射（`liveBackdrop: true`），其余 chips 为 painted 玻璃。
  - `AppSlider`：保留 Material `Slider` 交互/类型；自绘玻璃轨道 + 参考 RangeSlider 的 frosted pill thumb / 按压展开 clear 透镜（`pressedLens` 245×120 ↔ 132×68 设计单位，按压弹簧）；仅按下/拖动期间创建 backdrop 折射，静止走回退绘制；`LabeledSlider` 与所有现有滑块自动获得新外观。
  - `ToggleRow`：改为整行 `InkWell` + `GlassSwitch`（保留整行可点/禁用/语义），knob 穿越时 live 折射，静止 painted。
  - 按钮：Hero 圆形连接按钮（tinted primary 玻璃 + GLOW/形变）、Hero「断开/响铃定位」pill 按钮（painted 玻璃）、NowPlaying 圆形按钮（保留 `IconButton` 类型；播放键 live 折射，其余 painted）、顶部 AirPods 徽标玻璃。
  - `main.dart` 启动时 `await GlassShaders.ensureLoaded()`（不支持时快速 no-op/回退）。
- 校验/测试：
  - 新增 `test/ui/glass_physics_test.dart`（9）、`glass_shader_math_test.dart`（4，Skia 下用 `Paint.shader` + `runAsync` 逐像素验证 pass-space rect 裁剪/背景保持、tint、shapeScale、色散开关、折射与 LIGHT 提亮）、`glass_shader_asset_test.dart`（2）、`liquid_glass_widgets_test.dart`（10：按压弹簧收敛/reduced-motion/Scope/AppSlider 契约/ToggleRow/ModeChip/dock 切换）。
  - 本地验证：`flutter analyze` 无问题；`flutter test` **202 个测试全部通过**；strict diff 1025/1025；`dart format` 0 changed；`impellerc` Android 目标（gles/gles3/vulkan + sksl）编译 `shaders/liquid_glass.frag` 通过；用临时 golden 截图核对了 390×844 浅/深色、1200×800 宽屏、NowPlaying 与按压滑块的 painted 回退外观（临时测试已删除）。
- 未验证/已知限制（如实记录）：
  - Android 真机 Impeller 下 `BackdropFilter + ImageFilter.shader` 的运行时组合、pass-space `uRect`/DPR/滚动对齐、首帧与拖动性能尚未真机/CI APK 验证（本机无 Android SDK）；flutter test 的 Skia 软件渲染永远走 painted 回退，shader 数学仅通过 Skia `Paint.shader` 像素测试与 impellerc 编译验证。
  - live backdrop 数量控制：手机控制页同时为 dock 面板 + dock 透镜 + Hero 按钮 + 选中噪声 chip（4 个），宽屏为 rail + Hero + 选中噪声 chip（3 个）；如真机出现掉帧，可将 dock 面板/Hero 改为 `useBackdrop: false` 或启用回退。
  - 未移植参考库的 DOM 快照镜像/邻接玻璃反射、融合/水滴 budding/cohesion、mipmap 模糊（改为无模糊/双线性采样）、普通菜单/对话框/日期滚轮等其余组件；本次覆盖所需控件（dock tabs、chips、slider、switch、按钮）的核心折射与物理。

## 液态玻璃可拖动滑块 + 个性化 + 播放页重构 + 固定签名（2026-12-19，版本 2.4.0+5）

### 1. 可拖动/滑动液态玻璃分段滑块（底部 dock 与降噪模式）

- 开源调研（2026-12-19，详见最终答复）：`liquid_glass_simple` 0.2.1（MIT，`flutter >=3.29.0`，唯一精确兼容的完整实现但 0 star/极新）、`liquid_tab_bar` 2.0.0（MIT，兼容但仅 tab bar）、`liquid_glass_easy` 5.2.0 / `liquid_glass_widgets` 1.31.0 / `liquidum` / `liquid_glass_renderer` 1.0 等成熟包均依赖 Flutter 3.41+ 的 `FragmentShader.setImageSampler(..., filterQuality:)` 或 Flutter GPU/3.47，当前 3.29.3 不可直接集成；`native_liquid_glass` 仅 iOS。结论：不引入整包，扩展现有 `lib/ui/glass` 引擎并参考其拖拽/吸附算法。
- 新增 `lib/ui/glass/glass_segmented.dart`（`GlassSegmentedControl`）：参考 `bilalgursen/liquid-glass` 的 `GlassLens` 拖拽模型及 `liquid_glass_simple`/`liquid_glass_easy` 的交互规则：
  - 按住/拖动时玻璃透镜跟随手指（`SPRINGS.drag`: ω40 / ζ0.999），速度驱动挤压拉伸（`stretchX/Y`、`shiftX`），穿越分段中心时 `HapticFeedback.selectionClick()` 触觉反馈；
  - 松手吸附最近分段（`SPRINGS.slide`: ω14 / ζ0.75），短距离快速轻扫按速度方向前进一格；两端越界有橡胶带阻尼（最大约 0.42 格，松手回弹）；选择在松手时提交（一次命令/一次切页）；
  - 透镜随按住/行进膨胀（默认 +12% 宽 / +35% 高，可按容器高度调整）；面板使用 painted 玻璃（`panelUseBackdrop: false`），只让移动中的透镜做 live 折射以减少全屏 backdrop 拷贝；`LiquidGlassScope`/`LiquidGlassConfig`/reduced-motion 生效。
- 底部 dock（`dashboard_shell.dart`）：改为 `GlassSegmentedControl` + `NavigationBar` overlay（保留 `NavigationBar` 类型/无障碍/点击契约），支持横向拖动、轻扫切页，保留面板/透镜 live 折射与行进膨胀（dock 内 +12% 宽 / +25% 高，限制最大宽度 110）。
- 降噪模式（`control_tab.dart`）：改为 4 等分 `GlassSegmentedControl`，内部仍为 `ModeChip`（新增 `bare` 透明玻璃模式，保留 `ChoiceChip` 类型/选中/禁用/点击契约），选中文字用 primary；单个行进玻璃透镜（live 折射）替代原先每 chip 独立玻璃；卡片渐变底板保留，最大透镜宽度 110。
- 新增 `test/ui/glass_segmented_test.dart`（5）：拖动跟手+松手提交、轻扫前进一格、禁用忽略拖动、噪声芯片拖动、底部 dock 滑动切页。
- 其余 `ModeChip`（预设、长按动作、听力保护、耳机 EQ 等）仍使用 painted 玻璃胶囊，避免大量 backdrop pass。

### 2. 个性化与外观界面

- 新增 `lib/ui/screens/personalization_screen.dart`，入口为 Dashboard AppBar 的「个性化与外观」按钮（原主题色点改为可点击，不新增第 5 个 Tab）：
  - 强调色：默认跟随专辑封面；8 个预设色块（海蓝/靛紫/玫红/暖橙/松绿/青碧/琥珀/石墨）+ 自定义 `#RRGGBB` 输入，显示当前 effective 色；强调色以 `accent_hex` 字符串持久化（避免 unsigned ARGB 经原生 Int 窄化）。
  - 应用图标：4 套内置自适应图标（经典 `default` / 液态玻璃 `glass` / 降噪波形 `wave` / 充电盒 `pods`），Android 通过 `activity-alias` 切换（新增 `AppIconController.kt`、`res/drawable/ic_launcher_{glass,wave,pods}_fg.xml`、`res/mipmap-anydpi-v26/ic_launcher_{glass,wave,pods}.xml`、`colors.xml` 背景色）；`MainActivity` 保留为 target，4 个 alias `.LauncherDefault/LauncherGlass/LauncherWave/LauncherPods`，默认 alias 启用、其余禁用；切换失败/返回结果通过 SnackBar 提示。
  - 外观与动效：主题模式（跟随系统/浅色/深色）、减少动画（通过 `MaterialApp.builder` 合并 `MediaQuery.disableAnimations`，不覆盖系统无障碍，主题/切页/ModeChip/弹簧组件同步降级）。
  - 液态玻璃：开关「实时背景折射」与「折射强度 0–150%」（`LiquidGlassConfig`：`LiquidGlass`、AppSlider/GlassSwitch 直接 uniforms 均乘 refractionScale；liveBackdrop=false 时强制 painted 回退），并显示当前 shader 能力状态。
  - 「恢复默认个性化」按钮。
- 状态与持久化（`AppViewModel` / `PodsAppViewModel` / `FakeAppViewModel`）：新增 `accentArgb`/`effectiveSeedArgb`/`themeMode`/`reduceMotion`/`glassRefractionPercent`/`liveGlassBackdrop`/`appIconVariant` 与 setter；`main()` 在 `runApp` 前 `await viewModel.preloadPersonalization()` 避免首屏主题闪烁；`PodsBridgeApp` 只在 effective seed / themeMode / reduceMotion / glass 配置变化时重建 `MaterialApp`，并套 `LiquidGlassConfig`。平台新增 `setAppIcon(variant)` Method（`PodsBridgeHost`）→ `AndroidPlatformService`。
- 新增 `test/ui/personalization_test.dart`（4）：页面交互（强调色预设/跟随/hex 合法与非法、图标切换成功/失败、主题模式/减少动画/live backdrop/折射强度）、`PodsBridgeApp` 全链路（跟随封面 vs 手动强调色、深色模式、减少动画、LiquidGlassConfig）。

### 3. Now Playing 页：封面液态玻璃模糊背景 + 音量调节

- `now_playing_screen.dart` 重构：
  - 背景不再使用纯色：`_NowPlayingBackdrop` 使用当前媒体 `artBytes`（`Image.memory`，320px 降采样 PNG）经 `ImageFiltered(ImageFilter.blur(38, clamp))` + 1.22 倍放大 + 颜色遮罩与左上玻璃高光；无封面时使用 seed 渐变回退（不再模糊）；背景 widget 按 art 引用与 seed 缓存、`IgnorePointer`，静态 `ui.ImageFilter` 复用。
  - 前景改为沉浸式深色媒体 token（`AppColors` 新增 `mediaBackdrop/mediaGlass/mediaOn`），`AnnotatedRegion<SystemUiOverlayStyle>(light)` 修正状态栏图标；保留唯一 `ArtworkBox`、`ProgressRing`、既有 `IconButton` 图标/tooltip/文案/时钟/点击封面跳转通知设置等测试契约。
  - 新增玻璃音量条：`LiquidGlass(useBackdrop: false)` + `AppSlider`（实时拖动）+ 音量图标；使用 `musicVolumeMin..musicVolumeMax`，固定音量或 `max<=min` 时禁用；`_CircleIconButton` 接线 `useBackdrop: liveBackdrop`（仅播放键 live，其余 painted），避免同页嵌套/多余 backdrop filter。
- 音量平台接口：新增 `AudioController.getMusicVolumeInfo()` / `audioGetMusicVolumeInfo`（`{ok, volume, min, max, fixed}`，含 `getStreamMinVolume` 与 `isVolumeFixed`）；`AppViewModel` 新增 `musicVolumeMin`/`musicVolumeFixed`；`PodsAppViewModel.refreshMusicVolume/setMusicVolume` 读取/回读平台真实值（固定音量/被拒时以回读为准），`_VmPlatformPorts` 统一走 `setMusicVolume` 使对话压低/恢复也通知 UI；`FakeAppViewModel` 新增对应字段与记录。`android/PLATFORM_CHANNEL.md` 增补方法行。
- 新增 `test/ui/now_playing_redesign_test.dart`（2）：有封面模糊层 + 无封面渐变回退、音量条拖动调用 `setMusicVolume` 与初始刷新。

### 4. 版本号递增与固定发布签名（2.4.0+5）

- `pubspec.yaml` 版本 `2.3.0+4` → **`2.4.0+5`**。
- 新增 `tool/check_version_bump.py`：CI 在 push/PR 时对比 base 提交，强制 versionName 与 versionCode 均严格递增；`workflow_dispatch`、初始/新分支 push、tag、分支删除跳过；本地 `--base HEAD~1` 可测。
- 固定 release 签名：
  - 仓库外生成本机 keystore：`D:\Games\deepseek\PodsBridge_signing\podsbridge-release.p12`（PKCS12、RSA 4096、别名 `podsbridge`、有效期 10000 天），配套 `podsbridge-release.b64` 与 `signing-info.txt`（口令/证书 SHA-256）。**未提交进仓库**，`.gitignore` 增加 `*.p12`、`*.pfx`、`android/keystore/`。
  - `android/app/build.gradle.kts`：新增 release signingConfig，读取 `android/key.properties` 或环境变量 `ANDROID_KEYSTORE_PATH`/`ANDROID_KEYSTORE_PASSWORD`/`ANDROID_KEY_ALIAS`/`ANDROID_KEY_PASSWORD`；任一缺失时任何 release task 明确抛 `GradleException`，不回退 debug key。
  - `.github/workflows/ci.yml`：`flutter` job 改为 `checkout fetch-depth: 0` → 版本检查 → analyze/test →（非 PR）校验 secrets → 解码临时 keystore 到 `$RUNNER_TEMP` → `keytool` 校验别名/口令 → `flutter build apk --release --no-pub` → `apksigner verify --print-certs` 并比对 `vars.ANDROID_CERT_SHA256` → 上传 artifact `PodsBridge-release-apk`（内含 `PodsBridge-2.4.0+5.apk`）→ 清理临时 keystore；PR 不接触密钥/不产出 APK。
  - 新增 `SIGNING.md`：GitHub Secrets/Variable 配置步骤（`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_CERT_SHA256`）、密钥备份/丢失后果、本地 release 构建方式、版本规则。`README.md`、`tool/README.md`、`CLAUDE.md` 同步更新。
- 注意：旧 debug 签名安装包与新固定 release 签名不同，首次需卸载旧版后安装新的 `PodsBridge-release-apk`。

### 5. 本次本地验证（如实记录）

- `flutter analyze`：**No issues found!**
- `flutter test`：**214 个测试全部通过**（上一轮 202 + 新增 `glass_segmented_test` 5、`personalization_test` 4、`now_playing_redesign_test` 3）。
- strict 差分：`executed=1025 passed=1025 failed=0 pending=0`（核心协议未改）。
- `dart format --language-version=3.6 --output=none --set-exit-if-changed lib test tool`：0 changed。
- `impellerc` Android 目标编译 `shaders/liquid_glass.frag` 通过。
- `python tool/check_version_bump.py --base HEAD`：`version bump OK: 2.3.0+4 -> 2.4.0+5`。
- 本地临时 golden 截图核对了 390×844 的降噪分段滑块、底部 dock 透镜、个性化页、NowPlaying 模糊封面背景与音量条（临时测试已删除）。
- **未验证（需 CI/真机）**：
  - Android Kotlin 编译（新增 `AppIconController`、`AudioController.getMusicVolumeInfo`、`PodsBridgeHost.setAppIcon/audioGetMusicVolumeInfo`、Manifest alias/resources、Gradle signingConfig）与 `flutter build apk --release`、`apksigner` 指纹校验；
  - GitHub Secrets/Variable 尚未由用户配置（配置前非 PR CI 会按设计失败并列出缺失项）；
  - 真机 Impeller 下可拖动 dock/噪声分段的折射效果、个性化桌面图标 alias 切换（HyperOS launcher 刷新/是否杀进程）、NowPlaying 全屏模糊性能、音量条与系统音量键/固定音量/DND 行为、深色状态栏图标。

### 6. 版本门禁修正（2.4.1+6）

- 首次上传后手动编辑 `.github/workflows/ci.yml` 触发的 push 被版本检查拦截（`versionCode 5 -> 5 / versionName 2.4.0 -> 2.4.0`）：上一提交已包含 `2.4.0+5`，而纯 CI/文档改动不应强制再次升版本。
- `tool/check_version_bump.py` 增加规则：若相对 base 的改动仅位于 `.github/`、`.claude/`、`tool/`、Markdown 文档或 `skills-lock.json`，跳过版本递增检查；应用文件（`lib/`、`android/`、`test/`、`pubspec.yaml` 等）改动仍强制 `X.Y.Z` 与 `+N` 严格递增。
- 本次修复同时将版本递增到 **`2.4.1+6`**（满足每次应用更新改版本号的规则）。CI 签名配置若缺少 GitHub Secrets 会在后续步骤给出明确缺失项。

### 7. CLAUDE.md 调整为优化/维护导向

- 将协作指南的主要目标从「迁移 legacy」改写为「在已迁移的 Flutter 工程上持续优化、修复与迭代」：新增「当前目标：优化与修改已迁移项目」章节，明确增量优化原则、既有契约保护与有意改变行为时先确认的流程。
- 保留 `legacy/` 只读参考、黄金夹具 strict 回归、`lib/core/**` 纯 Dart、版本递增与固定签名、液态玻璃/Android 宿主等硬性规则；将差分章节改为回归保护定位，`--allow-pending` 标记为已废弃。
- 本次仅文档变更，未运行 Flutter 测试（Dart/Android 代码未改动）；`check_version_bump.py` 对非应用文件改动跳过版本递增。

### 8. Gradle Kotlin DSL 修复（2.4.2+7）

- CI 在 `android/app/build.gradle.kts:81` 脚本编译失败：`gradle.taskGraph.whenReady { graph -> ... }` 被 Kotlin DSL 解析到 `Closure` 重载，lambda 参数无法推断类型（`Closure<(raw) Any!>`）。
- 改为显式 `gradle.taskGraph.whenReady(object : Action<TaskExecutionGraph> { ... })`，并预先捕获 `val appProject = project`；保留原有行为——请求任意 release 任务且缺少签名配置时抛出 `GradleException`。
- 版本递增到 **`2.4.2+7`**。本地用 Gradle 8.9 最小脚本验证该 `whenReady` 片段可编译并通过 `help`；本机无 Android SDK，未运行完整 `assembleRelease`，Kotlin 源码编译与签名仍待 CI 验证。
- 本次仅改 Android Gradle 脚本、版本与文档，Dart 代码未改，未重跑 Flutter 测试。

### 9. 播放器改版、音频音质、噪声统一滑块、玻璃滑动修复与个性化入口（2.5.0+8）

- **Now Playing 改版**（`lib/ui/screens/now_playing_screen.dart`）：改为“封面舞台 + 玻璃控制甲板”布局（宽度 ≥760 双列、手机单列）；保留模糊封面 + seed 渐变液态玻璃背景（有封面恰好一个 `ImageFiltered`）；新增只读 `CustomPaint` 波形进度轨与已播放/总时长（不新增 `Slider`）；玻璃传输甲板保留 `IconButton` / 单个 `ProgressRing` / `AppSlider` 契约；新增封面音质徽章与“音频音质”卡片（编码、采样率/位深/声道、输出路由、来源、刷新按钮；无数据时显示“音质未检测”+ 原因，不伪造码率）。
- **音频音质数据链**：新增 `lib/core/media/audio_quality.dart`（`AudioQualityInfo` / tier / 格式化）；`PlatformService.audioGetAudioQuality()` + `AndroidPlatformService` 解析；`AppViewModel.audioQuality` / `refreshAudioQuality()`；`PodsAppViewModel` 在初始化、媒体元数据/状态/清除、权限结果、`audioQuality` 事件及播放器打开时刷新。原生新增 `android/.../platform/AudioQualityController.kt`：动态注册 A2DP `CODEC_CONFIG_CHANGED` 广播（API 33+ `RECEIVER_EXPORTED`）、`AudioDeviceCallback`、API 33+ `getAudioDevicesForAttributes` 路由识别、冷启动限频 `BluetoothA2dp.getCodecStatus` 反射查询；只填系统实际上报的 codec/采样率/位深/声道与输出路由，码率与 LE Audio 详情留空并给出 `reason`。`PodsBridgeHost` 新增 `audioGetAudioQuality` 并在 `attach` 初始化；`PLATFORM_CHANNEL.md` 已同步 Method、`audioQuality` 事件与限制。调研确认 `MediaMetadata` 不提供 MIME/码率/采样率字段，因此未从媒体元数据推断音质。
- **噪声控制统一滑块**：新增 `GlassNoiseControl`（`lib/ui/glass/glass_noise_control.dart`），四站从左到右 `通透` → `自适应·低`（level 0）→ `自适应·高`（level 100）→ `降噪`；中间两站之间连续映射 `adaptiveLevel` 0..100（与旧“自适应强度”滑块合并）。自适应模式下长按或向下拉动进入微调（上下移动调整强度，松开提交一次，带步进触感与微调提示）；`关闭` 改为噪声卡片标题栏独立 `ModeChip`。水平拖动/轻扫/橡皮筋/选中提交语义沿用；`ModeChip` 增加 `compact` 供窄屏四站标签使用；处理了乐观模式在 `setAdaptiveLevel` 立即回写时被旧 `noise` 属性拉回的问题。
- **液态玻璃滑动被遮挡修复**：根因是 `GlassSegmentedControl` 等把启用的 live lens 包在 `Opacity` 中——`RenderOpacity` 即使 opacity=1 也是 repaint boundary，`Positioned` 平移只更新层 offset 而不重跑 `paint()`，`RenderLiquidGlassFilter` 的 pass-space `uRect` 冻结在旧位置，滑出旧 rect 后形状被“遮挡”；“减少动画”下更明显。修复：`GlassSegmentedControl` / `GlassSwitch` / `AppSlider` 仅对禁用（走 painted fallback）态使用 `Opacity`；`LiquidGlass` → `LiquidGlassBackdrop` → `LiquidGlassFilter` → `RenderLiquidGlassFilter` 新增 `geometryKey`，几何变化时显式 `markNeedsPaint()` 刷新 `uRect`；`GlassSegmentedControl` / `GlassNoiseControl` 同时把透镜宽高与 left 夹紧在控件/列范围内，避免橡皮筋越界滑出屏幕；底部 dock 的 `NavigationBar` 设 `overlayColor` 透明。新增结构/越界测试。
- **个性化入口可发现性**：AppBar 原“主题色点”改为明确的调色板 `IconButton`（保留 tooltip `个性化与外观`），控制页顶部新增“个性化与外观”卡片入口（保留不新增第 5 个 Tab 的约定）；修复“恢复默认个性化”漏掉玻璃折射强度/实时背景开关的问题，并处理应用图标切换失败提示。
- **测试与门禁**：新增/更新 `test/core/media/audio_quality_test.dart`、`test/ui/now_playing_quality_test.dart`、`test/ui/noise_control_test.dart`，并更新 `control_tab_test.dart`、`glass_segmented_test.dart`、`personalization_test.dart`、`responsive_layout_test.dart`、`fake_app_view_model.dart`。本地验证：`flutter analyze` 0 issues；`flutter test` **228 个全部通过**；strict diff **1025/1025**；`dart format --language-version=3.6` 0 changed；shader 未改动。
- **未验证（需 CI/真机）**：新增/修改的 Kotlin（`AudioQualityController.kt`、`PodsBridgeHost.kt`）编译与 `flutter build apk --release`；Android 真机 Impeller 下移动透镜 `geometryKey` 修复效果、噪声滑块长按/下拉微调手感、播放器宽/窄屏实际观感；A2DP `CODEC_CONFIG_CHANGED` 广播与 `getCodecStatus` 反射在 Android 15/16/17 与 HyperOS 3/4 上是否可取得编码信息（失败时应显示输出路由 + 音质未检测 + 原因）；`audioQuality` 事件到达与刷新时机。
