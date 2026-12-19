# 不确定点清单（待确认）

> 用法：按编号回复即可（例如「Q1=A，Q2=保留现状…，其余按建议」）。每条都有「建议」默认值；若你希望**全部沿用旧行为**，可直接回复「除 Q1–Q4 外全部按旧行为保留」，但 Q1–Q5 仍建议明确选择。
> 优先级：**P0** = 阻塞阶段 2（搭骨架/黄金用例/差分环境）；**P1** = 进入协议/算法模块（M1–M7）前需确认；**P2** = 进入业务/平台/UI 模块（M8–M13）前需确认。旧行为细节见 `MIGRATION.md` §5。

---

## A. 工程与边界（P0）

### Q1 [P0] Flutter/Dart 与 Android 原生层的边界
- 位置：L2CAP 隐藏构造器/Shizuku（`AapLink.kt`、`PrivilegedBluetooth.kt`、`ShizukuBridge.kt`、`SelfCheck.kt`）、AudioEffect（`Effects.kt`）、ToneGenerator（`Ringer.kt`）、NotificationListener/MediaSession/Palette（`MediaListener.kt`）、BLE 扫描（`BleBattery.kt`）、Telecom/Telephony/音量（`PodsService.kt`）、前台服务/通知/磁贴/开机/SharedPreferences。
- 旧行为：这些能力全部依赖 Android 框架或隐藏 API，纯 Dart 无法直接调用。
- 需确认：
  1. 目标平台是否**仅 Android**（iOS 无法经公开 API 建 L2CAP/AAP）？桌面/Web 是否需要？
  2. 是否接受「**Dart/Flutter 承担全部状态、协议、算法与 UI；Android 侧保留薄的原生通道/插件（Kotlin 或 Java）**」这一分层？还是要求仓库中不出现任何 Kotlin（只能用现成 Flutter 插件；但 L2CAP/Shizuku/AudioEffect/QS 磁贴/BootReceiver 等将无法等价实现）？
  3. 媒体封面主色（androidx Palette）允许用 Flutter 插件/原生通道/纯 Dart 重写中的哪一种？
- 建议：**仅 Android；Dart 全量业务+UI + 薄原生 Android 通道（Kotlin）**；Palette 用纯 Dart 重写并配差分（若不可行再走原生通道，见 Q33）。

### Q2 [P0] 仓库布局、`legacy/` 与 git
- 现状：根目录是 Gradle 工程（`app/`、`build.gradle.kts` 等），不是 git 仓库，也没有 CLAUDE.md 提到的 `legacy/`。
- 需确认：
  1. 是否允许 `git init`，并把现有 Kotlin 工程**原样移动**到 `legacy/`（只移动、不改任何内容）作为只读基准与首个 commit？还是保持现有路径不动（`app/` 等留在根），Flutter 工程建在子目录（如 `flutter_app/`）？
  2. Flutter 工程根目录放哪（仓库根还是子目录）？
  3. `.github/workflows/build.yml` 是替换为 Flutter 构建、并存还是保留不动？旧 Kotlin 工程是否需要保持可构建（供差分采集）？
- 建议：`git init` → 原样移动到 `legacy/` 并提交基线 → Flutter 工程放根目录；旧 CI 保留在 `legacy/.github` 作为参考，新增 Flutter CI。

### Q3 [P0] 工具链与差分测试的运行环境
- 现状：本机无 Flutter/Dart、无 Android SDK；PATH 上的 `java` 段错误，可用 JDK 22（`D:/Program Files/Java/jdk-22`）；Gradle 缓存只有 8.9/9.3.1/9.8.2（CI 用 8.10.2）。
- 需确认：
  1. 是否允许我安装/配置 Flutter SDK 与 Android SDK（体积较大，需联网）？还是用 GitHub Actions 跑构建与测试？
  2. 旧 Kotlin 黄金输出的采集方式接受哪一种：
     - **A. 本地/CI 的 JVM + Robolectric harness**：只读引用 `legacy/` 源码运行纯逻辑与可模拟的框架类（推荐，可自动生成黄金与差分）；
     - **B. 真机/模拟器 instrumented 测试**：覆盖更广但需要设备与 Android SDK；
     - **C. 不执行旧代码，黄金值靠阅读源码手工推导**（不推荐：无法保证差分，易误读）。
  3. 跨平台/框架行为（Bluetooth、Shizuku、AudioEffect、媒体会话、通知、磁贴）在没有真机时是否接受「端口抽象 + 假适配器 + 归一化行为轨迹」契约测试？真机差分是否由你来跑？
- 建议：你授权安装 Flutter + Android SDK（或启用 Actions）；采用 **A 为主 + C 兜底非 JVM 平台层**；平台层做契约测试，真机验证清单由我提供。

### Q4 [P0] 黄金/差分判定标准与 UI 一致性
- 现状：旧仓库无任何测试；纯逻辑可逐字节比对，但存在 Float32/Double/颜色插值等精度问题，UI 依赖 Compose 渲染。
- 需确认：
  1. 纯逻辑差分是否要求精确一致（字节、整数、字符串）；含 `ln` 的预设插值、含 Float32 的配色/媒体位置是否允许极小容差（如 1 ULP 或数值差 ≤1e-6）还是要求逐位一致（需 Float32 模拟）？
  2. UI 验收：只需要**功能/交互/文案一致**（widget 测试），还是需要**像素级截图对比**（需固定字体/设备，Compose 与 Flutter 渲染差异大）？
  3. 「测试全过 + lint/typecheck 零告警 + 差分通过」中的 lint 是否指 `flutter analyze` 零 info 告警 + `dart format --set-exit-if-changed`？是否接受为此引入 `very_good_analysis` 等严格规则集，还是只用 `flutter_lints` 默认集？
- 建议：精确值与可精确者逐位一致；超越函数/颜色允许已记录的数值容差（≤1e-6 或 1 ULP，逐条在 fixture 中标注）；UI 以 widget 测试 + 关键截图为主，不做像素级硬对比；lint 用 `flutter_lints` 零告警 + format 检查。

### Q5 [P0] 应用标识、存储兼容与配置
- 旧行为：`applicationId app.podsbridge`、`versionCode 4 / versionName 2.3.0`；SharedPreferences 文件 `podsbridge`，键名见 `MIGRATION.md` §5.9；通知渠道 `pods_status`；`allowBackup=false`。
- 需确认：
  1. 是否保留 `app.podsbridge` 与版本号（或从 2.3.0 起继续递增）？
  2. 是否要兼容**覆盖安装**并读取旧 SharedPreferences（需原生读取 `podsbridge` XML）/ 旧通知渠道 id？还是允许全新存储（`shared_preferences` 默认文件）？
  3. 是否保持 debug 签名、应用名 `PodsBridge`、包内资源路径/图标沿用？
- 建议：保留 applicationId、应用名、通知渠道 id；版本号在 Flutter 首版用 `2.3.0+4` 或 `3.0.0+1` 由你定；读取旧 `podsbridge` 偏好做一次性迁移（成本低，避免老用户丢设置）。

---

## B. 协议与编解码（P1，M1–M3 前）

### Q6 [P0/P1] 语言、时区与数字格式
- 旧行为：所有文案硬编码中文；`PodsStore.log` 用 `HH:mm:ss` + 本地时区 + Locale.US；`HeadTab`/`NowPlayingScreen` 时间用 `HH:mm:ss`/`HH:mm` + Locale.getDefault + 本地时区；`%.1f`、`%+.1f`、`%.2f`、`%04X`、`%02X` 使用 JVM 默认 Locale（小数点为逗号的 Locale 会改变显示；Java Formatter 舍入为 HALF_UP）。
- 需确认：是否保持「中文硬编码 + 设备本地时区」，数字格式化是**固定英文/点号**（Locale.ROOT/en_US，推荐，跨设备稳定）还是保留跟随系统 Locale？是否需要 Flutter 的国际化（intl/arb）框架？
- 建议：中文硬编码、设备本地时区；数字/时间格式固定为 ASCII/点号（实现 Java HALF_UP 语义并在契约中注明这一处是有意统一）；不引入 i18n 框架。

### Q7 [P1] 旧代码中未使用/半成品 API 的处置
- 位置：`ShizukuBridge.hardenStandby`（`ShizukuBridge.kt:88-92`，从未被调用）、`AapCtl.STEM_CONFIG`（`AapCtl.kt:19`，未解析未使用）、`Ringer.ringing`（`Ringer.kt:18`，UI 不读取）、README 宣称的 doze 白名单。
- 需确认：迁移时是**保留等价 API（即使无人调用）**、还是**不迁移**并记录在 PROGRESS.md？`hardenStandby` 是否要顺带接入待命流程（属于新增行为，需单独定义）？
- 建议：不迁移死代码（不暴露 `hardenStandby`/`STEM_CONFIG`/`Ringer.ringing`），在 PROGRESS.md 记录；不新增待命加固行为。

### Q8 [P1] `FieldMap.parse` 的宽松解析
- 位置：`HeadCodec.kt:19-22`。`s.split(",").mapNotNull { it.trim().toIntOrNull() }` 丢弃非法段，因此 `"1,,2,3,4,5"`、`"1,2,3,4,x,5"` 都会得到 5 个值并通过；`"+1"`、负数接受；Int 溢出段被丢弃。
- 需确认：保留该宽松行为（差分可测）还是改为严格 5 段都合法？另外注意 Dart 的 `int.tryParse` 无 32 位溢出限制，实现时需按 Int32 范围判断（与前导 `+/-`、空白规则对齐 Kotlin）。
- 建议：**原样保留**宽松解析与 Int32 语义。

### Q9 [P1] `HeadCodec.decode` 映射缺字段时的回退
- 位置：`HeadCodec.kt:53-58`。保存了 `FieldMap` 但帧里缺该字段时：`o1..o3` 回退到 `keys[0..2]`，`ax/ay` 回退到 `keys[3]/keys[4]`，再缺才 `0.0`。
- 需确认：这是有意的降级（保留），还是应当「缺映射字段 → 缺该轴为 0 / 整帧解码失败」？
- 建议：**原样保留**（映射只是优先提示，缺失时继续按位置兜底）。

### Q10 [P1] `HeadCodec.q` 舍入与 Fixed32 判定
- 位置：`HeadCodec.kt:31-47, 86-87`。`roundToInt` 对 .5 向 +∞ 取整（`-0.5→0`），Dart `round()` 是远离 0（`-0.5→-1`）；Fixed32 当 `Float.fromBits(v)` 有限且 `abs < 1e5f` 时取 Float，否则取**有符号 Int**（`abs == 100000` 走整数；NaN/Inf 走整数）。
- 需确认：按旧语义实现（q 用 `floor(x * 1000 + 0.5)` 且注意 Int32 饱和语义 `roundToInt => clamp 到 Int32`，Fixed32 阈值精确按 Float32 比较）？`q` 的输入已被 clamp 在 ±1e5，*1000 后 ±1e8 不会溢出 Int32，但 `1e5*1000 = 100000000` 在范围内。
- 建议：按 Kotlin 语义逐位实现并加差分用例（含负数进位、±100000、NaN 位型、负 fixed32 值）。

### Q11 [P1] `ProtoReader` 容错与溢出边界
- 位置：`Proto.kt:24-82`。遇截断/未知 wire type/field number 0 时**返回已解析的部分字段**（不报错）；varint 最多 10 字节，第 10 字节高位直接丢弃（不校验 ≤1），若第 10 字节仍有延续位则消耗后返回 null；`(key ushr 3).toInt()` 做 Long→Int32 截断，可能变负导致 `number <= 0` 提前停止。
- 需确认：全部原样保留（含「返回部分结果」语义）还是改为严格解析（遇错返回空/抛错）？
- 建议：**原样保留**并在契约/差分中覆盖这些畸形输入。

### Q12 [P1] `parseHead` 与 `parseHeadFields` 的不一致
- 位置：`Aap.kt:95-118`。两者都按起点 `6,8,10,12` 取第一个满足者；但 `parseHead` 要求 `fields.size>=3` **且** `HeadCodec.decode` 成功，`parseHeadFields` 只要原始 `fields.size>=3`（Bytes 字段也算、不解码、不看帧头/opcode）；`parseHead` 每次都通过 `loadMap()` 读持久化映射。
- 需确认：保持两者各自的成功条件，还是统一（例如 `parseHeadFields` 也应要求数值字段 ≥3 / 可解码）？
- 建议：**原样保留**（校准入口与实时解析的旧行为不同，直接固化契约）。

### Q13 [P1] `Aap.unhex` 宽松解析
- 位置：`Aap.kt:106-107`。按 `\s+` 切分，`toIntOrNull(16)?.toByte()`：`"100"→0x00`、`"-1"→0xFF`、`"0x1A"`/`"GG"` 丢弃；仅用于 `parseHeadFields`（输入来自内部 `hex()` 输出或诊断原文）。
- 需确认：保留宽松行为，还是严格校验（只接受 1–2 位十六进制）？
- 建议：**原样保留**（为了校准按钮对粘贴文本的容错）。

### Q14 [P1] `parseMeta` 的启发式与字符串语义
- 位置：`Aap.kt:206-227`。只认「≥4 个连续可打印 ASCII（0x20–0x7E）+ 紧跟 0x00」的首个起点；解析最多 5 个 NUL 分隔段，UTF-8 非法序列按 Java 替换为 U+FFFD；空段保留为 `""`；无终止符尾段也收录；不足 5 段补 null；中文等非 ASCII 开头字段不会被当作起点。
- 需确认：原样保留该启发式？Java 与 Dart 解码非法 UTF-8 时 U+FFFD 的个数可能不同（例如截断的多字节序列），是否以 Java 行为为基准逐例对齐（写进 fixture）？
- 建议：原样保留启发式；非法 UTF-8 以已采集的 Java 输出为黄金基准实现。

### Q15 [P1] `parseBattery` 边界与结果
- 位置：`Aap.kt:181-204`。条目需 5 字节（条件 `i+4 >= size` 时停止）；未知 part（非 04/02/08）跳过值但消耗 5 字节；同 part 后值覆盖前值（保留首次出现位置）；level clamp 0..100；charge 未知→UNKNOWN；count=0 或数据不足仍返回 `Batt(空/部分 map)`；`size<7` 返回 null。
- 需确认：原样保留？特别确认「同 part 合并覆盖」与「不足时返回部分结果」。
- 建议：**原样保留**。

### Q16 [P1] 控制 id、`0x39` 与 `KNOWN_OPS`
- 位置：`Aap.kt:121-130, 155-168`；`AapCtl.kt:19`。`0x39 (STEM_CONFIG)` 有常量但 `parseControl` 落到 `Other(0x0009, 整帧 hex)`，且不在 `KNOWN_OPS`；`KNOWN_OPS` 除真实 opcode 外还包含控制 id `0x0001, 0x000D, 0x000F, 0x001A, 0x0028, 0x002E`。
- 需确认：`0x39` 是尚未完成的功能还是废弃？`KNOWN_OPS` 原样保留（影响 `parseAll` 切包，不能随意改）还是有调整计划？
- 建议：二者均原样保留；不新增 0x39 解析。

### Q17 [P1] `Other` 的 hex 截断与日志格式
- 位置：`Aap.kt:86, 166`；`PodsService.kt:243, 262`。未知 opcode → `Other(op, hex(前 32 字节))`；未知 opcode 但帧头非法 → `Other(-1, hex(整帧))`；未知控制 id → `Other(0x0009, hex(整帧))`。日志 `"未识别包 op=0x%04X %s".format(opcode, hex)` 中 opcode=-1 时 Java 输出 `FFFFFFFF`（`0xFFFFFFFF`）；控制 id 日志 `values.joinToString()` 默认分隔符 `", "`，空列表为空串。
- 需确认：是否逐字符保留（含 `op=0xFFFFFFFF`）？还是把 -1 显示改为可读形式（会改变日志契约）？
- 建议：保留旧格式（包括 `%04X` 对 -1 的 32 位无符号输出），作为日志差分基准。

### Q18 [P1] `rename` 的截断与编码
- 位置：`Aap.kt:57-61`。UTF-8 字节截断到 200 字节（可能切断多字节字符）；帧 `04 00 04 00 1A 00 01 <len 低8位> 00 <bytes>`；长度 200 写成 `0xC8`；无 NUL 结尾；`PodsController.rename` 先 `trim()` 且空白不发送。
- 需确认：这是设备协议要求（含可能截断半个字符与 0xC8 长度字节）？还是需要按 UTF-8 字符边界截断/修正长度编码？
- 建议：**按字节原样保留**（不要擅自改协议帧），并在测试中固化 200 字节边界用例。

### Q19 [P1] 短帧与多余字节规则
- 位置：`Aap.kt:79-84, 155-179`。`0x000D/0x0028/0x002E` 只读 `b[7]`，后续字节忽略；`0x0009` 未知 id 保留整帧；`0x0063` 忽略第 14 字节后；`0x004B` 取 `b[9]` 不 clamp；`0x0006` 少于 8 字节返回 null；`0x0004` 少于 7 字节返回 null。
- 需确认：全部原样保留？
- 建议：原样保留。

### Q20 [P1] `parseAll` 切包启发式
- 位置：`Aap.kt:126-153`。只在 `start+1` 之后寻找 `04 00 04 00 + KNOWN_OPS` 作为下一包起点；payload 内碰巧出现该模式会被误切；开头无效段（≥6B）成为 `Other(-1)`；尾部 <6 字节并入上一包；总长 <6 返回空；解析某段返回 null 时静默丢弃该段。
- 需确认：保留该启发式（推荐，明确记录局限），还是希望改进切包算法（会改变 UART 粘包/误切场景的旧行为）？
- 建议：原样保留；把已知误切场景写入契约测试注明「旧行为如此」。

---

## C. 业务逻辑、平台与 UI（P2，M4–M13 前）

### Q21 [P2] `PodsController` 的乐观更新 / 拒绝 / clamp 不一致
- 位置：`PodsStore.kt:104-183`。
  - `setNoise`/`headTracking`：链路未连接时拒绝（写日志 `未发送…`），不更新状态；`setNoise` 发出后不改 `noise`（等耳机回包）；`rename` 空白/未连接静默忽略。
  - `setAdaptiveLevel`/`setConvAware`/`setEq`/`setClickHold`/`setHearingProtect`/`setPpeCap`/`setHrm`/`setAssist`：无论是否连接都立即更新本地状态；有 link 就发送（不在意 `isConnected`，只由 `send` 内部按 generation/closing 丢弃）。
  - `setAdaptiveLevel` 与 `setEq` 发送包内 clamp 0..100，但 state 写入**未 clamp 的原值**；`setPpeCap`/`setClickHold`/`setAssist` 同样状态不 clamp。
- 需确认：保留这套不一致，还是统一（如未连接一律不改状态 / 状态与发送值一致 clamp / setNoise 也乐观更新）？Q21 影响 M8 契约。
- 建议：**原样保留**（UI 的 enabled 门控已避免大部分误触；保留可保证状态/日志差分一致）。

### Q22 [P2] 降噪循环顺序与快捷磁贴
- 位置：`PodsStore.kt:114-119`；`NcTileService.kt:11-23`；`PodsService.kt:110`。顺序 `ANC → TRANSPARENCY → ADAPTIVE → OFF → ANC`；`noise==null`/未知 → ANC；磁贴点击后 400ms 刷新显示；通知栏只有 ANC/TRANS/ADAPTIVE 三个动作；磁贴 subtitle 已连接时 `noise?.label ?: "已连接"`，未连接 `"未连接"`。
- 需确认：循环包含 OFF 且顺序如此、磁贴 400ms 延迟，均保留？
- 建议：原样保留（磁贴刷新延迟是等耳机回包）。

### Q23 [P2] `headTracking(false)` 是否保留最近头部样本
- 位置：`PodsStore.kt:172-183`。开启时清空 `head` 与 `headUpdatedAtMs`；关闭时两者**保留**（只把 `headTracking` 置 false）。
- 需确认：保留现状，还是关闭时一并清空？
- 建议：原样保留。

### Q24 [P2] 断开与停止待命的字段清理
- 位置：`PodsService.kt:73-82, 93-109, 126-134`。
  - `ACTION_DISCONNECT`：清 `connected, connecting, status="已断开", headTracking, head, headUpdatedAtMs, battery={}, transport=NONE, transportDegraded`；保留 `ear/noise/meta/ble/deviceName/deviceAddress/各设置`；非待命时 `stopSelf()`。
  - `onClosed`：同上但 `status="已断开：$reason"`，不 stopSelf。
  - ACL 断开：清 `connected/connecting/headTracking/head/headUpdatedAtMs`，`status="待命：AirPods 连上手机后自动接管"`，**不清** `battery/transport`（与上面不同！），随后 `updateScan(); refreshNotif()`。
  - `ACTION_STOP_STANDBY`：只 `standby=false`、关 ACL、关链路、停 BLE、stopSelf；**不把 `connected` 等置 false**（状态残留）。
- 需确认：以上差异（尤其 ACL 断开不清 battery/transport、STOP_STANDBY 残留 connected）是保留还是修正为统一清理？
- 建议：除「STOP_STANDBY 残留」外原样保留；STOP_STANDBY 是否修正请示下（若修正，需在差分中标记为有意偏差——但差分要求通过，建议保留旧行为并在 PROGRESS 记录遗留 bug）。

### Q25 [P2] BLE 电量左右交换的不一致
- 位置：`PodsService.kt:350-356`（通知文案）vs `MainActivity.kt:302-310`（控制页 BLE 卡）。控制页在 `swapLeftRight` 时交换 BLE 左右；通知栏 BLE 兜底分支取 `ble.left/right` **不交换**（只有 AACP battery map 交换）。
- 需确认：保留该不一致，还是统一交换（会改变旧通知文案）？
- 建议：保留旧行为（标注为已知缺陷），除非你希望修正。

### Q26 [P2] 佩戴自动暂停/恢复
- 位置：`PodsService.kt:271-281`。`autoPause` 关闭直接忽略；`inEar = primary/secondary 中 IN_EAR 的个数`；`pauseOnAnyRemoval=true` 时 `inEar<2` 暂停，否则 `inEar==0` 暂停；仅当 `shouldPause && isMusicActive` 时发 PAUSE 并 `pausedByUs=true`；仅当 `!shouldPause && pausedByUs` 时发 PLAY 并清除；其它情况不动。
- 需确认：原样保留？（例如暂停后用户在手机上手动播放，再佩戴变化时 `pausedByUs` 仍为 true 会再次触发 PLAY。）
- 建议：原样保留。

### Q27 [P2] 对话压低音量公式
- 位置：`PodsService.kt:283-299`。`caDuck` 关闭忽略；level 1/2 且尚未压低时记录当前媒体音量 `cur`，设为 `max(1, (cur * 0.25).toInt())`；level 3 或 ≥8 恢复；0、4–7 忽略；断开/销毁时恢复。注意 `cur=0 → 1`（升高）、`cur=2 → 1`。
- 需确认：保留包含 `cur=0→1` 的精确公式，还是改为「仅当 `cur>0` 时压低且目标 ≥1」？
- 建议：原样保留精确公式（差分需要）。

### Q28 [P2] 手势算法参数与边界
- 位置：`Gestures.kt` 全文。包括：窗口 1500ms（`>1500` 移除）、冷却 2000ms、判定后清窗口、nod 先于 shake、跨轴抑制 `p2p(other) >= other.thr*0.7`（double 比较）、`reversals` 阈值 `max(1, thr/2)` 与分支顺序、录入 3000ms（结束那次样本先计入 min/max 且返回 null）、排除另一手势已用轴、平局取小轴、`bestP<4` 失败并记日志且保留旧 profile、新阈值 `max(2, bestP/2)`、持久化键 `g_<kind>_axis/thr`、`load` 缺 thr 默认 1 且不校验轴范围、`startLearn` 接受任意 kind（非 nod 按 shake 保存但 key 用原 kind）、`clear()` 不重置 learning/窗口/冷却。
- 需确认：全部原样保留，还是收紧 `kind ∈ {nod, shake}` / 让 `clear()` 同时取消录入？
- 建议：全部原样保留（含 quirks，写进契约测试）。

### Q29 [P2] 头部处理、手势来电联动与权限
- 位置：`PodsService.kt:302-343`。
  - 状态 `head/headUpdatedAtMs` 每 >60ms（严格）更新一次；手势每帧都喂；
  - 识别手势先写日志 `"识别到手势: …"`，再要求 `ringing && gestureCalls` 和 `ANSWER_PHONE_CALLS` 权限，执行接听/挂断（失败写日志 `"通话操作失败: …"`），**无论通话操作成功与否**都调 `headTracking(false)`；
  - `ringing` 仅由 API 31+ 的 `TelephonyCallback` 更新（minSdk 29 上 API 29/30 永不为 true）；`registerCallListener` 在 `onCreate` 与 `connect` 调用，先赋 `callCb` 再注册，注册失败后不再重试；
  - 通话状态任意变化且 `gestureCalls && connected && 已录入手势` 时调用 `headTracking(ringing)`（响铃开、非响铃关）。
- 需确认：全部按原样？API 29/30 是否也要支持来电接听（旧代码不支持，属新增）？
- 建议：原样保留；不为 API 29/30 新增。

### Q30 [P2] 系统级音效（Effects）细节
- 位置：`Effects.kt`。预设未知名直接忽略且不 save；`setBand` 越界也把 preset 改为「自定义」；状态内 `bands/bass/virt` 不 clamp（设备应用时才 clamp / `.toShort()`）；`setPreset` 用 `Math.log` 插值、`*100` 向 0 截断后 clamp；探测失败回退固定 5 频段 `[60,230,910,3600,14000]` 且 min/max 保持默认 ±1500；`fx_bands` 只在 `probe()` 时读；`attach` 三效果器全失败才置 `globalAttached=false`（仅 session 0）；session 0 计入 `sessions`；`setEnabled(true)` 自动尝试 `attach(0)`；`load()` 不恢复 bands。
- 需确认：行为细节全部保留；另确认「系统音效仍通过原生 Android AudioEffect 实现（Dart 只做状态/预设/持久化）」是否与 Q1 一致？若未来要考虑非 Android 平台，是否允许后端为 no-op？
- 建议：行为原样保留；原生 AudioEffect 经平台通道，Dart 核心可脱离设备测。

### Q31 [P2] BLE 广播解码细节
- 位置：`BleBattery.kt:48-68`。`handle` 仅校验 `size==27 && d[0]==0x07`（不校验 `d[1]==0x19`，该字节只在扫描过滤器里）；`rssi < -75` 忽略；去重 `now-old.seenAt < 4000 && old.rssi > rssi` 才忽略（相等会替换）；`lv(n)=n in 0..10 ? n*10 : null`；`flip=(((u(d[5])>>4)&0x02)==0)`；左右与充电位交换逻辑见契约。
- 需确认：纯解码函数是否也校验 `d[1]==0x19`（更严格），还是严格复刻 `handle` 的校验？`seenAt` 用注入时钟？
- 建议：严格复刻 `handle`（不额外校验 d[1]），时钟通过参数注入便于测试。

### Q32 [P2] 媒体播放位置与 `hasMedia`
- 位置：`MediaStore.kt:27-33`。`positionAt` 用 **Float32** 乘法 `(elapsed * speed).toLong()`（大 elapsed 有精度损失、向 0 截断），暂停返回 `positionMs`，clamp `[0, durationMs]`（duration≤0 时上界 `Long.MAX_VALUE`）；`hasMedia = title.isNotEmpty() || art != null`（仅 artist 不算，纯空白 title 算）。
- 需确认：保留精确 Float32 语义（Dart 用 `Float32List`/`float32` 模拟）还是改用 double（会改变大数值结果）？`hasMedia` 规则保留？
- 建议：保留 Float32 语义与 `hasMedia` 规则（差分覆盖大 elapsed、倍速、时长 0/负）。

### Q33 [P2] 媒体会话监听与封面取色
- 位置：`MediaListener.kt`。
  - 同一 session 重新 bind 只 `pushState` 不重推元数据；`metadata==null` 时保留旧 title/artist/duration；有元数据但无封面时清 `art=null, seed=null`；
  - 封面异步结果仅用 `sessionToken` 判断过期：**同一会话内连续两次元数据更新**若旧任务后完成，会覆盖新封面（竞态）；`onSessionDestroyed` 只 `clear()` store，不置空 controller/detach；
  - `toggle()` 在 `playbackState` 非 `STATE_PLAYING`（含 null）时发送 play；
  - 封面降采样不超过 320px（等比、向 0 取整、至少 1，仅当宽或高 >320 时缩放）；取色 `Palette.from(...).clearFilters().generate()` 选 `vibrantSwatch ?: dominantSwatch ?: mutedSwatch` 的 rgb；`seed = Color(rgb)`；
  - 封面/取色失败时 `seed=null`，主题回退默认蓝。
- 需确认：
  1. 同会话竞态是修复还是保持？`onSessionDestroyed` 是否应 detach？
  2. 取色方案：**(a)** 纯 Dart 精确移植 androidx Palette（工作量大，需 golden 验证）；**(b)** 原生 Android Palette 通道（行为最稳，但依赖 Q1 的 Kotlin 边界）；**(c)** 允许改为 Flutter 侧近似取色（主题色会与旧版不同）。另确认：`MediaMetadata` 的封面来源/候选键（ALBUM_ART→ART）与 `Palette` 行为是否需要逐像素等价？
- 建议：竞态与 destroy 处理保持旧行为并记录（若你选修复也可，但需明确告知属于有意偏差）；取色优先 **(b) 原生通道**（若接受 Q1 原生层），否则 (a)；不建议 (c)。

### Q34 [P2] 时间显示、时钟刷新与响铃状态
- 位置：`PodsStore.kt:94-97`；`MainActivity.kt:469-471`；`NowPlayingScreen.kt:63-75`；`MainActivity.kt:280-298`；`Ringer.kt`。
  - 日志 `HH:mm:ss` 本地时区 Locale.US，保留 300 条，UI 显示最后 80 条；HeadTab 更新时间 `HH:mm:ss` 本地 Locale；
  - 正在播放页时钟 `HH:mm`：`now` 仅在 `playing` 时每 500ms 更新；`remember(now/30000)` 使显示按 30 秒桶重算（最多滞后 0.5s）；暂停时时钟冻结（只在播放状态/位置变化时设一次）；
  - 响铃：每 900ms 播 700ms 提示音、12 秒自动停；UI 用局部 `ringing` 布尔，12 秒自动停后按钮仍显示「停止响铃」，再点一次才复位（调 `Ringer.stop()` 后变「响铃定位」）。
- 需确认：这些怪癖保留还是修正（例如时钟暂停也更新、Ringer 状态可观察并自动复位）？
- 建议：保留文字格式与 300/80 条规则；时钟与 Ringer 状态若修正需你明确同意（推荐保留旧行为，记入已知缺陷）。

### Q35 [P2] 交互细节与请求频率
- 位置：`MainActivity.kt:186-199, 315, 332-335, 420-428, 435-437, 458-460, 510-517`。
  - `LabeledSlider`/自适应滑杆：本地值 `remember(value)` 随状态变化重置，**松手（onValueChangeFinished）才下发**；
  - 系统 EQ band/bass/virt 滑杆：每次 `onValueChange` 立即下发并存盘（拖动高频）；
  - 耳机端 EQ 开关不受 `connected` 限制（未连接也调 `setEq` 改本地状态），其滑杆受 `connected` 限制；
  - 设备列表 `remember(ui.status)` 仅在状态文案变化时重查已配对设备；
  - 手势 `nod/shake` 用 `remember(ui.logs.size, ui.head)` 刷新（无响应式订阅，依赖其他状态变化触发重组）。
- 需确认：保留这些交互细节（含系统 EQ 滑杆实时下发），还是用 Flutter 惯用法调整（统一松手下发、响应式订阅）？
- 建议：协议/频率语义保留（避免行为偏差），但手势状态改为响应式通知属于内部实现且不改变可观察结果，可以做；系统 EQ 实时下发保留以免改变音效听感。

### Q36 [P2] 主题过渡的色彩空间与 Float 精度
- 位置：`ui/Palette.kt`、`ui/PodsTheme.kt`。`paletteFrom` 用 Kotlin **Float32** 做 HSL 换算；过渡 `rememberAnimatedSeed` 650ms、16ms 步进，使用 `androidx.compose.ui.graphics.lerp(Color, Color, t)`（Compose 1.7 疑似在 **Oklab** 空间插值，需以实际版本验证）；`PodsTheme` 将配色映射到 Material3 `darkColorScheme`。
- 需确认：是要求验证 Compose 1.7 `lerp` 实现并精确复刻（含 Oklab 转换与 Float 精度），还是允许视觉等价近似（在 sRGB 线性插值/Flutter `Color.lerp` 等）？seed 的 8-bit 颜色到 `paletteFrom` 的浮点色值是否需逐位对齐？
- 建议：`paletteFrom` 用 Float32 模拟做逐位对齐（工作量可控）；`lerp` 先查证 Compose 1.7 源码，若确为 Oklab 则在 Dart 实现 Oklab 线性插值（可差分纯数学部分，不需 Android 运行时）；UI 渲染层以视觉一致验收。

### Q37 [P2] Shizuku 判定、监听与能力缓存
- 位置：`ShizukuBridge.kt`、`PrivilegedBluetooth.kt`。
  - `state()` 顺序：异常→NO_SERVICE；`!pingBinder()`→NO_SERVICE；`isPreV11()`→READY；`checkSelfPermission()==GRANTED`→READY；否则 NOT_GRANTED；
  - `requestPermission` 每次添加监听器且不注销（同 code 重复请求可能多次回调）；
  - 缓存 `shizuku_l2cap`：-1 未知 / 0 不可用 / 1 可用；`markVerified→1`，`markUnverified→-1`（回退为未探测），`reset→-1`；`openL2cap` 在非 READY、缓存 0、proxy 失败时直接返回 null（不写缓存），遍历完所有候选（含候选为空）才写 0；`candidates` 的过滤与 `buildArgs` 规则见契约；`proxy` 反射 `IBluetooth$Stub.asInterface`。
- 需确认：原样保留？（Q7 已单独问死代码处置。）
- 建议：原样保留缓存与回调语义。

### Q38 [P2] 服务生命周期与连接编排细节
- 位置：`PodsService.kt`；`PodsApp.kt`；`AapLink.kt`。
  - `connect` 读取 `dev.name` 未捕获 `SecurityException`；缺 `addr` extra 或 adapter 为空都写 `status="蓝牙不可用"`；重试间隔 2500ms、次数 1 或 3、失败每次都记 `第 n/N 次连接失败`，全失败再记诊断文本；成功后 `rememberDevice(name, addr)`（name 可能为 fallback `"AirPods"`）；
  - AapLink 四策略顺序、8s 看门狗、握手 sleep 150/100ms、verify 2200ms（40ms 轮询）、未确认也返回 true 并设 `transport`；Shizuku 路径按 confirmed 写 1/-1；
  - `PodsApp` onDead 时 `transportDegraded = connected && transport==SHIZUKU` 且无条件写日志；onAlive 只更新 `shizuku` 标签，**不重置 `transportDegraded`**；服务 `onCreate` 重新读取 `shizuku` 标签；
  - `onDestroy` 清 `PodsController.link=null`、反注册效果器/来电回调/ACL/BLE。
- 需确认：核心编排与日志文案保留；`transportDegraded` 不自动恢复、`dev.name` 未捕获异常这类明显缺陷是否修复（修复会与旧差分产生偏差，需记为有意变更）？
- 建议：编排与文案原样保留；`transportDegraded` 在 Shizuku 重新可用时是否清零、`dev.name` 加 try/catch 这两处建议列为「待你批准的有意修正」，未批准则原样保留并加保护性测试说明。

### Q39 [P2] 文案与格式化是否逐字符一致
- 位置：全项目。中文文案、全角空格（`　`）、`·`、`——`、`「」`、`⚠`、`✓`/`✗`/`△`；枚举英文名显示（`佩戴：IN_EAR / OUT`）；`%.1f`/`%+.1f`/`%.2f` 的 Java HALF_UP 舍入与 `-0.00`（如 `-1 / 1000f` 格式化为 `-0.00`）；`%02X` 按 Byte 8 位无符号；`%04X` 对负 Int 按 32 位无符号；`${v.toInt()}` 向 0 截断。
- 需确认：是否要求所有 UI 文案、日志、通知、诊断报告、格式化输出**逐字符一致**？若要求，Dart 侧需实现 Java `Formatter` 的 `%.2f`/`%+.1f` 等半进位与负零行为（可通过 fixture 对齐），并固定 Locale（见 Q6）。
- 建议：**逐字符一致**（作为差分与 widget 测试的基线），Locale 固定见 Q6。

---

## 回复模板（可选）

```
Q1: 
Q2: 
Q3: 
Q4: 
Q5: 
Q6–Q39: 全部按建议 / 全部按旧行为保留，除：Q__ = …, Q__ = …
```
