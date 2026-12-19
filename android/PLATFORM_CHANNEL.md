# Android 原生平台通道契约（Flutter ↔ Kotlin）

> 范围：`android/app/src/main/**`（Flutter Android 宿主）。Dart 侧拥有协议、业务状态、持久化语义与全部 UI；原生只封装 Android 系统 API。
> 实现入口：`app.podsbridge.platform.PodsBridgeHost`（由 `MainActivity.configureFlutterEngine` 挂载）。
> **本机无 Android SDK / kotlinc，以下代码尚未实际编译；真机/CI 构建后请按「验证清单」复核。**

## 1. 通道与线程模型

| 项 | 值 |
|---|---|
| MethodChannel | `app.podsbridge/platform` |
| EventChannel | `app.podsbridge/events` |
| Codec | `StandardMethodCodec`（Dart `MethodChannel` / `EventChannel` 默认） |
| Method 调用线程 | 主线程；阻塞操作（L2CAP、反射探测、Shizuku shell、蓝牙列表、自检）在后台线程执行，结果统一 post 回主线程 |
| Event 发送线程 | 所有 `EventSink.success` 都在主线程调用 |
| 事件缓冲 | 无 EventSink（引擎未挂载或 Dart 未 `listen`）时进入容量 256 的 FIFO 队列（满则丢最旧），下次 `onListen` 按序补发 |
| 字节表示 | 统一为 `List<int>`，每个元素 0..255（unsigned）；**不是** `Uint8List` |
| 引擎重建 | `detach` 清空 sink / 通道 handler；`Prefs`、Effects 广播、Shizuku binder 监听为进程级单例，跨引擎保留；事件队列保留 |

`MainActivity` 只在 `configureFlutterEngine` 调用 `PodsBridgeHost.attach(this, flutterEngine)`，在 `cleanUpFlutterEngine` 调用 `PodsBridgeHost.detach(flutterEngine)`，并转发 `onRequestPermissionsResult`。

## 2. 事件列表（native → Dart）

每个事件都是 JSON map，顶层包含 `"type"`。除特别说明外，数值为 Dart `int`（Kotlin `Int`/`Long` 由 StandardMethodCodec 编码），比例/浮点为 `double`，可空字段可能为 `null`。

| type | payload | 语义 |
|---|---|---|
| `nativeLog` | `{message: String}` | 原生日志（AapLink 策略/错误、探测失败、设置/服务失败等），与 logcat tag `PodsBridge` 同步 |
| `linkEvent` | `{bytes: List<int>}` | L2CAP 读线程收到的**原始字节块**（未做 AAP 解析；解析归 Dart） |
| `linkClosed` | `{reason: String}` | 对端关闭（`"对端关闭了连接"`）或读取异常（`"读取中断: ..."`）；主动 `linkClose` 不触发 |
| `linkConnection` | `{connected: bool, transport: "NONE"\|"SHIZUKU"\|"REFLECTION", verified: bool}` | 每次 `linkConnect` 结束、链路被动关闭、或主动 `linkClose` 后广播 |
| `fxSessions` | `{sessions: int, globalAttached: bool?}` | 音效会话链数量变化 / session 0 挂载结果（初始 `globalAttached=null`） |
| `bleResult` | `{data: List<int>, rssi: int, address: String?, name: String?, seenAtMs: int}` | BLE 扫描命中厂商数据 `0x004C`；`data` 为**原始**厂商数据（长度/首字节/rssi/去重均由 Dart 判断） |
| `bleScanFailed` | `{code: int}` | Android `ScanCallback.onScanFailed(errorCode)` |
| `mediaListenerConnected` | `{connected: bool}` | 通知使用权服务连接/断开/销毁 |
| `mediaMetadata` | `{title: String, artist: String, durationMs: int, source: String, artPngBytes: List<int>?, seedArgb: int?, sessionToken: int}` | 元数据/封面；无封面时仍发送，`artPngBytes` 与 `seedArgb` 为 `null` |
| `mediaState` | `{playing: bool, positionMs: int, updatedAtMs: int, speed: double}` | 播放状态（`positionMs>=0`，`speed>0` 否则 1.0） |
| `mediaCleared` | `{}` | 会话销毁 / 无活动会话 / 监听断开或销毁 / 无可用控制器 |
| `audioQuality` | 同 `audioGetAudioQuality` 返回 map | A2DP 编码配置广播 / 音频输出设备变化 / 初始编码查询成功时推送；Dart 收到后重新查询并刷新音质卡片 |
| `shizukuState` | `{state: "NO_SERVICE"\|"NOT_GRANTED"\|"READY", label: String}` | Shizuku 状态或 binder alive/dead |
| `callState` | `{ringing: bool}` | Telephony 来电状态变化 |
| `notificationAction` | `{modeCode: int}` | 通知按钮点击（1..4，对应 OFF/ANC/TRANSPARENCY/ADAPTIVE；通知只生成 2/3/4） |
| `tileClick` | `{}` | QS 磁贴点击（仅当 EventSink 已挂载时发送；否则写入 pending 标志） |
| `permissionResult` | `{names: List<String>, granted: Map<String, bool>}` | 运行时权限请求结果（重新按 `checkSelfPermission` 计算） |
| `standbyEvent` | `{kind: "aclConnected"\|"aclDisconnected", address: String, name: String?}` | 待命模式 ACL 广播（仅当地址等于 prefs `addr`） |

补充：

- `mediaMetadata.seedArgb` 为 **unsigned 32-bit ARGB**（`0xFFRRGGBB`，作为 Dart int 如 `4283215696`），来源为 `Palette.from(small).clearFilters().generate()` 的 `vibrantSwatch ?: dominantSwatch ?: mutedSwatch`；无封面或取色失败为 `null`。
- `mediaMetadata.sessionToken` 是原生自增 Int（非 `MediaSession.Token` 原始对象）；切换控制器时递增，Dart 可用它丢弃过期的异步封面结果；原生在取色完成前也会再校验 token。
- 取色与 PNG 编码在后台单线程执行；PNG 降采样规则同 legacy：任一边 > 320 时按 `320 / max(w,h)` 等比缩放，宽高 `toInt()` 后至少 1。
- `mediaMetadata` 只在元数据到达时发送；元数据为 null 时保留旧值、不发事件（与 legacy 一致）。Dart 收到 `mediaCleared` 时清空。
- 事件队列满时丢最旧；高频事件（`linkEvent`/`bleResult`）在长时间无引擎时可能丢早期数据，但不会阻塞系统回调。

## 3. Method 列表（Dart → native）

参数从 `MethodCall.argument` 读取；Dart `int` 在 Kotlin 侧统一按 `Number` 处理（兼容 Int/Long）。未列出的方法返回 `notImplemented`。

### 3.1 存储

| method | args | return |
|---|---|---|
| `prefsGetAll` | `{}` | `{values: Map<String, bool\|int\|string>}` |
| `prefsPut` | `{key: String, kind: "bool"\|"int"\|"string", value: bool\|int\|string}` | `null`；参数非法时 `error(BAD_ARGS)` |

- 共享同一 `SharedPreferences` 文件 `podsbridge`（`MODE_PRIVATE`），键名与 legacy 完全一致；写入用 `apply()`（异步落盘）。
- `prefsGetAll` 按键名排序；非 bool/int/string 的历史值做安全转换（Long 在 Int 范围转 int，否则字符串；其他 `toString()`）。
- `Prefs.bool/int/str` 读取出错时返回默认值（legacy 遇类型错会抛异常，这里为健壮性兜底）。

### 3.2 设备与权限

| method | args | return |
|---|---|---|
| `deviceInfo` | `{}` | `{manufacturer, model, androidRelease, sdkInt, securityPatch, display, isHyperOs, hyperOsVersion: String?, isXiaomi, isMiui, miuiVersion: String?, brand}` |
| `permissionsCheck` | `{names: List<String>}` | `{granted: Map<String, bool>}` |
| `permissionsRequest` | `{names: List<String>}` | `null`；异步广播 `permissionResult` |
| `bondedDevices` | `{}` | `{devices: List<{name: String, address: String, bonded: bool}>}` |
| `hyperOsStatus` | `{}` | `{isHyperOs, isXiaomi, ignoringBatteryOptimizations, autostartIntentAvailable, hyperOsVersion, miuiVersion}` |

- `deviceInfo`：`isHyperOs` 通过 `ro.mi.os.version.name` / `ro.mi.os.version.code` / `ro.mi.os.version.incremental` 判断（反射 `android.os.SystemProperties`，首次尝试用 `HiddenApiBypass` 豁免 `Landroid/os/SystemProperties;`）；`isXiaomi` 基于 `Build.MANUFACTURER`/`BRAND`（xiaomi/redmi/poco）或 MIUI/HyperOS 属性。
- `permissionsRequest`：需已挂载 Activity；调用 `Activity.requestPermissions(names, 4101)`，`MainActivity.onRequestPermissionsResult` 转发后重新检查权限并广播 `permissionResult`。方法立即返回 `null`；无 Activity 时 `error(NO_ACTIVITY)`；同一时间只跟踪一个请求。API < 31 会过滤掉尚未定义的 `BLUETOOTH_CONNECT`/`BLUETOOTH_SCAN`，API < 33 会过滤 `POST_NOTIFICATIONS`；若过滤后为空则立即按当前状态广播 `permissionResult`。
- 权限判定兼容：API < 31 时 `BLUETOOTH_CONNECT/SCAN` 映射到安装期 `BLUETOOTH`；API < 33 时 `POST_NOTIFICATIONS` 映射到 `NotificationManager.areNotificationsEnabled()`。
- `bondedDevices`：后台线程；名称缺省 `"未知设备"`；`name.contains("AirPods", true)` 降序的**稳定**排序（Kotlin `sortedByDescending` 稳定，保持原顺序）；`SecurityException` 或其它异常返回空列表。
- Android 10/11（API 29/30）兼容：Manifest 额外声明 `BLUETOOTH`/`BLUETOOTH_ADMIN`（`maxSdkVersion=30`）。

### 3.3 AAP L2CAP 链路

| method | args | return |
|---|---|---|
| `linkConnect` | `{address: String, attempts: int=1}` | `{ok: bool, transport: "NONE"\|"SHIZUKU"\|"REFLECTION", verified: bool, error?: String}` |
| `linkSend` | `{bytes: List<int>}` | `null` |
| `linkClose` | `{}` | `null` |
| `linkIsConnected` | `{}` | `bool` |
| `linkDiagnostics` | `{address?: String}` | `{text: String}` |
| `linkProbe` | `{}` | `{text: String}` |

- `transport` 取值：`"NONE"` / `"SHIZUKU"` / `"REFLECTION"`；`"BLE"` 保留给 Dart 侧的 BLE 电量兜底状态，原生链路不会返回。
- 策略顺序、日志文本、超时与 legacy `AapLink.kt` 一致：
  1. `"Shizuku 特权通道（shell 身份建 L2CAP）"` → `PrivilegedBluetooth.openL2cap(device, 0x1001)` → `SHIZUKU`
  2. `"隐藏构造器 L2CAP 加密（Android 16 MITM）"` → 8 参构造器 `(device, 3, true, true, 0x1001, null, true, false)` → `REFLECTION`
  3. `"隐藏构造器 L2CAP 加密"` → 6 参构造器 `(device, 3, true, true, 0x1001, null)` → `REFLECTION`
  4. `"隐藏构造器 L2CAP 不加密"` → 6 参构造器 `(device, 3, false, false, 0x1001, null)` → `REFLECTION`
  每种策略 8 秒看门狗（超时日志 `"  超过 8 秒无响应，中止本次尝试"` 并关闭当前 socket）。
- 握手发送：`HANDSHAKE` → sleep 150ms → `ENABLE_FEATURES` → sleep 100ms → `REQUEST_NOTIFICATIONS`（字节见 `AapBytes.kt`，与 legacy 一致）。
- 确认窗口 2200ms，每 40ms 轮询。**与 legacy 的差异**：原生不再解析 AAP，因此首次收到任意非空字节即视为回包；`verified` 含义为「2.2s 内收到过字节」。建链成功但未确认仍返回 `ok=true, verified=false`（与 legacy 返回 true 一致）。
- 重试循环在原生内：`for (n in 1..attempts)`，第 2 次起前 sleep 2500ms；失败每轮日志 `第 n/attempts 次连接失败`；全部失败后日志 `—— 设备与接口诊断 ——` + 诊断文本，返回 `error="AACP 连接失败"`。`attempts <= 0` 时循环不执行，按失败处理（与 legacy `1..attempts` 一致）。
- 有效地址解析失败：日志 `无效地址: ...`，返回 `error="无效地址: ..."`；蓝牙适配器不可用/地址为空：`error="蓝牙不可用"`；正在连接中：`error="正在连接中"`；已连接：直接返回当前 `{ok:true, transport, verified}`。
- 成功时写 prefs `addr` 与 `name`（`device.name ?: "AirPods"`，与 legacy `rememberDevice` 对应）；写入失败忽略。
- 主动 `linkClose` 递增 generation、关闭 socket，并广播 `linkConnection{connected:false, transport:"NONE", verified:false}`；不触发 `linkClosed`。
- `linkSend` 在线程安全单线程队列写并 flush；未连接时静默忽略（与 legacy `out?.write` 一致）；写失败日志 `发送失败: ...`。
- `linkDiagnostics` 文本格式同 legacy：`设备：name / address`、`已配对：bool`、`传输：经典蓝牙 BR/EDR L2CAP，PSM 0x1001`，再拼接 `probe()`；省略地址时使用 prefs `addr`，仍无则输出 `设备：未知 / 未选择` + `已配对：false` + probe。`address` 无效时不崩溃，使用占位头 + probe。
- `linkProbe` 输出 `== BluetoothSocket 构造器 ==`、`== BluetoothSocket TYPE_* ==`、`== BluetoothDevice 中含 l2cap 的方法 ==`、`== Shizuku ==`（状态/特权通道标签/`PrivilegedBluetooth.probe()`），各段异常写 `失败: ...`。
- Shizuku L2CAP 能力缓存键 `shizuku_l2cap`（-1 未知 / 0 不可用 / 1 可用），成功后确认才写 1，未回包写回 -1，遍历失败写 0；`PrivilegedBluetooth` 其余逻辑（`proxy`、`candidates`、`buildArgs`、7 参 `ParcelFileDescriptor` 包装）逐语义移植。

### 3.4 自检与 Shizuku

| method | args | return |
|---|---|---|
| `selfCheck` | `{}` | `{hiddenApi: bool, ctor6: bool, ctor8: bool, l2capMethod: bool, summary: String}` |
| `shizukuState` | `{}` | `{state: String, label: String}` |
| `shizukuRequestPermission` | `{requestCode: int=1001}` | `bool`（Future，授权结果到达后返回）；错误码 `TIMEOUT` / `CANCELLED` / `REQUEST_FAILED` |
| `shizukuGrantRuntime` | `{perms: List<String>}` | `{failed: List<String>, stillMissing: List<String>}` |
| `shizukuResetCapability` | `{}` | `null` |
| `privilegedProbe` | `{}` | `{text: String}` |
| `shizukuHardening` | `{}` | `{output: String}` |
| `shizukuWatch` | `{}` | `null` |

- `selfCheck`：后台执行；`summary` 格式严格同 legacy：`"HiddenApiBypass ✓ · 6 参构造器 ✓ · 8 参构造器 ✓ · createL2capChannel ✓"`（失败为 `✗`）。
- `shizukuState`：每次实时询问（不缓存）；`state` 为枚举名，`label` 为中文标签：`NO_SERVICE="未安装或未运行"`、`NOT_GRANTED="已连接，未授权"`、`READY="已授权"`。
- `shizukuRequestPermission`：READY 立即返回 `true`，NO_SERVICE 立即返回 `false`；否则注册一次性 `OnRequestPermissionResultListener`，收到同 code 结果后注销监听、广播 `shizukuState` 并返回 `grant == PERMISSION_GRANTED`。超时 120s → `error(TIMEOUT)`；新请求覆盖旧请求 → 旧请求 `error(CANCELLED)`；`Shizuku.requestPermission` 抛错 → `error(REQUEST_FAILED)`。注：完成或失败后会移除监听（legacy 为不注销；这里做一次性清理避免泄漏）。
- `shizukuGrantRuntime`：后台逐条执行 `Shizuku.exec("pm grant <pkg> <perm> 2>&1")`（反射 `Shizuku.newProcess`，8s 等待，输出 trim；失败返回 `ERR ...`）；输出含 `Error`/`Exception`/`not a changeable`（忽略大小写）记入 `failed`；随后用 `checkSelfPermission` 回查得到 `stillMissing`（保持输入顺序）；完成后广播 `shizukuState`。
- `shizukuHardening`：执行 legacy `hardenStandby` 的 3 条 shell 命令并 `trim()` 返回 `{output}`：
  `dumpsys deviceidle whitelist +<pkg> 2>&1`、`cmd appops set <pkg> RUN_IN_BACKGROUND allow 2>&1`、`cmd appops set <pkg> RUN_ANY_IN_BACKGROUND allow 2>&1`。
  （说明：legacy 中该函数是死代码，Q7 曾决定不迁移；按本次 Flutter 平台层需求显式暴露，由 Dart 决定何时调用。）
- `shizukuWatch`：幂等注册 binder received/dead 监听；alive → 广播当前 `shizukuState`，dead → 广播 `{state:"NO_SERVICE", label:"未安装或未运行"}`；同时立即广播一次当前状态。宿主 `attach` 时自动注册一次（对应 legacy `PodsApp.onCreate`）。
- privileged 探测/缓存/标签：`"可用（已验证）"` / `"不可用（已回退）"` / `"未探测"`；`shizukuResetCapability` 将缓存重置为 -1；`privilegedProbe` 文本同 legacy（未就绪 `"Shizuku 未就绪"`、无 proxy `"取不到 bluetooth_manager"`、无方法 `"IBluetooth 无 l2cap 方法（本机版本未开放）"`、异常 `探测失败：...`）。

### 3.5 系统音效与响铃

| method | args | return |
|---|---|---|
| `fxProbe` | `{}` | `{ok: bool, freqsHz: List<int>, minMb: int, maxMb: int, error?: String}` |
| `fxApply` | `{enabled: bool, bands: List<int>, minMb: int, maxMb: int, bass: int, virt: int}` | `{sessions: int, globalAttached: bool?}` |
| `ringerStart` | `{seconds: int=12}` | `null` |
| `ringerStop` | `{}` | `null` |

- `fxProbe`：读取设备 Equalizer 规格（`centerFreq/1000` 整数除法；`bandLevelRange`）。若 session 0 已有链则直接读取该 Equalizer，避免新建 `Equalizer(0,0)` 抢占控制权；否则创建并 `release`。失败时日志 `均衡器探测失败: ...`，返回 `ok=false, freqsHz=[], minMb=-1500, maxMb=1500, error=...`（回退频点 `[60,230,910,3600,14000]` 由 Dart 处理）。
- `fxApply`：保存最近配置并应用到所有链；`enabled && !chains.containsKey(0)` 时尝试 `attach(0)`；随后 `applyTo` 全部会话；返回并广播 `fxSessions`。`minMb > maxMb` 时内部交换，防止 `coerceIn` 抛异常。
- 会话管理：在 application context 注册 `ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION` / `ACTION_CLOSE_...`（exported，API 33+ 使用 `Context.RECEIVER_EXPORTED`，与 legacy 一致）；`EXTRA_AUDIO_SESSION < 0` 忽略；OPEN → `attach(session)`，其它 → `release(session)`。
- `attach(session)`：已存在直接返回；分别 `runCatching` 创建 `Equalizer(0, session)` / `BassBoost(0, session)` / `Virtualizer(0, session)`；三者全失败时：`session == 0` 设 `globalAttached=false` 并广播 `fxSessions`，其它 session 静默跳过；否则入链，`session == 0` 设 `globalAttached=true`，`applyTo(session)`，广播 `fxSessions`。
- `release(session)`：移除并逐个 `release`（异常吞掉），广播 `fxSessions`。
- `applyTo`：`eq.setEnabled(enabled)`；对 `i < min(eq.numberOfBands, bands.size)` 写 `bands[i].coerceIn(minMb,maxMb).toShort()`；`bass`/`virt`：若 `strengthSupported` 则 `setStrength(value.toShort())`（不 clamp，同 legacy），`setEnabled(enabled && value > 0)`；各效果器异常吞掉。
- `globalAttached` 生命周期同 legacy：仅在 `attach(0)` 时改写，`release(0)` 不回退；初始 `null`。
- `ringerStart`：先 `stop()`；`ToneGenerator(STREAM_MUSIC, 100)` 失败直接返回；每 900ms 播放一次 `TONE_CDMA_ALERT_CALL_GUARD` 700ms（立即开始）；`seconds` 秒后自动 `stop()`。`ringerStop` 立即停止并释放。不暴露 legacy 只写不读的 `ringing` 字段。

### 3.6 BLE 扫描

| method | args | return |
|---|---|---|
| `bleStart` | `{}` | `null` |
| `bleStop` | `{}` | `null` |

- 已在扫描时 `bleStart` 忽略；停止后 `bleStop` 忽略。
- 过滤器严格同 legacy：公司 ID `0x004C`，数据前缀 `[0x07, 0x19]`，掩码 `[0xFF, 0xFF]`，`SCAN_MODE_LOW_POWER`。
- `onScanResult`：仅要求 `scanRecord.getManufacturerSpecificData(0x004C)` 非空即广播 `bleResult`；**不**检查长度、`d[0]`、`d[1]`、rssi 或做去重（全部由 Dart core 负责）。
- `onScanFailed`：日志 `BLE 扫描失败: code` + 广播 `bleScanFailed{code}`。
- 启动失败：日志 `BLE 扫描无法启动: ...` 并清空回调（不广播 `bleScanFailed`，同 legacy 只有日志）。

### 3.7 媒体、媒体键、音量、通话

| method | args | return |
|---|---|---|
| `mediaToggle` | `{}` | `null` |
| `mediaNext` | `{}` | `null` |
| `mediaPrev` | `{}` | `null` |
| `audioDispatchMediaKey` | `{key?: "pause"\|"play"\|"next"\|"prev"\|"toggle"\|"stop", keyCode?: int}` | `bool` |
| `audioIsMusicActive` | `{}` | `bool` |
| `audioGetMusicVolume` | `{}` | `int`（`STREAM_MUSIC` 当前音量档位） |
| `audioGetMusicVolumeMax` | `{}` | `int`（`STREAM_MUSIC` 最大档位，读取失败回退 15） |
| `audioGetMusicVolumeInfo` | `{}` | `{ok: bool, volume: int, min: int, max: int, fixed: bool}`（`STREAM_MUSIC` 当前/最小/最大档位与固定音量，失败 `ok=false`） |
| `audioGetAudioQuality` | `{}` | `{ok: bool, codec?: String, sampleRateHz?: int, bitsPerSample?: int, channelCount?: int, outputType?: String, outputName?: String, source?: "bluetooth_codec", reason?: String}`（缺省字段不出现；失败 `ok=false` + `reason`） |
| `setAppIcon` | `{variant: "default"\|"glass"\|"wave"\|"pods"}` | `bool`（切换 launcher activity-alias 启用状态） |
| `audioSetMusicVolume` | `{volume: int}` | `null`（clamp 到 min..max，同 legacy 语义的安全兜底） |
| `callAccept` | `{}` | `bool` |
| `callEnd` | `{}` | `bool` |
| `telephonyStart` | `{}` | `bool`（是否已注册/可用） |
| `telephonyStop` | `{}` | `bool` |

- `audioGetAudioQuality`：由 `AudioQualityController` 提供最佳努力快照。输出路由来自 `AudioManager.getAudioDevicesForAttributes`（API 33+，媒体属性）或 `getDevices(GET_DEVICES_OUTPUTS)` 推断（API 29–32，不保证是活动路由）；`outputType` 取 `bluetooth_a2dp`/`bluetooth_sco`/`bluetooth_le`/`wired`/`usb`/`speaker`/`unknown`，`outputName` 优先 `AudioDeviceInfo.productName`，仅在地址匹配时回退 `Prefs` 的 `name`。蓝牙编码参数（`codec` = SBC/AAC/aptX/aptX HD/LDAC/LC3/Opus，`sampleRateHz`，`bitsPerSample`，`channelCount`）仅来自 A2DP 编码配置：主路径动态注册 `android.bluetooth.a2dp.profile.action.CODEC_CONFIG_CHANGED`（API 33+ `RECEIVER_EXPORTED`，extra `android.bluetooth.extra.CODEC_STATUS`），冷启动时做一次限频（4s 冷却、1.5s 超时）的 `BluetoothA2dp.getCodecStatus` 反射查询（Android 16/17 或隐藏 API 受限时静默失败）。掩码多 bit/非法时不猜测；普通 App 无法读取实时码率或 LE Audio 编码详情，因此不返回 `bitrateKbps`；`source` 仅在读到编码字段时为 `"bluetooth_codec"`。失败/缺失时保留路由并用 `reason` 解释（缺蓝牙权限、LE Audio 限制、未取得 A2DP 编码状态等）。
- `mediaToggle`：当前控制器播放中 → `pause()`，否则 `play()`；无控制器时忽略；异常吞掉。`mediaNext/Prev` 同理。
- `audioDispatchMediaKey`：`keyCode` 优先于 `key`；未知/无效返回 `false`；成功派发 `ACTION_DOWN` 后 `ACTION_UP`；失败日志 `媒体键派发失败: ...`。
- 通话：`callAccept`/`callEnd` 先检查 `ANSWER_PHONE_CALLS`，缺权限或异常日志 `通话操作失败: ...` 并返回 `false`；`TelecomManager.acceptRingingCall()` / `endCall()`（`endCall` 为 legacy 兼容调用，API 31+ 已废弃但仍可用）。
- `telephonyStart`：SDK < 31 返回 `false`；已有回调返回 `true`；无 `READ_PHONE_STATE` 返回 `false`；使用 `TelephonyCallback` + `TelephonyCallback.CallStateListener` 在主线程执行器注册；每次回调广播 `callState {ringing: state == CALL_STATE_RINGING}`；注册失败日志 `来电监听失败: ...` 并返回 `false`。`telephonyStop` 反注册并返回是否成功。
- 通知使用权服务 `MediaListenerService`（`NotificationListenerService`，Manifest exported + `BIND_NOTIFICATION_LISTENER_SERVICE`）：
  - 连接/断开/销毁发 `mediaListenerConnected`；`onActiveSessionsChanged` 优先第一条 `STATE_PLAYING`，否则第一条；无控制器则 detach + `mediaCleared`；同一 `sessionToken` 只 `pushState`；否则 detach → 绑定 → 分配新 `sessionToken` → `pushMeta` → `pushState`。
  - 元数据回退：`title = TITLE ?: DISPLAY_TITLE ?: ""`；`artist = ARTIST ?: ALBUM_ARTIST ?: ""`；`duration = getLong(DURATION)`；`art = ALBUM_ART ?: ART`；`source = packageName`。
  - 无封面时立即发 `mediaMetadata`（`artPngBytes=null, seedArgb=null`）；有封面时后台降采样 + Palette 取色 + PNG，完成后校验 controller token、sessionId 与元数据代次（`metadataGeneration`，每次 `pushMeta`/`mediaCleared` 递增），任一变化都丢弃旧结果。
  - 使用 `androidx.palette:palette-ktx:1.0.0`。

### 3.8 通知、前台服务、待命、开机

| method | args | return |
|---|---|---|
| `notifUpdate` | `{title: String?, text: String?, showActions: bool=false, transportLabel?: String, degraded?: bool}` | `null` |
| `serviceStartForeground` | `{}` | `{ok: bool, error?: String}` |
| `serviceStopForeground` | `{}` | `{ok: bool, error?: String}` |
| `serviceStartStandby` | `{}` | `{ok: bool, error?: String, standby?: true, address?: String, systemConnected?: bool}` |
| `serviceStopStandby` | `{}` | `{ok: bool, error?: String}` |

- 通知渠道：id `pods_status`，名称 `AirPods 状态`，`IMPORTANCE_LOW`；通知 id `1`；小图标 `@drawable/ic_pods`；`ongoing`、`onlyAlertOnce`；点击打开 `MainActivity`（`FLAG_IMMUTABLE | FLAG_UPDATE_CURRENT`）。
- `notifUpdate` **只渲染 Dart 传入的 `title`/`text`**（`title` 为空回退 `"PodsBridge"`）；`showActions=true` 时追加 3 个按钮：降噪(2)/通透(3)/自适应(4)，`PendingIntent.getService` 指向 `PodsNativeService`（action `app.podsbridge.MODE`，extra `mode`）。`transportLabel`/`degraded` 仅为协议兼容保留，不参与文案拼装（文案由 Dart 拼好）。
- 通知更新用 `NotificationManager.notify(1, ...)`，不改前台服务状态；如需常驻前台服务请配合 `serviceStartForeground`。
- `serviceStartForeground` / `serviceStartStandby`：
  - 前置检查 `BLUETOOTH_CONNECT`（缺权限直接返回 `{ok:false, error:"缺少 BLUETOOTH_CONNECT 权限"}`，不抛异常）；调用 `startForegroundService`，捕获所有 `Throwable`（含 Android 12+ `ForegroundServiceStartNotAllowedException`、SecurityException）并日志 `前台服务启动失败: <Class>: <msg>`，返回 `{ok:false, error}`。
  - 服务 `onStartCommand` 内 `startForeground(1, notif, FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)`，同样 try/catch（Android 14+ 缺前置权限会抛 SecurityException）。
  - `serviceStartStandby` 额外在返回中给出 prefs `addr` 与 `systemConnected`（`AudioManager.getDevices(GET_DEVICES_OUTPUTS)` 存在 `TYPE_BLUETOOTH_A2DP` 且地址忽略大小写相等），便于 Dart 决定是否立即 `linkConnect`；**原生不自行连接**。
- 待命：
  - prefs 键 `standby`（bool）。`serviceStartStandby` 启动服务后服务写 `standby=true` 并注册 ACL listener（`ACTION_ACL_CONNECTED`/`ACTION_ACL_DISCONNECTED`，`RECEIVER_NOT_EXPORTED`）；`ACTION_STANDBY` 失败时回滚 `standby=false`。
  - ACL 广播仅当 `Prefs.str("addr")` 非空且设备地址忽略大小写相等时处理，广播 `standbyEvent{kind, address, name?}`。
  - `serviceStopStandby` 由宿主先将 `standby=false`，若服务在运行则发送 `STOP_STANDBY`（反注册 ACL）；`foregroundRequested=false` 时 `stopForeground(REMOVE)+stopSelf`。
  - `serviceStopForeground` 发送 `STOP_FOREGROUND`；若 `standby` 仍为 true，服务保持前台运行（待命需要前台保活），仅清除前台请求标志；要彻底停止请先 `serviceStopStandby`。
  - `serviceStopStandby` 只维护 prefs/ACL/前台服务，不会关闭 AAP 链路、BLE 扫描或音效链；Dart 应按需同步调用 `linkClose` / `bleStop` / `fxApply(enabled=false)`。
  - `BootReceiver`：仅 `BOOT_COMPLETED`、`standby=true`、`BLUETOOTH_CONNECT` 已授权时 `startForegroundService(ACTION_STANDBY)`；异常日志 `开机待命启动失败: ...`。
  - **限制**：原生不自动 `linkConnect`；若引擎未挂载，ACL 事件进入 PlatformEvents 队列，待 Dart 订阅后补发；进程/服务被杀后事件丢失，开机只重新拉起待命服务。普通（非待命）连接编排由 Dart 调用 `linkConnect` 完成。
- 通知按钮点击：服务收到 `ACTION_MODE` 后校验 `mode in 1..4`，广播 `notificationAction{modeCode}`（无引擎时进入事件队列，不额外持久化）；无效值日志 `通知动作: 忽略无效模式 N`。

### 3.9 快速设置磁贴

| method | args | return |
|---|---|---|
| `tileUpdate` | `{connected: bool, subtitle?: String}` | `null` |
| `tileConsumePendingClick` | `{}` | `bool` |

- 磁贴 label 固定 `"AirPods"`；`subtitle` 为 null/空时回退 `connected ? "已连接" : "未连接"`（Dart 应传入降噪标签或 `已连接`/`未连接`）；`state = connected ? STATE_ACTIVE : STATE_INACTIVE`。
- `tileUpdate` 更新静态缓存；若 `NcTileService` 正在监听则立即刷新 `qsTile`。
- `onClick`：若 `PlatformEvents.hasSink()` 为真 → 广播 `tileClick{}`；否则置 `pendingClick=true`（不重复入事件队列）。随后 400ms 后按缓存刷新磁贴（legacy 延迟刷新；Dart 应在收到点击后 400ms 内调用 `tileUpdate`）。
- Dart 启动后调用 `tileConsumePendingClick` 读取并清除 pending 标志；并应主动 `tileUpdate` 一次（磁贴缓存是进程内静态状态，进程重启后恢复默认 `未连接`/inactive）。
- Manifest：`NcTileService` exported + `BIND_QUICK_SETTINGS_TILE`，icon `@drawable/ic_pods`，label `AirPods 降噪`。

### 3.10 打开系统设置 / 电池优化

| method | args | return |
|---|---|---|
| `openSettings` | `{target: String}` | `{ok: bool, error?: String}` |
| `isIgnoringBatteryOptimizations` | `{}` | `bool` |
| `requestIgnoreBatteryOptimizations` | `{}` | `{ok: bool, error?: String}` |

支持 target：

| target | 首选 Intent | 回退 |
|---|---|---|
| `notificationListener` | `Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS` | `ACTION_SETTINGS` |
| `sound` | `Settings.ACTION_SOUND_SETTINGS` | `ACTION_SETTINGS` |
| `bluetooth` | `Settings.ACTION_BLUETOOTH_SETTINGS` | `ACTION_SETTINGS` |
| `appDetails` | `ACTION_APPLICATION_DETAILS_SETTINGS` + `package:<pkg>` | — |
| `autostart` | MIUI/HyperOS 自启动候选（见下） | 应用详情页 |
| `batteryOptimization` | `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS` | `ACTION_SETTINGS` |
| `ignoreBatteryOptimization` | 等同 `requestIgnoreBatteryOptimizations` | 电池优化列表 |

- 所有 Intent 加 `FLAG_ACTIVITY_NEW_TASK`；逐个 try/catch，绝不崩溃；全部失败日志 `打开设置失败(<target>): ...` 并返回 `{ok:false, error}`。
- `requestIgnoreBatteryOptimizations`：若已忽略则直接 `{ok:true}`；否则 `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` + `package:<pkg>` URI；失败回退 `ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS`；日志 `请求忽略电池优化失败: ...` / `打开电池优化设置失败: ...`。Manifest 声明 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`（普通权限；上架 Play 时需评估政策，本应用为侧载工具不受此限）。
- MIUI/HyperOS 自启动候选（按序，逐个 `startActivity`，失败继续）：
  1. `ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity")`
  2. `Intent("miui.intent.action.OP_AUTO_START").addCategory(DEFAULT).putExtra("extra_pkgname", pkg)`
  3. `Intent("miui.intent.action.APP_PERM_EDITOR")` + `com.miui.securitycenter/com.miui.permcenter.permissions.PermissionsEditorActivity` + `extra_pkgname`
  4. `Intent("miui.intent.action.APP_PERM_EDITOR")` + `...AppPermissionsEditorActivity` + `extra_pkgname`
  5. `ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartActivity")`（HyperOS 2/3 部分版本候选）
  6. 回退：应用详情页
- `hyperOsStatus.autostartIntentAvailable` 用 `PackageManager.resolveActivity` 检查候选；Manifest `<queries>` 声明 `com.miui.securitycenter` 包与两个 MIUI action，保证 Android 11+ 可见性。

## 4. Manifest / 资源 / 构建变更

新增/修改：

- `android/app/src/main/AndroidManifest.xml`：
  - 保留原有权限；新增 `BLUETOOTH`/`BLUETOOTH_ADMIN`（`maxSdkVersion=30`，兼容 Android 10/11）与 `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`。
  - 组件：`app.podsbridge.service.PodsNativeService`（`foregroundServiceType="connectedDevice"`，exported=false）；`app.podsbridge.service.BootReceiver`（`BOOT_COMPLETED`，exported=false）；`app.podsbridge.media.MediaListenerService`（exported=true + `BIND_NOTIFICATION_LISTENER_SERVICE`）；`app.podsbridge.service.NcTileService`（exported=true + `BIND_QUICK_SETTINGS_TILE`，icon `@drawable/ic_pods`，label `AirPods 降噪`）；`rikka.shizuku.ShizukuProvider`（authority `${applicationId}.shizuku`，exported=true，`multiprocess=false`）。
  - `<queries>` 新增 HyperOS 自启动相关 package/intent。
- `android/app/src/main/res/drawable/ic_pods.xml`：从 legacy 原样复制（通知小图标 + 磁贴图标）。
- `android/app/build.gradle.kts` 新增依赖（版本与 legacy 一致）：
  - `androidx.palette:palette-ktx:1.0.0`
  - `org.lsposed.hiddenapibypass:hiddenapibypass:4.3`
  - `dev.rikka.shizuku:api:13.1.5`
  - `dev.rikka.shizuku:provider:13.1.5`
  - `compileSdk 35 / minSdk 29 / targetSdk 35 / JVM 17` 保持不变；未引入 Compose / 额外 AndroidX 运行时依赖（除 Palette 外仅用平台 API 与 Flutter embedding）。
- `MainActivity.kt`：最小 FlutterActivity，挂载/卸载 `PodsBridgeHost` 并转发权限结果。

## 5. Xiaomi HyperOS 3/4（Android 15/16）适配说明

### 5.1 权限流程

- 运行时权限：`BLUETOOTH_CONNECT`、`BLUETOOTH_SCAN`（`neverForLocation`）、`POST_NOTIFICATIONS`（API 33+）、`READ_PHONE_STATE`、`ANSWER_PHONE_CALLS`。
- 首次启动建议 Dart 调用 `permissionsRequest({names:["android.permission.BLUETOOTH_CONNECT","android.permission.BLUETOOTH_SCAN", "android.permission.POST_NOTIFICATIONS"]})`（按 SDK 过滤）。HyperOS 的「附近的设备」弹窗可能把「允许」做成三选一，用户需选「允许」并在系统设置中打开「附近设备」总开关；HyperOS 还会对长期未使用应用自动收回权限，建议在权限页显示 `permissionsCheck` 实时状态。
- `deviceInfo.sdkInt` 区分 Android 版本；`hyperOsStatus` 用于展示引导（是否已忽略电池优化、是否有可用的自启动入口）。

### 5.2 前台服务与后台限制

- Android 12+ 禁止后台启动前台服务（`ForegroundServiceStartNotAllowedException`）；Android 14+ `connectedDevice` 类型需要 `FOREGROUND_SERVICE_CONNECTED_DEVICE` 权限声明且需至少一项前置运行时权限（本应用用 `BLUETOOTH_CONNECT`）；Android 15/16 可能进一步限制从 `BOOT_COMPLETED` 拉起 FGS。
- 防护：宿主启动前检查 `BLUETOOTH_CONNECT`；`startForegroundService` 与 `startForeground` 均 try/catch 全部 Throwable；失败写 `nativeLog` 并返回 `{ok:false,error}`；`BootReceiver` 同样 try/catch。服务使用 `START_NOT_STICKY`。
- `serviceStartStandby` 返回 `systemConnected`，Dart 可据此决定是否立即连接；不要让原生在后台隐式建链，以便保持 Dart 单一状态源。

### 5.3 HyperOS 保活/自启动检查清单（Dart UI 引导文案可参考）

1. 权限：设置 → 应用设置 → 应用管理 → PodsBridge → 权限：附近设备（允许）、通知（允许）、电话（仅手势接听需要）。
2. 自启动：`openSettings("autostart")`（小米安全中心自启动管理）或手动：设置 → 应用设置 → 授权管理 → 自启动管理 → 允许 PodsBridge。
3. 省电策略：`requestIgnoreBatteryOptimizations()` 或 `openSettings("batteryOptimization")`；手动：应用信息 → 省电策略 → 无限制。
4. 待命保活：Shizuku 授权后调用 `shizukuHardening()`（doze 白名单 + `RUN_IN_BACKGROUND`/`RUN_ANY_IN_BACKGROUND` allow）；HyperOS 仍需在最近任务中锁定或关闭省电优化。
5. 通知使用权：`openSettings("notificationListener")` 开启后 `MediaListenerService` 生效。
6. 控制中心磁贴：编辑控制中心添加「AirPods 降噪」；HyperOS 磁贴副标题依赖 `tileUpdate`。
7. Shizuku：HyperOS 上 Shizuku 需要开启「USB 调试（安全设置）」（部分版本还需关闭「MIUI 优化」或允许 Shizuku 自启动）；`shizukuWatch` 会在 binder 断开时通知 Dart 降级。

### 5.4 Android 15/16 其它说明

- **Edge-to-edge**：targetSdk 35 在 Android 15+ 强制 edge-to-edge；由 Flutter 侧处理安全区（`MediaQuery` / `SafeArea`），原生不额外干预。
- **16KB page size（Android 15+）**：本项目原生代码为纯 Kotlin/Java，无自定义 `.so`；依赖的 AAR（Palette/Shizuku/hiddenapibypass）随构建产物打包，若其中含 JNI 需按依赖库新版本核验 16KB 对齐（当前 Shizuku API 不含本地库；hiddenapibypass 为纯 Java；Palette 为纯 Java/Kotlin）。
- **预测性返回**：Flutter 3.29 默认处理返回手势；`MainActivity` 未额外覆盖。
- **通知权限**：Android 13+ 未授予 `POST_NOTIFICATIONS` 时前台服务仍可运行，但通知栏不可见；`notifUpdate` 不会抛异常（`notify` 静默失败）。Dart 应在权限页明确提示。
- **`Settings` Intent 可用性**：HyperOS 各版本可能移除/改名安全中心 Activity；`openSettings("autostart")` 会逐个尝试并最终落到应用详情页，不会崩溃。
- **SystemProperties 反射**：Android 15/16 对非 SDK 接口有限制；`HyperOsCompat` 首次读取时用 `HiddenApiBypass` 豁免 `Landroid/os/SystemProperties;`，失败时 `isHyperOs/hyperOsVersion` 回退为 null/false（`isXiaomi` 仍可由 Build 字段判断）。
- **BLE 扫描**：`BLUETOOTH_SCAN` + `neverForLocation`；HyperOS 若开启「模糊定位」或严格扫描限制，可能拿不到扫描结果；错误通过 `bleScanFailed{nativeLog}` 暴露。

## 6. 源码文件索引

```
android/app/src/main/kotlin/app/podsbridge/
  MainActivity.kt                     FlutterActivity + 权限转发
  aap/AapBytes.kt                     PSM / 握手字节
  aap/AapLink.kt                      L2CAP 多策略建链（移植 legacy）
  aap/SelfCheck.kt                    反射构造器/l2cap 自检（移植 legacy）
  audio/EffectsController.kt          Equalizer/BassBoost/Virtualizer 会话链
  audio/RingerController.kt           ToneGenerator 响铃
  media/MediaListenerService.kt       NotificationListenerService + Palette
  platform/PodsBridgeHost.kt          通道入口 / 全部 Method
  platform/AppIconController.kt       launcher activity-alias 切换
  platform/PlatformEvents.kt          事件广播 + 有界队列
  platform/PlatformUtils.kt           unsigned bytes / NativeLog
  platform/Prefs.kt                   SharedPreferences "podsbridge"
  platform/HyperOsCompat.kt           设备信息 / HyperOS 检测 / 设置跳转
  platform/LinkController.kt          链路重试、诊断、事件转发
  platform/ShizukuController.kt       权限请求/静默授权/加固/监听
  platform/AudioController.kt         媒体键/音量/通话/Telephony
  platform/AudioQualityController.kt  输出路由 + A2DP 编码快照（音质卡片）
  platform/BleController.kt           BLE 扫描
  platform/PodsNotificationManager.kt 常驻通知构建
  service/PodsNativeService.kt        前台服务 / 待命 / 通知动作
  service/NcTileService.kt            QS 磁贴
  service/BootReceiver.kt             开机待命
  shizuku/ShizukuBridge.kt            Shizuku 状态/exec/grant/watch（移植 legacy）
  shizuku/PrivilegedBluetooth.kt      IBluetooth L2CAP 代理（移植 legacy）
```

## 7. 已知差异、限制与待验证项

1. **未编译验证**：本机无 Android SDK / kotlinc；以上 Kotlin 与 Manifest/Gradle 变更需在 CI 或装有 Android SDK 的环境执行 `flutter build apk --debug` 复核。重点检查点：Shizuku 13.1.5 监听器 API 名、Flutter embedding 包名、`Tile.subtitle`、`Notification.Action.Builder(Icon, ...)`、Android 15/16 前台服务授权。
2. **AapLink 确认语义**：因原生不解析 AAP，`verified` 以「2.2s 内收到任意非空字节」为准，比 legacy「`parseAll` 产出事件」略宽；如需严格一致可把最小解析判定移回原生（不建议，违背 Dart 拥有协议的边界）。
3. **`shizukuHardening`**：对应 legacy 死代码 `hardenStandby`；按本次需求暴露，旧 Q7 决策（不迁移）已被平台层需求覆盖。
4. **待命自动连接**：原生只转发 ACL 事件并返回 `systemConnected`，不自行调用 `linkConnect`；无引擎时的 ACL 事件依赖内存队列（上限 256），进程死亡即丢失。
5. **通知按钮无引擎时**：`notificationAction` 进入事件队列；若进程随后被杀则丢失（未做持久化 pending）。
6. **磁贴点击**：有订阅者走 `tileClick`，无订阅者走 `pendingClick`；二者互斥，避免重复触发。400ms 延迟刷新依赖 Dart 在窗口内 `tileUpdate`。
7. **`mediaMetadata` 时机**：带封面的元数据在后台降采样/取色/PNG 完成后一次性发送（legacy 先更新文本后异步补封面）；若需文本先显示，Dart 可在收到 `mediaState` 或乐观显示，或后续拆分事件。
8. **`seedArgb`**：返回 unsigned 32-bit ARGB；Dart `Color(seedArgb)` 直接可用。
9. **`prefsGetAll` 键顺序**：按键名排序；迁移按 map 读取，不影响语义。
10. **`Prefs` 读取异常**：类型不匹配时返回默认值而非抛异常（健壮性兜底）。
11. **`fxProbe` 失败**：`freqsHz` 返回空列表，`minMb/maxMb` 返回默认 -1500/1500；Dart 按契约使用 `[60,230,910,3600,14000]` 与 5 段 0 回退。
12. **`fxSessions` 重复**：`fxApply` 触发 `attach(0)` 时可能先后广播两次（含 attach 与 apply 末尾），Dart 应幂等处理。
13. **Android 10/11 蓝牙权限**：Manifest 新增旧权限 `maxSdkVersion=30`，与 legacy 相比改善 API 29/30 可用性。
14. **`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`**：新增普通权限以支持系统忽略优化弹窗；若未来上架 Google Play 需评估政策或改为仅跳转设置列表。
15. **HyperOS 自启动组件名**：不同 HyperOS 版本可能变更；已加多候选 + 回退，但无法在本机验证实际落地页。
16. **音效链生命周期**：`EffectsController` 接收器与已挂载会话链是进程级状态，引擎 detach 不自动释放（避免 Activity 重建/后台服务期间效果中断）；会话 CLOSE 广播会释放对应链，进程死亡自然释放。Dart 关闭音效应 `fxApply(enabled=false)`；如需彻底释放可等待播放器关闭音频会话。
17. **音频音质**：普通 App 只能可靠读取当前输出路由；A2DP 编码参数依赖系统 `CODEC_CONFIG_CHANGED` 广播或隐藏的 `getCodecStatus` 反射查询（Android 16/17 可能被 CDM/特权策略拦截，冷启动已连接时可能只显示路由）。实时码率、AAC/SBC 实际码率与 LE Audio 编码详情不向普通 App 开放，因此不返回 `bitrateKbps`；HyperOS 上广播送达与字段值需真机验证，失败时 Dart 显示“音质未检测”+ `reason`。
