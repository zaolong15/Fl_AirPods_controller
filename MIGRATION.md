# PodsBridge：Kotlin → Flutter + Dart 迁移总览

> 阶段：**阶段 1（只读摸底）已完成；阶段 2 进行中**。本文件写于阶段 1，行号引用对应当时的 `app/src/main/java/app/podsbridge/**`；阶段 2 已按 Q2 决策把整个旧工程原样移动到 `legacy/`，下文旧路径前均省略 `legacy/` 前缀（`legacy/app/src/main/java/app/podsbridge/**`）。
> 旧行为基准：`legacy/`（代码优先于 README）。阶段 2 决策与进度见 `PROGRESS.md`。

## 1. 项目概况

| 项 | 值 |
|---|---|
| 应用 | PodsBridge v2（Android 专用工具，控制 AirPods） |
| applicationId / namespace | `app.podsbridge` |
| versionCode / versionName | 4 / `2.3.0` |
| minSdk / targetSdk / compileSdk | 29 / 35 / 35 |
| 语言与构建 | Kotlin 2.0.21，AGP 8.7.3，Gradle 8.10.2（CI），JDK 17，Compose BOM 2024.10.01 |
| 三方依赖 | coroutines-android 1.8.1、hiddenapibypass 4.3、palette-ktx 1.0.0、shizuku api/provider 13.1.5、material3、activity-compose |
| 代码规模 | 26 个 .kt 文件，3584 行 Kotlin（含资源/配置共 3955 行） |
| 测试 | 仓库内**没有任何测试** |
| 版本控制 | 当前目录**不是 git 仓库**（无 `.git`） |
| `legacy/` 目录 | **不存在**（CLAUDE.md 称 `legacy/` 为行为基准，与现状不符，见 Q2） |

功能面：AAP（L2CAP PSM 0x1001）协议连接与解析、降噪/自适应/对话感知/重命名、电量与佩戴检测、BLE 电量兜底、佩戴自动暂停、对话自动压低音量、点头/摇头手势与来电接管、系统级音效（Android AudioEffect）、耳机端三段 EQ、听力保护/耳机调节/心率开关、响铃定位、Shizuku 特权通道、媒体会话读取与「正在播放」全屏页、玻璃风格 Compose UI、主题随封面主色变化、常驻通知、QS 磁贴、开机自启待命模式。

## 2. 现状摸底关键发现

1. **平台依赖极重**：L2CAP/隐藏 API 反射/Shizuku binder/AudioEffect/NotificationListener/MediaSession/BLE 扫描/Telecom/Telephony/TileService/前台服务/BootReceiver/SharedPreferences/Palette 均为 Android 专有，纯 Dart 无法直接实现。Flutter 只能承担状态、协议、算法与 UI，Android 平台能力必须经由原生通道（见 Q1）。
2. **现有工程不是 Flutter 布局**：根目录已有 Gradle 工程与 `app/` 模块，直接在其上生成 Flutter 工程会发生目录/构建冲突（见 Q2）。
3. **无任何可执行的旧测试**，且本机工具链不完整（见下），「旧行为」目前只能从源码推导；真正的差分需要先确定运行环境（见 Q3）。
4. **README 与代码有出入**（以代码为准）：
   - `ShizukuBridge.hardenStandby` 从未被调用（README 声称的 doze 白名单能力实际未接入）；
   - `AapCtl.STEM_CONFIG`(0x39) 有常量但 `parseControl` 不识别，也未列入 `KNOWN_OPS`；
   - `Ringer.ringing` 只写不读，UI 用自己的局部 `ringing` 状态，12 秒自动停止不会更新按钮文案；
   - 旧代码只有「删降噪通知按钮 3 个（ANC/通透/自适应）」而没有 OFF 按钮，但磁贴循环包含 OFF。
5. **旧行为中的疑似缺陷/不一致**（未改，全部列入待确认）：见 §7。
6. **本机环境探测结果**（只读检查）：

| 工具 | 状态 |
|---|---|
| git | 可用（2.55.0） |
| Python / Node | 可用（3.13.12 / v24.21.0） |
| Flutter / Dart | **未安装**（PATH 与常见目录均无） |
| Java | PATH 上的 `java` 段错误退出 139；可用 JDK 22 位于 `D:/Program Files/Java/jdk-22` |
| Gradle | 无 `gradle` 命令；`~/.gradle/wrapper/dists` 有 8.9 / 9.3.1 / 9.8.2，无 CI 指定的 8.10.2 |
| Android SDK | **未找到**（无 `ANDROID_HOME`、无 `local.properties`） |

## 3. 源码清单与可移植性

| 文件（相对 `app/src/main/java/app/podsbridge/`） | 行数 | 职责 | 平台依赖 | 迁移形态 |
|---|---:|---|---|---|
| `aap/Proto.kt` | 83 | protobuf wire-format 极简读取器 | 无 | 纯 Dart |
| `aap/HeadCodec.kt` | 88 | 0x0017 字段映射/HeadSample 解码/校准持久化 | Prefs | 纯 Dart（存储抽象） |
| `aap/Aap.kt` | 228 | AAP 常量、指令构造、解析、切包、unhex/hex | Prefs（经 HeadCodec） | 纯 Dart |
| `aap/AapCtl.kt` | 48 | 0x0009 控制 id 与打包器 | 无 | 纯 Dart |
| `aap/Transport.kt` | 15 | 传输通道枚举（标签） | 无 | 纯 Dart |
| `gestures/Gestures.kt` | 118 | 点头/摇头录入与识别 | Prefs、日志 | 纯 Dart（存储/日志抽象） |
| `audio/Effects.kt` | 211 | 系统级 EQ/低音/环绕状态、预设插值、AudioEffect 挂载 | AudioEffect、BroadcastReceiver、StateFlow、Prefs、日志 | 核心算法纯 Dart + 原生效果器端口 |
| `audio/Ringer.kt` | 42 | 响铃定位（ToneGenerator 定时） | AudioManager/ToneGenerator/调度线程 | 原生端口 + 状态 |
| `ble/BleBattery.kt` | 70 | BLE 广播电量解析与扫描 | BLE Scanner、Prefs/日志 | 纯解码函数 + 原生扫描端口 |
| `media/MediaStore.kt` | 47 | NowPlaying 状态与位置插值 | Compose Color/ImageBitmap、StateFlow | 纯 Dart（图片/颜色模型） |
| `media/MediaListener.kt` | 166 | 通知监听→活动媒体会话→元数据/封面/主色 | NotificationListenerService、MediaSessionManager、Bitmap、androidx Palette | 协议/状态纯 Dart + 原生媒体会话与取色端口 |
| `shizuku/ShizukuBridge.kt` | 106 | Shizuku 状态、权限、shell 执行、binder 监听 | Shizuku SDK | 原生端口 |
| `shizuku/PrivilegedBluetooth.kt` | 124 | 经 Shizuku 以 shell 建 L2CAP、能力缓存 | 反射、Binder、Prefs | 原生端口 |
| `aap/AapLink.kt` | 215 | 多策略建链、握手、读线程、诊断 | BluetoothSocket 反射、隐藏 API、线程 | 原生端口 |
| `aap/SelfCheck.kt` | 41 | 启动自检反射构造器/l2cap 方法 | 反射、隐藏 API | 原生端口 |
| `PodsStore.kt` | 184 | PodsUi 状态、PodsStore、PodsController | StateFlow、Prefs、AapLink | 纯 Dart 状态层（链路/存储端口） |
| `PodsService.kt` | 398 | 前台服务：连接编排、事件处理、通知、待命、自动暂停/压低/手势来电 | 大量 Android API | 行为引擎纯 Dart + 平台端口；服务宿主原生 |
| `PodsApp.kt` | 39 | 启动初始化、Shizuku 监听、自检 | Application、线程 | 启动编排 |
| `BootReceiver.kt` | 21 | 开机拉起待命服务 | BroadcastReceiver | 原生宿主 |
| `NcTileService.kt` | 24 | 快速设置磁贴 | TileService | 原生宿主 |
| `Prefs.kt` | 20 | SharedPreferences 封装（文件 `podsbridge`） | SharedPreferences | 存储端口 |
| `MainActivity.kt` | 591 | 权限/主题壳 + 4 个 Tab + 正在播放入口/全屏页 | Compose、Android 系统服务 | Flutter UI + 平台端口 |
| `ui/Palette.kt` | 118 | 封面主色→整套 HSL 配色、650ms 过渡 | Compose Color/lerp | 纯 Dart 颜色算法（需确认浮点/色彩空间） |
| `ui/PodsTheme.kt` | 48 | Material3 深色方案 + LocalPalette | Compose | Flutter Theme |
| `ui/Glass.kt` | 341 | 玻璃容器/按钮/选项片/底栏/Canvas 图标/进度环 | Compose Canvas | Flutter 组件 + CustomPainter |
| `ui/NowPlayingScreen.kt` | 198 | 正在播放全屏页 | Compose、Settings Intent | Flutter UI |
| `AndroidManifest.xml` + `res/*` | — | 权限、组件注册、图标、主题、字符串 | Android | 原生清单/资源（图标可转 Flutter 资源） |
| `.github/workflows/build.yml` | 108 | CI：JDK17 + Gradle 8.10.2 构建 debug APK、打 tag 发 Release | — | 需决定是否替换为 Flutter 构建（Q2） |

## 4. 建议的迁移架构与顺序

> 前置：Q1/Q2/Q3 的答复决定目录与原生边界。以下为推荐方案（Dart 承载全部可测逻辑，Android 侧只保留无法绕开的薄平台通道）。

```
<flutter_root>/
  lib/
    core/                      # 纯 Dart，可在 dart test 中直接跑
      aap/proto_reader.dart            # M1
      aap/head_codec.dart              # M2
      aap/aap_protocol.dart            # M3（模型、事件、常量、构造、parse/parseAll/unhex/hex）
      aap/aap_ctl.dart                 # M3
      gestures/gestures.dart           # M4
      audio/effects_core.dart          # M5（预设/插值/状态机，效果器经端口）
      ble/ble_battery_decoder.dart     # M6
      media/now_playing.dart           # M7
      store/pods_state.dart            # M8（PodsUi/PodsStore/PodsController）
      service/pods_engine.dart         # M9（连接编排/事件处理/通知文案/自动暂停/压低/手势来电/待命）
      ui/palette.dart                  # M10
  lib/platform/                # 端口接口（纯 Dart 定义）
  lib/ui/                      # M11 Glass 组件/图标；M12 各页面
  lib/main.dart
  android/                     # Flutter Android 宿主 + 平台通道实现（M13，具体语言/形态待 Q1）
  test/                        # 每模块单测 + 黄金用例回放
  test/fixtures/               # 黄金输入/输出（JSON，由旧代码执行生成）
  tool/legacy_harness/         # 只读引用 ../legacy 的 Kotlin/JVM(Robolectric) 采集工具（不修改 legacy）
  tool/diff_runner.dart        # 差分运行器：同一语料跑旧实现与 Dart 实现并比对
  PROGRESS.md                  # 每模块完成记录（CLAUDE.md 要求）
  MIGRATION.md / OPEN_QUESTIONS.md
```

模块顺序（一次只迁一个模块、一模块一提交；每个模块的完成门槛：契约测试全过 + `flutter analyze`/类型检查零告警 + 黄金/差分通过 + 更新 `PROGRESS.md`）：

| 阶段 | 模块 | 依赖 | 说明 / 差分方式 |
|---|---|---|---|
| M0 | 基础：存储端口、日志/时钟/格式化工具、测试夹具格式、legacy harness 可运行 | — | 先打通「旧代码产黄金 → Dart 回放」链路 |
| M1 | `aap/proto` | — | 纯逻辑；随机/边界字节差分（精确） |
| M2 | `aap/head_codec` | M1, 存储 | 字段表/描述/校准/舍入差分（精确 + 已保存映射场景） |
| M3 | `aap/protocol`（含 AapCtl、Transport、事件模型） | M1, M2 | 构造字节逐字节一致；parse/parseAll 对语料精确一致 |
| M4 | `gestures` | 存储/日志 | 时间序列录入手势/识别/冷却/边界差分（精确） |
| M5 | `audio/effects_core` | 存储/日志 | 预设/插值/状态机差分（浮点按位或极小容差，待 Q4） |
| M6 | `ble/battery_decoder` | — | 27 字节厂商数据 + rssi 语料差分（精确） |
| M7 | `media/now_playing` | — | 位置插值含超大时长、暂停/倍速/时长为 0 等精确差分（注意 Float32） |
| M8 | `store/pods_state` | M2–M7 | 指令构造、日志/偏好键、cycleNoise、状态更新差异（精确字符串） |
| M9 | `service/pods_engine` | M3–M8 | 事件输入→状态变更/日志/发往链路的字节/通知文案/待命信号的**归一化轨迹**差分（需假端口，见 Q3/Q4） |
| M10 | `ui/palette` | — | HSL/配色/插值；浮点/色彩空间确认后做容差或逐位比对 |
| M11 | `ui/glass` | Flutter | 组件与自绘图标/进度环；widget 测试 + 截图/结构断言 |
| M12 | `ui/screens` | M4–M11, 平台端口 | 4 个 Tab + 正在播放页 + 权限壳；widget 测试/交互契约 |
| M13 | `platform/android` | 全部 | 逐项拆分提交（存储、日志时间、L2CAP/自检、Shizuku、通知/前台服务/待命、音频效果/响铃、媒体监听/取色、BLE 扫描、来电/音量、磁贴/开机、权限）；真机/模拟器验收依赖环境 |

## 5. 行为契约（按模块）

> 以下只记录旧代码**实际行为**，不评价对错。带「?」的条目需要你在 `OPEN_QUESTIONS.md` 确认，未确认前不实现。

### 5.1 ProtoReader（`aap/Proto.kt`）
- 输入 `ByteArray b`，可指定 `pos`（默认 0）与 `end`（默认 `b.size`）。
- `readAll()` 顺序解析并返回 `Field(number, Value)` 列表；出现以下任一情况**立即停止并返回已解析的部分**：varint 读到末尾（`pos >= end`）、10 字节仍无结束位、`number <= 0`、wire type 不在 {0,1,2,5}、fixed32/64 越界、bytes 长度越界/为负。
- key = varint；`number = (key >>> 3).toInt()`（Long 截断到 Int32，可能变负→停止）；`wire = key & 0x7`。
- varint：每字节低 7 位，小端移位，最多 10 字节（shift = 0,7,…,63）；shift=63 时多余高位直接丢弃（不校验第 10 字节必须 ≤1）；若第 10 字节仍有 0x80 位，则已消耗 10 字节后返回 null。
- fixed32：小端 4 字节，结果按**有符号 Int32**保存；fixed64：小端 8 字节有符号 Int64。
- bytes：先读 varint 长度，`len < 0 || len > Int.MAX_VALUE || pos + len > end` 失败；否则拷贝切片（可为 0 长度）。

### 5.2 HeadCodec（`aap/HeadCodec.kt`）
- `FieldMap(o1,o2,o3,ax,ay)`：`encode()` = `"$o1,$o2,$o3,$ax,$ay"`；`parse(s)` = 按 `,` 分段、`trim()`、`toIntOrNull()` 并**丢弃非法段**，结果恰好 5 个才有效（因此 `"1,,2,3,4,5"` 会通过；负数/前导 `+` 接受；Int 溢出段被丢弃）。
- 存储：`Prefs.str("head_map","")`；每次 `decode()` 默认实参都会重新 `loadMap()`；`calibrate()` 有写侧效果。
- `numbers(fields)`：按字段首次出现顺序返回 `LinkedHashMap<Int,Double>`（重复字段号：值取最后一次，位置保留首次）。
  - Varint → `Long.toDouble()`（有符号 64 位）；
  - Fixed32 → `Float.fromBits(v)`：若 `isFinite && abs(f) < 1e5f` 取该 Float 转 Double，否则取**有符号 Int** 转 Double（`abs == 1e5` 走整数分支）；
  - Fixed64 → `Long.toDouble()`；Bytes 忽略。
- `decode(fields, map=loadMap())`：`numbers` 少于 3 个键返回 null。
  - `o1/o2/o3`：若 map 非空且该字段号存在则用映射值，**缺失时回退到按顺序的第 0/1/2 个键**；
  - `ax/ay`：映射存在则用映射值，缺失时回退到顺序第 3/4 个键，再缺失为 `0.0`；
  - `q(v) = (v.coerceIn(-1e5, 1e5) * 1000.0).roundToInt()`；Kotlin `roundToInt` 为四舍五入且 **.5 向 +∞**（`-0.5→0`，与 Dart `round()` 不同）。
- `describe(fields)`：空格连接 `"<number>=<value>"`；Varint/Fixed32/Fixed64 用有符号十进制；Bytes 用 `"[<字节数>B]"`。
- `calibrate(fields)`：`numbers` 键不足 3 返回 null；否则 `FieldMap(k0,k1,k2, k3?:k0, k4?:k1)`，写入存储并返回。

### 5.3 AAP 协议与解析（`aap/Aap.kt`）
**模型**：`NoiseMode(code,label)`：OFF(1,"关闭")、ANC(2,"降噪")、TRANSPARENCY(3,"通透")、ADAPTIVE(4,"自适应")，`from(code)` 找不到为 null。`Part{LEFT,RIGHT,CASE}`、`Charge{UNKNOWN,CHARGING,DISCHARGING,DISCONNECTED}`、`Ear{IN_EAR,OUT,IN_CASE,UNKNOWN}`、`Battery(level,charge)`、`Meta(name?,model?,manufacturer?,serial?,firmware?)`、`HeadSample(o1,o2,o3,ax,ay)`。事件：`Batt(parts)`、`Noise(mode?,raw)`、`EarDet(primary,secondary)`、`CaLevel(level)`、`CaEnabled(on)`、`AdaptiveLvl(level)`、`Metadata(meta)`、`Head(sample,raw)`、`HeadRaw(hex)`、`Ctl(id,values)`、`CustomEq(on,low,mid,high)`、`Other(opcode,hex)`。

**常量帧（逐字节，见 `Aap.kt:44-48`）**：
- `HANDSHAKE`(16)：`00 00 04 00 01 00 02 00 00 00 00 00 00 00 00 00`
- `ENABLE_FEATURES`(14)：`04 00 04 00 4D 00 FF 00 00 00 00 00 00 00`
- `REQUEST_NOTIFICATIONS`(10)：`04 00 04 00 0F 00 FF FF FF FF`
- `START_HEAD_TRACKING`(28)：`04 00 04 00 17 00 00 00 10 00 10 00 08 A1 02 42 0B 08 0E 10 02 1A 05 01 40 9C 00 00`
- `STOP_HEAD_TRACKING`(29)：`04 00 04 00 17 00 00 00 10 00 11 00 08 7E 10 02 42 0B 08 4E 10 02 1A 05 01 00 00 00 00`

**指令构造**：
- `control(id,v)` = `04 00 04 00 09 00 <id> <v> 00 00 00`（11 字节）。
- `setNoiseMode(m)` → `control(0x0D, m.code)`；`setConversationAwareness(on)` → `control(0x28, on?1:2)`；`setAdaptiveLevel(level)` → `control(0x2E, level.coerceIn(0,100))`。
- `rename(name)`：`utf8 = name` 的 UTF-8 字节；`n = 前 min(len,200)` 字节（**可能截断多字节字符**）；帧 = `04 00 04 00 1A 00 01 <n.size 低8位> 00` + `n`（长度 200 编码为 0xC8；无终止符）。见 Q18。
- `AapCtl.pkt(id, vararg v)`：11 字节 `04 00 04 00 09 00 <id> <v0..v3>`，最多 4 个值，各自 `.toByte()`（低 8 位）。
- `AapCtl.onOff(id,on)` = `pkt(id, on?1:2)`。
- `AapCtl.customEq(on,low,mid,high)`：13 字节 `04 00 04 00 63 00 05 00 01 <on?2:1> <low> <mid> <high>`，三段各 `coerceIn(0,100)`。
- `AapCtl` 常量：`NOISE=0x0D, RENAME=0x1A, CONV_AWARE=0x28, ADAPTIVE=0x2E, CLICK_HOLD=0x16, STEM_CONFIG=0x39, HEARING_ASSIST=0x33, PPE_TOGGLE=0x37, PPE_CAP=0x38, HRM=0x30`；`CLICK_HOLD_LABELS=["噪声控制","Siri"]`。

**`hex(b)`**：每个字节按无符号两位大写十六进制，单个空格分隔（Java `%02X` 对 Byte 按 8 位无符号；不要先转 Int）。
**`unhex(s)`**：`trim()` 后按 `\s+` 切分，每段 `toIntOrNull(16)?.toByte()`，非法段丢弃；不做 0..255 范围校验（`"100"→0x00`，`"-1"→0xFF`，`"0x1A"` 丢弃）。见 Q13。

**`parse(b)`**：
- `size < 6` → null。
- 前 4 字节 != `04 00 04 00` → `Other(-1, hex(整帧))`。
- opcode = `u(b[4]) | (u(b[5]) << 8)`（小端）。
- 分派：
  - `0x0004` → battery；`0x0006` → `size>=8 ? EarDet(ear(b[6]), ear(b[7])) : null`（ear: 0→IN_EAR,1→OUT,2→IN_CASE,其它→UNKNOWN）；
  - `0x0009` → control；`0x004B` → `size>=10 ? CaLevel(u(b[9])) : null`（不 clamp）；
  - `0x001D` → meta；`0x0017` → head；`0x0063` → customEq；
  - 其它 op → `Other(op, hex(前 min(size,32) 字节))`。
- **battery**：`size<7 → null`；`count=u(b[6])`；`i=7`；循环 `count` 次，每次需 `i+4 < size` 否则停止；part 映射 `0x04 LEFT, 0x02 RIGHT, 0x08 CASE, 其它 null`；charge 取 `u(b[i+3])`：`1 CHARGING, 2 DISCHARGING, 4 DISCONNECTED, 其它 UNKNOWN`；part 非空时 `out[part]=Battery(u(b[i+2]).coerceIn(0,100), charge)`；`i+=5`。总是返回 `Batt(out)`（可为空 map；同 part 后值覆盖前值，顺序保留首次出现；未知 part 仍消耗 5 字节）。
- **control**：`size<8 → null`；`id=u(b[6])`；`at(k)= (7+k < size) ? u(b[7+k]) : 0`；`v=at(0)`。
  - `0x0D` → `Noise(NoiseMode.from(v), v)`（未知值 mode=null, raw=v）；
  - `0x28` → `CaEnabled(v == 1)`；
  - `0x2E` → `AdaptiveLvl(v.coerceIn(0,100))`；
  - `0x16, 0x30, 0x37, 0x38` → `Ctl(id, [v])`；
  - `0x33` → `Ctl(id, [at(0),at(1),at(2),at(3)])`；
  - 其它 → `Other(0x0009, hex(整帧))`（与未知 op 的 32 字节截断不同）。
- **customEq**：`size<13 → null`；`on = u(b[9])==2`；low/mid/high 取 `u(b[10..12]).coerceIn(0,100)`；忽略多余字节。
- **meta**：`i=6` 起扫描：`j` 跳过连续可打印 ASCII `0x20..0x7E`；若 `j-i >= 4 && j < size && b[j]==0`，从此处开始循环读取最多 5 个 NUL 结尾段：`e` 找下一个 0（或到 size），把 `[k,e)` 字节按 UTF-8（Java 语义，非法序列以 U+FFFD 替换）转为字符串加入（空段得到 `""`；到 size 无终止符的尾段也收录），`k=e+1`；返回 `Metadata(Meta(strs[0..4] 或 null))`。否则 `i = j>i ? j : i+1` 继续；找不到返回 null。
- **head**：依次以 `start ∈ [6,8,10,12]`（`start < size` 才试）构造 `ProtoReader(b, start).readAll()`；若 `fields.size < 3` 跳过；再 `HeadCodec.decode(fields)`，为 null 跳过；第一个成功者返回 `Head(sample, describe(fields))`；全部失败返回 `HeadRaw(hex(整帧))`。注意 `fields.size` 含 Bytes 字段，而 `decode` 只看数值字段。
- **parseHeadFields(hexStr)**：`unhex` 后同样试 `[6,8,10,12]`，返回**第一个 `fields.size >= 3`** 的字段表（不试 decode、不看 opcode/头），否则 null。
- **parseAll(b)**：
  - `size < 6` → 空列表；
  - `start=0`；当 `start+6 <= size`：从 `start+1` 起找第一个 `headerAt` 命中位置 `i`（条件 `i+5 < size` 且 `b[i..i+3]==04 00 04 00` 且 `u(b[i+4])|u(b[i+5])<<8 ∈ KNOWN_OPS`）；`next` 不存在则 `end=size`，否则 `end=next`；`parse(b[start..end))` 非 null 则加入结果；`next<0` 结束，否则 `start=next`。
  - `KNOWN_OPS = {0x0001,0x0004,0x0006,0x0009,0x000D,0x000F,0x0017,0x001A,0x001D,0x0028,0x002E,0x004B,0x0063}`。
  - 推论：payload 内出现合法包头样式会被误切；开头非法段（≥6B）解析为 `Other(-1,...)`；末尾不足 6B 会并入上一包；仅尾部/首部短包时可能返回空。

### 5.4 Transport（`aap/Transport.kt`）
`NONE("未连接")、SHIZUKU("Shizuku")、REFLECTION("反射")、BLE("BLE")`。

### 5.5 Gestures（`gestures/Gestures.kt`）
- `Profile(axis,thr)`；状态 `nod`、`shake`、`learning`（private set）。
- `load()`：`nod=loadP("nod")`, `shake=loadP("shake")`；`loadP(k)`：`axis=Prefs.int("g_${k}_axis",-1)`，`<0` 为 null，否则 `Profile(axis, Prefs.int("g_${k}_thr",1))`（缺 thr 默认 1，不校验 axis 范围）。
- `startLearn(kind, now)`：`recStart=now`；三轴 min=Int.MAX/MAX=Int.MIN；`learning=kind`（不限制 kind 取值）。
- `clear()`：`nod=null; shake=null`；仅写 `g_nod_axis=-1, g_shake_axis=-1`；**不清 thr、不清 learning、不清窗口/冷却**。
- `feed(s, now)`：`v=[o1,o2,o3]`。
  - 若 `learning != null`：逐轴更新 min/max（**含本次样本**）；若 `now - recStart >= 3000` 调 `finishLearn(kind)`；返回 null（结束当次也返回 null）。
  - 否则：`win.addLast(S(now,v))`；从队首移除所有 `now - t > 1500` 的样本（等于 1500 保留）；若 `now < cooldownUntil` 返回 null（窗口仍已入队/裁剪）；按序检查 `nod` 再 `shake`：`matches(p, other)` 为真则 `cooldownUntil=now+2000`、清空窗口、返回 `"nod"`/`"shake"`；否则 null。
- `finishLearn(kind)`：`other = kind=="nod" ? shake : nod`；遍历轴 0..2，跳过 `other?.axis == i`，`p = recMax[i]-recMin[i]`，严格 `p > bestP` 取最大（平局取小轴）；`learning=null`；若 `best<0 || bestP<4`：日志 `"手势录入失败：没有检测到足够大的头部运动"`，不改已存 profile；否则 `Profile(best, max(2, bestP/2))`（整数除法，阈值≥2），按 `kind=="nod"` 写 nod，否则写 shake；存 `g_${kind}_axis`、`g_${kind}_thr`（key 用原始 kind 字符串）；日志 `"已录入${kind=="nod"?"点头":"摇头"}：轴 ${axis+1}，阈值 ${thr}（示范幅度 $bestP）"`。
- `p2p(axis)`：窗口空返回 0，否则 max-min。
- `reversals(axis, thr)`：空返回 0；`h=max(1, thr/2)`；`ext=首样本值`，`dir=0`，`count=0`；遍历样本 `x`（含首样本）按顺序匹配首个成立分支：
  1. `dir>=0 && x>ext` → `ext=x; dir=1`
  2. `dir>0 && ext-x>=h` → `dir=-1; ext=x; count++`
  3. `dir<=0 && x<ext` → `ext=x; dir=-1`
  4. `dir<0 && x-ext>=h` → `dir=1; ext=x; count++`
- `matches(p, other)`：`p2p(p.axis) >= p.thr` 且 `reversals(p.axis,p.thr) >= 2` 且非（`other!=null && other.axis!=p.axis && p2p(other.axis) >= other.thr*0.7`，Double 比较）。

### 5.6 Effects（`audio/Effects.kt`）
- `FxUi` 默认：`probed=false, enabled=false, freqsHz=[], minMb=-1500, maxMb=1500, bands=[], bass=0, virt=0, sessions=0, globalAttached=null, preset="平直"`。
- 预设（插入顺序即展示顺序；每项 5 个增益，单位 100 mB）：`平直[0,0,0,0,0]`、`低音增强[5,3,0,0,1]`、`低音人声[4,2,2,3,0]`、`人声清晰[-2,0,3,4,-1]`、`播客[-1,1,4,3,0]`、`明亮[-1,0,1,3,4]`、`舒缓[2,1,0,-1,-2]`、`流行[3,1,2,2,1]`、`摇滚[4,2,-1,2,4]`、`电子[4,2,1,2,4]`、`古典[2,1,0,1,3]`、`爵士[3,1,-1,2,3]`、`游戏[2,0,2,1,3]`、`夜间[-2,-1,2,1,-2]`。`REF=[60,230,910,3600,14000]`（Double）。
- `interp(f,g)`（Double）：`f<=REF[0]` → `g[0]`；`f>=REF[4]` → `g[4]`；否则找第一个 `i` 使 `f<=REF[i+1]`（i=0..3），`t=(ln(f)-ln(REF[i]))/(ln(REF[i+1])-ln(REF[i]))`，返回 `g[i]+(g[i+1]-g[i])*t`；否则 0.0。
- `load()`：仅读 `fx_on=false, fx_bass=0, fx_virt=0, fx_preset="平直"`；不读 `fx_bands`。
- `save()`：写 `fx_on, fx_bass, fx_virt, fx_preset, fx_bands`（`bands.joinToString(",")`）。
- `probe()`：`probed` 已真直接返回。成功路径：创建 `Equalizer(0,0)`，`n=numberOfBands`，`freqs=(0 until n).map{ getCenterFreq(i)/1000 }`（整数除法 mHz→Hz），`r=bandLevelRange`，release；`saved=Prefs.str("fx_bands","").split(",").mapNotNull{toIntOrNull()}`；更新 `probed=true, freqsHz, minMb=r[0], maxMb=r[1], bands= saved.size==n ? saved : n 个 0`。失败路径：日志 `"均衡器探测失败: ${t.message}"`；`probed=true, freqsHz=[60,230,910,3600,14000], bands=[0,0,0,0,0]`（minMb/maxMb 不变）。
- 会话链：`HashMap<Int, Chain(eq?,bass?,virt?)>`。
  - `attach(session)`：已存在直接返回；分别尝试创建三种效果器；三者全 null 时仅当 `session==0` 设 `globalAttached=false` 并返回；否则入表，`session==0` 设 `globalAttached=true`；随后 `applyTo(session)`；`sessions = chains.size`。
  - `release(session)`：移除并 release 各效果器（吞异常）；更新 `sessions`。
  - `applyTo(session)`：取 `s=ui.value` 与链，缺失返回。eq：`setEnabled(s.enabled)`，对 `i < min(设备段数, s.bands.size)` 写 `s.bands[i].coerceIn(s.minMb,s.maxMb).toShort()`；bass/virt：若支持强度则 `setStrength(s.bass/s.virt 直接 .toShort())`，`setEnabled(s.enabled && 对应值 > 0)`。各效果器异常吞掉。
  - `applyAll()`：快照所有 session 逐个 `applyTo`。
- `setEnabled(on)`：更新 `enabled=on`；若 `on` 且无 session 0 则 `attach(0)`；`applyAll(); save()`。
- `setBand(i, mb)`：若 `i` 在 `bands` 下标内替换，**否则不变但 preset 仍改为 `"自定义"`**；`applyAll(); save()`（不 clamp）。
- `setPreset(name)`：未知名直接返回（不改状态、不 save）；否则 `preset=name`，`bands = freqsHz.map { f -> (interp(f.toDouble(), g)*100).toInt().coerceIn(minMb,maxMb) }`（toInt 向 0 截断）；`applyAll(); save()`。
- `setBass(v)` / `setVirt(v)`：直接存原值（不 clamp）；`applyAll(); save()`。
- 注册：`register(ctx)` 注册音效会话开/关广播、`probe()`、若 `enabled` 则 `attach(0)`；广播中 `session < 0` 忽略，OPEN 动作 `attach(session)`，其余（含 CLOSE）`release(session)`；`unregister` 反注册并 release 全部 session。

### 5.7 BLE 电量（`ble/BleBattery.kt`）
- `BleReading(left?,right?,case?, chargeL,chargeR,chargeCase, rssi, seenAt)`。
- 扫描侧：已注册回调则忽略；`adapter?.bluetoothLeScanner ?: return`；过滤器厂商 ID `0x004C`、数据前缀 `[0x07,0x19]`、掩码 `[0xFF,0xFF]`；`SCAN_MODE_LOW_POWER`；失败日志 `"BLE 扫描无法启动: ${msg}"` 并重置；`onScanFailed` 日志 `"BLE 扫描失败: $errorCode"`。
- 纯解码（`handle`）：
  - 取厂商数据 `0x004C`；`size != 27 || d[0] != 0x07` 返回（注意**不校验 d[1]**）；`rssi < -75` 返回（-75 接受）；
  - 去重：`old != null && now - old.seenAt < 4000 && old.rssi > rssi` 时忽略（相等或更强会替换）；
  - `flip = (((u(d[5]) >> 4) & 0x02) == 0)`；`b6=u(d[6])`, `b7=u(d[7])`；`hi=b6>>4`, `lo=b6&0x0F`, `chg=b7>>4`；
  - `left=lv(flip?hi:lo)`, `right=lv(flip?lo:hi)`, `case=lv(b7&0x0F)`；`lv(n)= n in 0..10 ? n*10 : null`；
  - `chargeL = (chg & (flip?2:1)) != 0`；`chargeR = (chg & (flip?1:2)) != 0`；`chargeCase = (chg & 4) != 0`；
  - 写入 state.ble。

### 5.8 媒体（`media/MediaStore.kt`, `media/MediaListener.kt`）
- `NowPlaying` 默认全空/0/`speed=1f`。`hasMedia = title.isNotEmpty() || art != null`。
- `positionAt(now)`：播放中 `raw = positionMs + ((now-updatedAt).coerceAtLeast(0) * speed).toLong()`（Kotlin `Long * Float` 为 **Float32 乘法**再向 0 截断为 Long）；暂停 `raw = positionMs`；结果 `coerceIn(0L, durationMs > 0 ? durationMs : Long.MAX_VALUE)`。
- `MediaStore.clear()` 重置 `NowPlaying` 默认值；不动 `listenerConnected`。
- `MediaListener`：
  - `listenerConnected`：`onListenerConnected` 置 true，`onListenerDisconnected`/`onDestroy` 置 false。
  - `bind(list)`：选第一条 `playbackState.state == STATE_PLAYING`，否则第一条；无则 detach + clear；同一 `sessionToken` 仅 `pushState()`；否则 detach→设 controller→注册回调（异常吞）→`pushMeta()`→`pushState()`。
  - `pushState()`：无 playbackState 返回；`playing = state==STATE_PLAYING`，`positionMs = max(0, position)`，`updatedAt = now`，`speed = playbackSpeed > 0f ? playbackSpeed : 1f`。
  - `pushMeta()`：无 controller 或无 metadata 返回（**保留旧值**）；`title = TITLE ?: DISPLAY_TITLE ?: ""`；`artist = ARTIST ?: ALBUM_ARTIST ?: ""`；`durationMs = getLong(DURATION)`（缺省 0）；`art = ALBUM_ART ?: ART`；更新 title/artist/durationMs/source=packageName；`art==null` 时更新 `art=null, seed=null` 并返回；否则异步：`downscale(≤320, 保持比例, 取整、至少 1)` → `Palette.from(small).clearFilters().generate()` 取 `vibrantSwatch ?: dominantSwatch ?: mutedSwatch` 的 `rgb`（异常则 null）→ 若 `controller?.sessionToken != 发起时 token` 丢弃 → 更新 `art` 与 `seed=Color(rgb)`。
  - `toggle()`：`controller` 为空忽略；`playbackState?.state == STATE_PLAYING` 时 pause，否则 play；`next/prev` 跳过；异常吞掉。

### 5.9 Prefs / PodsStore / PodsController（`Prefs.kt`, `PodsStore.kt`）
- `Prefs`：SharedPreferences 文件名 `podsbridge`，`MODE_PRIVATE`；未初始化时读返回默认值、写无效果；键全部平铺。
- `PodsUi` 默认值：`connected=false, connecting=false, status="未连接", deviceName="", deviceAddress="", battery={}, ear=(UNKNOWN,UNKNOWN), noise=null, convAware=null, adaptiveLevel=50, eqOn=false, eqLow=50, eqMid=50, eqHigh=50, clickHold=0, hearingProtect=false, ppeCap=0, hrm=false, assistAmp=50, assistTone=50, assistBalance=50, meta=null, head=null, headUpdatedAtMs=null, headTracking=false, headRaw="", logs=[], ble=null, shizuku="未检测", transport=NONE, transportDegraded=false, autoPause=true, pauseOnAnyRemoval=false, caDuck=true, swapLeftRight=false, standby=false, bleFallback=true, gestureCalls=false`。
- `PodsStore.setting(f)`：更新状态后**总是把 7 个设置全部落盘**：`autoPause, pauseAny, caDuck, swapLR, standby, bleFallback, gestureCalls`。
- `load()`：读上述 7 个（默认 true/false/true/false/false/true/false）以及 `addr`、`name`（默认 `""`）。
- `rememberDevice(name,addr)`：写 `addr`、`name`。
- `log(msg)`：前缀 `[HH:mm:ss] `（24 小时制、设备本地时区、Locale.US），保留最后 300 条；列表追加生成新对象。
- `PodsController`：
  - `setNoise(m)`：link 为空或未连接 → 日志 `"未发送降噪指令：AAP 控制通道未连接"` 并返回；否则日志 `"请求切换降噪模式：${m.label}（等待 AirPods 确认）"`，发送 `Aap.setNoiseMode(m)`；**不**改 state.noise。
  - `cycleNoise()`：顺序 `[ANC, TRANSPARENCY, ADAPTIVE, OFF]`，`next = order[(indexOf(cur)+1).mod(4)]`（cur 为 null/未知时 index=-1→ANC；OFF→ANC）；调 `setNoise(next)`。
  - `setAdaptiveLevel(v)`：有 link 则发送（包内 clamp 0..100），状态写入**原始 v**。
  - `setConvAware(on)`：有 link 则发送；状态写 on。
  - `rename(name)`：仅当 `name.isNotBlank()` 且有 link 时发送 `Aap.rename(name.trim())`；无状态/日志。
  - `setEq(on,low,mid,high)`：有 link 则发（包内 clamp）；状态写原值；日志 `"耳机端 EQ：${on?"开":"关"} L$low M$mid H$high"`。
  - `setClickHold(i)`：有 link 则 `AapCtl.pkt(CLICK_HOLD, i)`；状态 `clickHold=i`；日志 `"长按柄：${CLICK_HOLD_LABELS.getOrElse(i){"未知($i)"}}"`。
  - `setHearingProtect(on)`：发 `onOff(PPE_TOGGLE,on)`；状态写 on；日志 `"听力保护：${on?"开":"关"}"`。
  - `setPpeCap(level)`：发 `pkt(PPE_CAP, level)`；状态写 level；无日志。
  - `setHrm(on)`：发 `onOff(HRM,on)`；状态写 on；日志 `"心率传感：${on?"已请求开启，等待数据流":"已请求关闭"}"`。
  - `setAssist(amp,tone,balance)`：发 `pkt(HEARING_ASSIST, amp,tone,balance,0)`；状态写原值。
  - `headTracking(on)`：link 未连接 → 日志 `"未发送头部跟踪指令：AAP 控制通道未连接"` 返回；否则发 START/STOP，日志 `"已请求头部数据流，等待 AirPods 传感器回包"` / `"已请求停止头部数据流"`；状态：`headTracking=on`；`on` 时 `head=null, headUpdatedAtMs=null`；`off` 时**两者保持原值**。

### 5.10 PodsService 行为引擎（`PodsService.kt`）
- 常量：actions `app.podsbridge.CONNECT / DISCONNECT / STANDBY / STOP_STANDBY / MODE`，extras `addr`/`mode`，渠道 id `pods_status`（名 `"AirPods 状态"`，IMPORTANCE_LOW），通知 id 1。
- `onCreate`：初始化 Prefs；建渠道；启动前台（connectedDevice）；创建 `link`（log→PodsStore.log）；`link.onEvent=handle`；`link.onClosed(reason)`：日志 `"连接断开: $reason"`、`restoreVolume()`、状态更新（`connected=false, connecting=false, status="已断开：$reason", headTracking=false, head=null, headUpdatedAtMs=null, battery={}, transport=NONE, transportDegraded=false`，其它字段保留）、`updateScan()`、`refreshNotif()`；`PodsController.link=link`；`Effects.register`；`registerCallListener()`；状态 `shizuku = ShizukuBridge.state().label`。
- `onStartCommand`（返回 `START_NOT_STICKY`）：
  - CONNECT：`connect(extra addr, attempts=1)`；
  - DISCONNECT：`link.close()`；状态更新（同上但 `status="已断开"`）；若 `!standby` 则 `stopSelf()`，否则 `updateScan(); refreshNotif()`；
  - STANDBY：`enterStandby()`；
  - STOP_STANDBY：`setting(standby=false)`、反注册 ACL、`link.close()`、停 BLE 扫描、`stopSelf()`（**不更新 connected 等 UI 字段**）；
  - MODE：`NoiseMode.from(intent.getIntExtra(mode,0))?.let{ setNoise }`（缺失/0 → 无操作）。
- ACL 接收器：只有 `saved=deviceAddress` 非空且 `dev.address.equals(saved, true)` 才处理；`ACTION_ACL_CONNECTED` → 日志 `"检测到 AirPods 已连上手机，准备接管"`、`connect(addr, attempts=3)`；`ACTION_ACL_DISCONNECTED` → 日志 `"AirPods 已与手机断开"`、`link.close()`、状态更新（`connected=false, connecting=false, status="待命：AirPods 连上手机后自动接管", headTracking=false, head=null, headUpdatedAtMs=null`）、`updateScan(); refreshNotif()`。
- `enterStandby()`：`setting(standby=true)`；未注册则注册 ACL 接收器（`RECEIVER_NOT_EXPORTED`）；状态若未连接则 `status="待命：AirPods 连上手机后自动接管"`；若 `deviceAddress` 非空且未连接且 `isSystemConnected(addr)`（`AudioManager.getDevices(GET_DEVICES_OUTPUTS)` 中存在 `TYPE_BLUETOOTH_A2DP` 且地址忽略大小写相等）则 `connect(addr, attempts=3)`；`updateScan(); refreshNotif()`。
- `connect(addr, attempts)`：
  - adapter 或 addr 为 null → 状态 `status="蓝牙不可用"` 返回；
  - 若 `connecting || link.isConnected` 返回；
  - `adapter.getRemoteDevice(addr)` 抛异常 → 日志 `"无效地址: ${msg}"` 返回（状态不变）；
  - `name = dev.name ?: "AirPods"`；`registerCallListener()`；状态更新（`connecting=true, status="连接中…", deviceName=name, deviceAddress=addr, shizuku=label`）；刷新通知；
  - 后台单线程：`cancelDiscovery()` 吞异常；循环 `n=1..attempts`：`n>1` 先 sleep 2500ms；`ok=link.connect(dev)`，成功跳出，失败日志 `"第 $n/$attempts 次连接失败"`；
  - 成功 `rememberDevice(name,addr)`，失败日志 `"—— 设备与接口诊断 ——\n" + link.diagnostics(dev)`；
  - 状态更新：`connecting=false, connected=ok, transport= ok ? link.transport : NONE, transportDegraded=false`；`status = !ok ? "AACP 连接失败（已切换到 BLE 电量兜底，详情见「诊断」页）" : (link.verified ? "已连接 · ${link.transport.label}" : "已连接但未确认：2.2s 内没有回包")`；`updateScan(); refreshNotif()`。
- `updateScan()`：`!connected && bleFallback` 时 `BleBattery.start`，否则 `stop`。
- `handle(event)`：
  - `Batt` → `battery = old + parts`（Map 合并，同键覆盖、顺序保留已有在前/新键按 parts 顺序追加）；刷新通知。
  - `Noise` → mode 非 null 日志 `"AirPods 确认噪声模式：${mode.label}"`；`noise = mode ?: old`；刷新通知。
  - `EarDet` → `ear = (primary, secondary)`；`onEar`。
  - `CaLevel` → `onConversation(level)`；`CaEnabled` → `convAware=on`；`AdaptiveLvl` → `adaptiveLevel=level`；`Metadata` → `meta=meta`。
  - `Head` → `headRaw=raw`；`onHead(sample)`。
  - `HeadRaw` → `headRaw=hex`；若 `state.head == null` 日志 `"收到 0x0017 但未能解出字段，原帧已保存到「头部」页"`（每帧都记）。
  - `Ctl` → `onCtl`；`CustomEq` → `eqOn/eqLow/eqMid/eqHigh`。
  - `Other` → 日志 `"未识别包 op=0x%04X %s".format(opcode, hex)`。
- `onCtl(e)`：`v = values.firstOrNull() ?: 0`；`0x16→clickHold=v`；`0x37→hearingProtect=(v==1)`；`0x38→ppeCap=v`；`0x30→hrm=(v==1)`；`0x33→assistAmp=values.getOrElse(0){旧}, assistTone=getOrElse(1){旧}, assistBalance=getOrElse(2){旧}`；其它日志 `"控制回包 id=0x%02X %s".format(id, values.joinToString())`（`joinToString()` 默认 `", "`）。
- `media(key)`：先 `ACTION_DOWN` 再 `ACTION_UP` 派发媒体键。
- `onEar(e)`：`!autoPause` 直接返回；`inEar = 两个位置中 ==IN_EAR 的个数`；`shouldPause = pauseOnAnyRemoval ? inEar < 2 : inEar == 0`；`shouldPause && isMusicActive` → 暂停键、`pausedByUs=true`；`!shouldPause && pausedByUs` → 播放键、`pausedByUs=false`。
- `onConversation(level)`：`!caDuck` 返回；`level in {1,2}`：若 `duckedFrom==null` 记录当前 `STREAM_MUSIC` 音量 `cur`，设为 `max(1, (cur * 0.25).toInt())`；`level == 3 || level >= 8` → 恢复原音量；其它（0、4–7）无操作。`restoreVolume()` 有记录则恢复并清空。
- `onHead(s)`：`now`；若 `now - lastHeadMs > 60`（严格）更新 `lastHeadMs=now, head=s, headUpdatedAtMs=now`；无论是否更新都 `Gestures.feed(s, now)`，为 null 返回；非 null 日志 `"识别到手势: ${g=="nod"?"点头":"摇头"}"`；若 `!ringing || !gestureCalls` 返回；若缺 `ANSWER_PHONE_CALLS` 权限返回；执行 `acceptRingingCall()`（nod）或 `endCall()`（shake），失败日志 `"通话操作失败: ${msg}"`；随后**总是**调 `PodsController.headTracking(false)`。
- `registerCallListener()`：`callCb != null` 或 SDK<31 或未授 `READ_PHONE_STATE` 则返回；创建 `TelephonyCallback.CallStateListener`（先赋给 `callCb` 再 `registerTelephonyCallback(mainExecutor, cb)`，失败日志 `"来电监听失败: ${msg}"`，失败后也保留 callCb 不重试）；回调：`ringing = state == CALL_STATE_RINGING`；若 `gestureCalls && connected && (nod!=null || shake!=null)` 调 `headTracking(ringing)`。
- 通知文案 `buildNotif()`：
  - title = `deviceName` 非空否则 `"PodsBridge"`；
  - `pct(p)`：若 `swapLeftRight` 则 `real` 交换 LEFT/RIGHT（CASE 不变）；取 `battery[real]?.level`；若为空且 `!connected` 取 `ble` 对应 `left/right/case`（**BLE 回退分支不做 swap**）；值显示 `"$v%"` 否则 `"--"`；
  - `hasBattery = battery.isNotEmpty() || (!connected && ble != null)`；
  - text：若 `connected || hasBattery` → `"左 ${pct(LEFT)}  右 ${pct(RIGHT)}  盒 ${pct(CASE)}"` + (`connected` 时 `" · ${noise?.label ?: "—"} · ${transport.label}" + (transportDegraded ? "（降级）" : "")`，否则 `" · BLE"`）；否则 `status`；
  - 仅 `connected` 时加 3 个动作：ANC(2)/TRANSPARENCY(3)/ADAPTIVE(4)，标签为枚举 label；点击产生 `ACTION_MODE` + `EXTRA_MODE=code` 的 service PendingIntent；
  - 持续、仅提醒一次、点击打开 MainActivity。
- `onDestroy`：`restoreVolume(); unregisterAcl(); BleBattery.stop; link.close(); PodsController.link=null; Effects.unregister; 反注册 TelephonyCallback（SDK≥31）`。

### 5.11 启动与宿主（`PodsApp.kt`, `BootReceiver.kt`, `NcTileService.kt`, `audio/Ringer.kt`）
- `PodsApp.onCreate` 顺序：`Prefs.init → PodsStore.load → Effects.load → Gestures.load`；`ShizukuBridge.watch(onAlive: shizuku=state().label；onDead: shizuku="未安装或未运行", transportDegraded = connected && transport==SHIZUKU, 日志 "Shizuku 服务已断开，特权通道失效；已连接会话降级运行")`；守护线程跑 `SelfCheck.run()`，日志 `"启动自检：${summary}"`，若 `!ctor6 && !ctor8` 再日志 `"⚠ 反射构造器全部缺失，无 Shizuku 时将无法建链"`。
- `SelfCheck.Result.summary`：`"HiddenApiBypass ${✓/✗} · 6 参构造器 ${✓/✗} · 8 参构造器 ${✓/✗} · createL2capChannel ${✓/✗}"`；`hiddenApi` 只检查调用未抛异常；`ctor6/ctor8` 查声明构造器参数个数；`l2capMethod` 查 `BluetoothDevice` 声明方法名含 `l2cap`（忽略大小写）。
- `BootReceiver`：仅 `BOOT_COMPLETED`；读 `standby`（默认 false）；需 `BLUETOOTH_CONNECT` 已授权；启动前台服务 `ACTION_STANDBY`。
- `NcTileService`：`onStartListening→refresh`；`onClick→cycleNoise()` 后主线程延迟 400ms `refresh`；`refresh`：label `"AirPods"`；subtitle = 已连接时 `noise?.label ?: "已连接"` 否则 `"未连接"`；state = 已连接 ACTIVE 否则 INACTIVE。
- `Ringer`：`start(seconds=12)` 先 `stop()`；创建 `ToneGenerator(STREAM_MUSIC, 100)` 失败直接返回（`ringing` 不变 false）；成功则 `ringing=true`，以 0ms 初始/900ms 周期播放 `TONE_CDMA_ALERT_CALL_GUARD` 700ms，并 `seconds` 秒后 `stop()`；`stop()` 置 false、shutdownNow 调度器、stopTone/release 吞异常。

### 5.12 链路与 Shizuku（`aap/AapLink.kt`, `shizuku/*.kt`）
- `AapLink.connect(device)`（阻塞）：先 `close()` 并重置 `closing=false, firstEventAt=0, verified=false, transport=NONE`；`unlockHiddenApi()`（失败日志 `"HiddenApiBypass 失败: ${msg}"`）；依次尝试 4 种策略，每种 8 秒看门狗（超时日志 `"  超过 8 秒无响应，中止本次尝试"` 并 close）：
  1. `"Shizuku 特权通道（shell 身份建 L2CAP）"`：`PrivilegedBluetooth.openL2cap(device, 0x1001)`，null 则抛 `"Shizuku 通道不可用"` → Transport.SHIZUKU
  2. `"隐藏构造器 L2CAP 加密（Android 16 MITM）"`：8 参构造器 `(device, 3, true, true, PSM, null, true, false)` → REFLECTION
  3. `"隐藏构造器 L2CAP 加密"`：6 参构造器 `(device, 3, true, true, PSM, null)` → REFLECTION
  4. `"隐藏构造器 L2CAP 不加密"`：6 参构造器 `(device, 3, false, false, PSM, null)` → REFLECTION
  - 每次先日志 `"尝试: $name"`；成功后取消看门狗、保存 socket/out、启动读线程、`handshake()`（发 HANDSHAKE，sleep 150ms，发 ENABLE_FEATURES，sleep 100ms，发 REQUEST_NOTIFICATIONS）、`verify(2200)`（每 40ms 轮询 `firstEventAt > 0`，超时 false）；`verified=confirmed`；`transport=path`；Shizuku 路径按 confirmed 调 `markVerified()`/`markUnverified()`；日志 `"✓ $name 连接成功（PSM 0x1001，通道已确认）"` 或 `"△ $name 已建链，但 2.2s 内没有任何回包，通道未确认"`；返回 true（**未确认也返回 true**）。
  - 异常：取消看门狗；若是 `InvocationTargetException` 取 target；日志 `"✗ $name（${elapsed}ms）: ${simpleName}: ${message}"`；关闭 current；继续下一策略。全部失败返回 false。
- `send(b)`：记录调用时 generation；单线程队列执行：generation 变化或 closing 则丢弃；写并 flush；异常日志 `"发送失败: ${msg}"`。
- 读线程：4KB 缓冲循环 `read`（<0 结束，0 跳过）；`Aap.parseAll(buf[0..n))` 每个事件首次设置 `firstEventAt=now` 并回调 `onEvent`；正常 EOF 且 `!closing && generation==thisGeneration` → `onClosed("对端关闭了连接")`；异常同理 `onClosed("读取中断: ${msg}")`。
- `close()`：`closing=true; generation++; socket?.close(); socket=null; out=null`（执行器不关闭）。
- `diagnostics(device)`：`设备：${name ?: "未知"} / ${address}`、`已配对：${bondState==BOND_BONDED}`、`传输：经典蓝牙 BR/EDR L2CAP，PSM 0x1001`，再拼接 `probe()`。
- `probe()`：隐藏 API 解锁；列出 `BluetoothSocket` 声明构造器（`== BluetoothSocket 构造器 ==`）、`TYPE_*` 字段（`== BluetoothSocket TYPE_* ==`）、`BluetoothDevice` 含 l2cap 的方法（`== BluetoothDevice 中含 l2cap 的方法 ==`）、`== Shizuku ==` 段（状态、特权通道路由标签、`PrivilegedBluetooth.probe()`），各段异常写 `失败: ${msg}`。
- `ShizukuBridge`：`State{NO_SERVICE("未安装或未运行"),NOT_GRANTED("已连接，未授权"),READY("已授权")}`；`state()`：异常→NO_SERVICE；`!pingBinder()`→NO_SERVICE；`isPreV11()`→READY；`checkSelfPermission()==GRANTED`→READY；否则 NOT_GRANTED。`requestPermission(code,cb)`：READY 立即 true；NO_SERVICE 立即 false；否则加监听（不注销）并请求，失败立即 false；回调仅处理 `code == requestCode`。`exec(cmd)`：反射 `Shizuku.newProcess(["sh","-c",cmd], null, null)`，读 stdout 全部（不含 stderr，除非命令自带 `2>&1`），`waitFor(8s)`（忽略返回值，不销毁进程），返回 `out.trim()`；异常返回 `"ERR ${simpleName}: ${message}"`。`grantRuntime(pkg, perms)`：逐个 `exec("pm grant $pkg $perm 2>&1")`，输出（忽略大小写）含 `Error`、`Exception`、`not a changeable` 则记失败，返回失败列表（保序）。`hardenStandby(pkg)`：依次执行 3 条命令并 `appendLine` 后整体 `trim()`（未被调用）。`serviceBinder(name)`：`ShizukuBinderWrapper(SystemServiceHelper.getSystemService(name))` 异常→null。`watch`：注册 binder 到达/死亡监听，异常吞。
- `PrivilegedBluetooth`：缓存键 `shizuku_l2cap`（-1 未知 / 0 不可用 / 1 可用），标签 `"可用（已验证）" / "不可用（已回退）" / "未探测"`；`resetCapability→-1`，`markVerified→1`，`markUnverified→-1`。
  - `proxy()`：取 `bluetooth_manager` binder → 反射 `IBluetooth$Stub.asInterface`；失败 null。
  - `candidates()`：proxy 方法中名字含 `l2cap`（忽略大小写）且返回类型可赋给 `ParcelFileDescriptor`。
  - `openL2cap(device, psm)`：非 READY 或缓存==0 → null；proxy 为 null → null；遍历候选：`buildArgs`（参数中 int 原始类型 >1 个 → null；int→psm、String→address、boolean→false、类型名以 `AttributionSource` 结尾→null、其它→null）；反射调用，结果须为 `ParcelFileDescriptor`；按 7 参构造器 `(pfd, device, 3, false, false, psm, null)` 包成 socket，失败关 pfd 继续；**遍历结束（含候选为空）写缓存 0** 并返回 null。
  - `probe()`：非 READY `"Shizuku 未就绪"`；无 proxy `"取不到 bluetooth_manager"`；列全部含 l2cap 方法签名，空则 `"IBluetooth 无 l2cap 方法（本机版本未开放）"`；异常 `"探测失败：${msg}"`。

### 5.13 UI 与格式（`MainActivity.kt`, `ui/*.kt`）
- 入口：`enableEdgeToEdge`；`PodsTheme { App() }`。
- `App`：`tab` (0 控制/1 音效/2 头部/3 诊断，标签 `["控制","音效","头部","诊断"]`)、`playerOpen`；`granted` 初始检查 `BLUETOOTH_CONNECT`；首次组合 `LaunchedEffect`：`Effects.probe()`；若未授权请求 `[BLUETOOTH_CONNECT, BLUETOOTH_SCAN]`（SDK≥33 加 `POST_NOTIFICATIONS`）；结果回来重查 `granted`。`playerOpen` 时只渲染 `NowPlayingScreen(onClose)`（不显示底栏）。否则 `PodsBackground` + 透明 `Scaffold(bottomBar=GlassTabBar)`，内容为可滚动 `Column`（padding 16dp、间距 12dp）：未授权时顶部 `GlassSection("需要授权")`（文本 `"需要「附近的设备」权限才能连接 AirPods"` + 主按钮 `"授予权限"`，点击只请求 CONNECT+SCAN）；然后按 tab 渲染。
- ControlTab：
  - 顶部 `NowPlayingEntry`：封面 52dp 或占位；标题 `title.ifEmpty{"正在播放"}`；副标题 `artist.ifEmpty{ listenerReady ? "当前没有媒体" : "需授予通知使用权" }`；右侧 `"打开"`。
  - 设备卡标题 `deviceName.ifEmpty{"AirPods"}`；状态文案；电量三行（按 `swapLeftRight` 交换左右；进度 `level/100`；文本 `"--"` 或 `"${level}%" + (CHARGING ? " ⚡" : "")`）；有 meta 时 `"${name ?: ""} · ${model ?: ""} · 固件 ${firmware ?: ""}"`；佩戴行 `"佩戴：${ear.first.name} / ${ear.second.name}"`（枚举英文名）；`connected||connecting` 显示 `"断开"`；`"响铃定位"/"停止响铃"` 用局部 `ringing` 切换（不订阅 `Ringer.ringing`，12 秒自动停后不同步）。
  - `!connected && ble!=null` 显示离线电量卡（按 swap 交换左右，文本 `"左 $l　右 $r　盒 $box"` 含全角空格；信号行 `"信号 ${rssi} dBm。取的是附近信号最强的一副 AirPods，周围有别人的可能读到别人的。"`）。
  - `!connected` 显示已配对设备列表：`bondedDevices`（抓 SecurityException→空；名字缺省 `"未知设备"`；按名字包含 `"AirPods"` 忽略大小写降序稳定排序；`remember(ui.status)` 仅状态变化时重查）；空列表文案 `"没有已配对设备，或还没授予蓝牙权限。请先在系统设置里把 AirPods 配对。"`；每行 `"连接"` 按钮 `enabled=!connecting`，点击 `ACTION_CONNECT addr`。
  - 噪声控制卡：4 个选项（`NoiseMode.entries` 顺序 OFF/ANC/TRANSPARENCY/ADAPTIVE）`selected = noise==m, enabled=connected`；自适应滑杆本地状态 `remember(ui.adaptiveLevel)`、文案 `"自适应强度：${lvl.toInt()}（0=放进更多环境音，100=更强降噪，仅自适应模式有效）"`，松手才发 `setAdaptiveLevel(lvl.toInt())`，`enabled=connected`；对话感知开关 `checked = convAware==true`，未连接时不发指令。
  - 耳机调节卡：说明文案；三个 `LabeledSlider`（增音/音调/平衡，0–100，`enabled=connected`，松手才发，本地值 `remember(value)`，文本 `"$label：${v.toInt()}"`）。
  - 触控卡：`CLICK_HOLD_LABELS` 两个选项，`selected = clickHold==i, enabled=connected`；说明文案。
  - 听力保护卡：开关 `hearingProtect`（仅 connected 时发）；文本 `"上限等级：${ppeCap==0?"未设置":"档 ${ppeCap}"}"`；1/2/3 选项 `selected = ppeCap==lv, enabled=connected`；说明文案。
  - 自动化卡：开关项：`autoPause`、`pauseOnAnyRemoval`、`caDuck`、`swapLeftRight`（均 `PodsStore.setting`）；`standby` 开关发 `ACTION_STANDBY`/`ACTION_STOP_STANDBY`（状态由服务改）；`standby && deviceAddress.isEmpty()` 时提示 `"待命需要先手动连接成功一次，用来记住你的 AirPods。"`；`bleFallback` 开关；小米提示文案。
  - 重命名卡：输入框 `"新名称"`；按钮 `"应用"` `enabled = connected && name.isNotBlank()`；点击 `rename(name)`；说明文案。
- EffectsTab：
  - 系统音效卡：开关 `fx.enabled`；会话文案 `"已挂载的播放器音频会话：${fx.sessions}　全局会话：${globalAttached == true ? "可用" : globalAttached == false ? "被系统拒绝" : "未尝试"}"`；说明文案；预设 chips 按每行 3 个（14 个预设）；频段行：频率 `hz>=1000 ? "%.1f kHz".format(hz/1000f) : "$hz Hz"`，增益 `"%+.1f".format(v/100f)`，`"…：… dB"`；每个频段 Slider（每次 `onValueChange` 即调 `setBand(i, it.toInt())`，范围 `minMb..maxMb`）；低音 `"低音增强：${bass/10}%"` + Slider 0..1000（实时 `setBass`）；虚拟环绕同理。
  - 耳机端 EQ 卡：开关 `eqOn`（**未按 connected 门控**，点击即 `setEq(it, ...)`）；低/中/高 `LabeledSlider`（`enabled=connected`，松手发）；说明文案。
  - 系统空间音频只读卡：`spatializerInfo`：`"可用：${isAvailable}　已开启：${isEnabled}　沉浸级别：${immersiveAudioLevel}　头部追踪器：${isHeadTrackerAvailable}"`，异常 `"读取失败：${msg}"`；说明；按钮打开系统声音设置（NEW_TASK）。
- HeadTab：
  - 头部传感器卡：说明；`"开始"`（`connected && !headTracking`）/`"停止"`（`connected && headTracking`）；状态四选一：`!connected→"请先连接 AirPods。"`；`!headTracking→"跟踪未启动，点击「开始」请求传感器数据。"`；`head==null→"已发送启动请求，尚未收到数据；若一直如此，请检查耳机型号/固件及 AAP 控制连接。"`；否则 `"已收到传感器数据 · 最近更新 $receivedAt"`（`HH:mm:ss` 本地时区 Locale.getDefault）；数值文本 `f(v)="%.2f".format(v/1000f)`：无 head `"朝向与加速度：等待数据"`，否则 `"朝向 1/2/3：${f(o1)} / ${f(o2)} / ${f(o3)}\n加速度 水平/垂直：${f(ax)} / ${f(ay)}"`；`headRaw` 非空显示 `"最近一帧 0x0017：${headRaw.take(160)}"` 与 `"校准字段映射"` 按钮（`parseHeadFields→calibrate`，日志 `"字段校准失败：这一帧解不出 3 个以上数值字段"` 或 `"已固化头部字段映射 ${map.encode()}（o1,o2,o3,ax,ay）"`）。
  - 心率卡：开关 `hrm`（仅 connected 时发）；说明。
  - 手势卡：说明；状态 `"点头：${nod==null?"未录入":"已录入（轴 ${nod.axis+1}）"}　摇头：…"`；录入中文本 `"录入${learning=="nod"?"点头":"摇头"}中，请重复动作…"`；`"录入点头"`/`"录入摇头"` 按钮 `enabled = connected && learning==null`，点击时若未在跟踪则先 `headTracking(true)` 再 `startLearn`；`"清除录入"` 总是可点；`gestureCalls` 开关：`setting` 后当开启时请求 `READ_PHONE_STATE, ANSWER_PHONE_CALLS`；说明。
  - `nod/shake` 用 `remember(ui.logs.size, ui.head)` 刷新（`Gestures` 无可观察状态）；`learning` 直接读取。
- DiagTab：
  - 设备信息：`"${MANUFACTURER} ${MODEL} · Android ${RELEASE}（API ${SDK_INT}）\n补丁 ${SECURITY_PATCH}\n${DISPLAY}"`。
  - Shizuku 卡：`self=remember{SelfCheck.run()}`；`"状态：${state().label}　L2CAP：${capabilityLabel()}"`；`"当前通道：${transport.label}" + (degraded ? "（降级运行：Shizuku 已断开，会话仍在跑）" : "")`；`"启动自检：${self.summary}"`；说明文案；`"授权"` 按钮 `requestPermission(1001)` 回调更新 `shizuku` 并日志 `"Shizuku 授权成功"`/`"Shizuku 授权未通过"`；`"授予蓝牙权限"` 线程内 `grantRuntime(pkg, [BLUETOOTH_CONNECT, BLUETOOTH_SCAN])`，回查系统权限，日志 `"静默授权：命令失败 ${failed.size} 项，回查仍缺 ${missing.joinToString().ifEmpty{"无"}}"` 并更新 `shizuku`；`"重置通道探测缓存"` 按钮重置并日志 `"已重置 Shizuku 通道探测缓存，下次连接会重新尝试"`。
  - 连接日志卡：`"复制完整诊断报告"`：`"PodsBridge 诊断报告\n$info\n状态：${ui.status}\n\n${AapLink{}.probe()}\n\n${logs.joinToString("\n")}"` 写剪贴板；`"探测蓝牙接口"`：`PodsStore.log(AapLink{ PodsStore.log(it) }.probe())`；`"打开系统蓝牙设置"`；日志展示：空 `"暂无日志"`，否则 `logs.takeLast(80).joinToString("\n")`。
- NowPlayingScreen：
  - 固定蓝调主题由全局 `PodsTheme` 驱动（不特殊禁用动画）。
  - 顶栏：关闭圆钮 44dp、时间 `HH:mm`（`remember(now/30000)`，`now` 在播放时每 500ms 更新、暂停时停止循环并在进入/退出播放时各设一次）、AirPods 圆钮（无点击效果）；`Spacer(weight 1)`；封面 `Artwork(168dp)`：仅当 `!listenerReady` 可点，点击打开通知监听设置；`Spacer(22)`；标题 `title.ifEmpty{"未在播放"}` 24sp SemiBold 单行省略居中；间距 6；副标题 `artist.ifEmpty{ listenerReady ? "当前没有媒体" : "点封面去授予通知使用权" }` 18sp 单行省略；`Spacer(weight 1)`；底部行：上一首 60dp（`enabled=hasMedia`）、进度环 84dp/3dp 内嵌播放暂停 66dp（`enabled=hasMedia`）、下一首 60dp（`enabled=hasMedia`）；`Spacer(10)`。
  - `progress = durationMs > 0 ? (positionAt(now).toFloat() / durationMs).coerceIn(0f,1f) : 0f`。
  - 图标全部 Canvas 绘制（Close/Prev/Next/Pause/Play/AirPods/ProgressRing，尺寸与比例见 `ui/Glass.kt:245-341`）。
- 主题/配色（`ui/Palette.kt`, `ui/PodsTheme.kt`）：
  - `DefaultSeed = 0xFF2B6EA6`；seed 取 `MediaStore.state.seed ?: DefaultSeed`；`rememberAnimatedSeed`：目标变化时 650ms 内按 16ms 步进 `lerp(from,target,t)`，t 夹 0..1（Compose `lerp` 的色彩空间需确认，见 Q36）。
  - `paletteFrom(seed)`：`toHsl` → `h,s`（s clamp 0.25..0.85）→ `top=hsl(h, clamp(s*0.9,0.35,0.75), 0.12)`，`mid=hsl(h, clamp(s*0.85,0.35,0.70), 0.24)`，`bottom=hsl(h, clamp(s*0.55,0.25,0.55), 0.42)`；玻璃/边框固定白色 alpha 0.16/0.05/0.22；`buttonTop=hsl(h,0.60,0.68)@0.55`、`buttonBottom=hsl(h,0.55,0.42)@0.55`；`textPrimary=0xFFF6FAFE`、`textSecondary=hsl(h,0.65,0.77)`、`accent=hsl(h,0.80,0.76)`、`onAccent=hsl(h,0.70,0.10)`。全部 HSL 运算在 Kotlin 为 **Float** 精度；`toHsl`/`hslColor` 公式见 `Palette.kt:84-118`。
  - Material 深色方案映射：`primary=accent, onPrimary=onAccent, primaryContainer=mid, onPrimaryContainer=textPrimary, secondary=textSecondary, onSecondary=onAccent, background=top, onBackground=textPrimary, surface=mid, onSurface=textPrimary, surfaceVariant=mid, onSurfaceVariant=textSecondary, outline=textSecondary@0.5, error=0xFFFF8A80, onError=0xFF2B0A12`。亮色模式不使用。

### 5.14 资源 / Manifest / CI
- Manifest 权限：`BLUETOOTH_CONNECT, BLUETOOTH_SCAN(neverForLocation), FOREGROUND_SERVICE, FOREGROUND_SERVICE_CONNECTED_DEVICE, POST_NOTIFICATIONS, MODIFY_AUDIO_SETTINGS, RECEIVE_BOOT_COMPLETED, READ_PHONE_STATE, ANSWER_PHONE_CALLS`；`uses-feature bluetooth required`。
- 组件：`PodsApp`(Application)、`MainActivity`(LAUNCHER)、`BootReceiver`(BOOT_COMPLETED, not exported)、`PodsService`(foregroundServiceType=connectedDevice)、`rikka.shizuku.ShizukuProvider`(authorities `${applicationId}.shizuku`)、`MediaListener`(NotificationListenerService, exported, BIND_NOTIFICATION_LISTENER_SERVICE)、`NcTileService`(QS_TILE, exported, icon `ic_pods`, label `"AirPods 降噪"`)。`allowBackup=false`。
- 字符串 `app_name="PodsBridge"`；主题 `Theme.PodsBridge`（Material.Light.NoActionBar，透明状态/导航栏，windowBackground `#FFFDF2EC`）；`colors.xml`（bg `#FFFDF2EC`、accent `#FFB4532A`，仅用于主题）；图标 `ic_pods`（24dp 白色单耳机塞路径）、`ic_launcher_fg`（108dp 白色路径，group scale 1.8、translate -24,-24）、`mipmap-anydpi-v26/ic_launcher`（adaptive icon：background `@color/accent`，foreground `@drawable/ic_launcher_fg`；无 fallback png）。
- CI：push main/tag v*、PR、手动触发；JDK 17 + Gradle 8.10.2 `assembleDebug`；记录 sha256；上传 artifact `PodsBridge-apk`；tag 时用 `gh release create/upload` 发布 debug APK；失败上传 reports。

## 6. 测试与差分方案（待 Q3/Q4 确认后落地）

1. **黄金用例（golden）**：`test/fixtures/<module>/*.json`，每条形如 `{id, input, expected, notes}`。`expected` 由旧 Kotlin 代码实际执行产生（harness 输出），不是手写推断；边界与随机语料固定种子、可复现。Dart 单测逐条回放并精确比对（浮点模块按 Q4 决定逐位或容差）。
2. **旧实现采集器（`tool/legacy_harness`）**：只读引用旧源码/编译产物，不修改 legacy。
   - 纯 Kotlin 模块（Proto/Aap/AapCtl/HeadCodec/Gestures/Effects 数学部分/BLE 解码/NowPlaying 逻辑）：JVM + kotlinx-coroutines + 最小 Android 桩（或 Robolectric）即可执行；`Prefs.sp` 未初始化时自动退化为默认值/无写入，也可通过 Robolectric 注入真实 SharedPreferences 测试持久化路径。
   - 依赖 Android 框架但纯逻辑部分（Effects.probe、Palette、MediaListener 的元数据回退、Ringer 调度等）：Robolectric（需 JDK 17/22 + Gradle + Android SDK 依赖下载）。
   - 反射/Shizuku/BluetoothSocket/AudioEffect/Telephony/Tile/Notification 真实调用：只有真机或模拟器能验证；无设备时只能做「端口接口 + 行为轨迹」契约测试（见 Q3/Q4）。
3. **差分运行器（`tool/diff_runner.dart`）**：对同一语料分别调用 legacy harness（新进程/文件交换 JSON）与 Dart 实现，规范化输出（如字节→hex、Map→有序键值、Event→标记联合）后逐字段比较；任何差异打印最小复现输入并以非 0 退出。随机语料生成器覆盖：任意长度 0..64 字节、边界截断、多包拼接、非法头、重复字段、极值 varint/fixed、UTF-8 多字节、时间序列等。
4. **UI 验证**：Flutter widget 测试覆盖交互契约（按钮 enabled、开关/滑杆回调、文案、导航切换）；如 Q4 要求视觉一致，再启用 `matchesGoldenFile` 截图对比（字体/抗锯齿差异需指定基准环境）。
5. **每模块门槛（CLAUDE.md + 用户要求）**：
   - 先写契约（文档/测试），再实现；测试不得为通过而删改断言；
   - 模块单测 + 黄金回放 + 差分全部通过；
   - `flutter analyze` 零告警（含 info），`dart format --output=none --set-exit-if-changed` 通过；
   - 更新 `PROGRESS.md`（模块、提交哈希、测试命令与结果、遗留问题）；
   - 一个模块一个 commit；legacy 目录无任何改动（提交前用校验/`git diff -- legacy` 确认）。
6. **前期准备（阶段 2）**：git 初始化与 legacy 基线提交（或用户指定的布局）、Flutter 工程骨架、M0 工具链（harness + fixture 格式 + diff runner + CI 方案）。

## 7. 旧代码中疑似缺陷 / 不一致汇总（均未修改，待确认是否原样保留）

| # | 位置 | 现象 | 关联问题 |
|---|---|---|---|
| 1 | `PodsService.kt:103-109` | `ACTION_STOP_STANDBY` 停止服务但不清 `connected`/`status` 等 UI 状态；若此时已连接，状态残留 | Q24 |
| 2 | `PodsService.kt:350-364` vs `MainActivity.kt:302-310` | 通知栏 BLE 电量不随 `swapLeftRight` 交换，控制页 BLE 卡会交换 | Q25 |
| 3 | `PodsApp.kt:18-29` | Shizuku `onAlive` 只更新状态标签，不重置 `transportDegraded`（降级标记留到下次 connect/disconnect） | Q38 |
| 4 | `MediaListener.kt:129-141` | 异步取封面仅以 sessionToken 防过期：同一会话连续两次元数据更新时，旧结果可能覆盖新封面 | Q33 |
| 5 | `MediaListener.kt:51-55` | `onSessionDestroyed` 只 `clear()`，不置空 controller/detach | Q33 |
| 6 | `MediaListener.kt:85-102` | 同一会话重新 bind 只 `pushState` 不重推元数据；metadata 变 null 时保留旧标题 | Q33 |
| 7 | `PodsService.kt:322-343` | 先给 `callCb` 赋值再注册，注册失败后不再重试 | Q29 |
| 8 | `PodsService.kt:172-175` | `connect` 中 `dev.name` 未捕获 `SecurityException`；缺 addr 时状态写「蓝牙不可用」 | Q38 |
| 9 | `PodsService.kt:283-294` | 压低音量公式 `max(1,(cur*0.25).toInt())` 在 cur=0 时会把音量升到 1；cur=2 时变为 1 | Q27 |
| 10 | `PodsStore.kt:121-139` | `setAdaptiveLevel`/`setEq` 发送值 clamp 0..100 但状态存原值；未连接时其余 setter 仍改状态，`setNoise`/`headTracking` 则拒绝 | Q21 |
| 11 | `PodsStore.kt:180-182` | `headTracking(false)` 保留 `head` 与 `headUpdatedAtMs` | Q23 |
| 12 | `HeadCodec.kt:53-58` | 保存映射缺字段时回退到位置值而非 0 | Q9 |
| 13 | `HeadCodec.kt:74-84` vs `Aap.kt:110-118` | `parseHead` 与 `parseHeadFields` 成功条件不一致（decode vs 原始字段数） | Q12 |
| 14 | `Effects.kt:193-196` | `setBand` 下标越界时仍把预设改成「自定义」 | Q30 |
| 15 | `Effects.kt:198-206` | `setPreset` 未知名称静默忽略；负增益 `toInt` 向 0 截断 | Q30 |
| 16 | `Gestures.kt:42-45, 66-85` | `clear()` 不重置 learning/窗口/冷却；`startLearn` 任意 kind 都当 shake 保存 | Q28 |
| 17 | `Ringer.kt:18` / `MainActivity.kt:280` | `Ringer.ringing` 未被 UI 订阅，12 秒自动停止后按钮仍显示「停止响铃」 | Q34 |
| 18 | `Effects.kt:193-210` / `MainActivity.kt:420-428` | 系统 EQ 滑杆每次拖动事件都 `save()+applyAll()`；耳机 EQ 开关不受 `connected` 限制 | Q35 |
| 19 | `NowPlayingScreen.kt:65-75` | 时钟只在播放时刷新；按 30s 桶计算，最多滞后 0.5s；暂停时冻结 | Q34 |
| 20 | `ShizukuBridge.kt:88-92` | `hardenStandby` 未被任何代码调用；`requestPermission` 监听器不注销 | Q7/Q37 |
| 21 | `AapCtl.kt:19` / `Aap.kt:121-124` | `STEM_CONFIG` 未解析；`KNOWN_OPS` 混入控制 id 作为 opcode | Q16 |
| 22 | `Aap.kt:186-202` | 电池条目按 `i+4 >= size` 停止（需 5 字节），与 size>=7 守卫的边界 | Q15 |
| 23 | `NowPlayingScreen.kt:73-74` | 时钟用 `SimpleDateFormat(..., Locale.getDefault())` 但 `Date()` 取当前时刻而非 `now`；跨 30s 桶时才重算 | Q34/Q39 |
| 24 | `PodsService.kt:58-60` | `ringing` 只在 API 31+ 且有权限时更新；更低版本永不为 true（minSdk 29） | Q29 |

## 8. 不确定点
全部待确认项已按可答复格式列在 **`OPEN_QUESTIONS.md`**（Q1–Q39，含位置、旧行为、选项与建议默认）。其中 **Q1–Q4 为阻塞项**：答复前无法开始阶段 2（搭骨架/黄金用例/差分环境）。其余按模块在对应实现前确认即可；若希望全部沿用旧行为，可统一回复「除 … 外全部按旧行为保留」。
