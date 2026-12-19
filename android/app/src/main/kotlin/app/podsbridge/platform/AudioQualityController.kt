package app.podsbridge.platform

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import java.util.concurrent.atomic.AtomicBoolean

/**
 * 最佳努力的音频音质快照（供 Now Playing 页“音频音质”卡片展示）。
 *
 * 数据来源与限制：
 * - 当前输出路由：API 33+ 用 `AudioManager.getAudioDevicesForAttributes`（媒体属性）；
 *   更低版本回退 `getDevices(GET_DEVICES_OUTPUTS)` 推断（不保证是活动路由）。
 * - 蓝牙编码（A2DP codec / 采样率 / 位深 / 声道）：主路径监听系统广播
 *   `android.bluetooth.a2dp.profile.action.CODEC_CONFIG_CHANGED`（`RECEIVER_EXPORTED`），
 *   携带 `BluetoothCodecStatus`；冷启动已有连接时做一次限频的反射查询
 *   `BluetoothA2dp.getCodecStatus(device)`（Android 16/17 可能被系统拦截，失败即降级）。
 * - 普通 App 无法读取实时码率、LDAC 实时码率或 LE Audio 编码详情；不可得字段一律留空，
 *   由 Dart/UI 显示“音质未检测”和原因，绝不猜测或伪造。
 *
 * 所有查询失败都转为 `ok=false` 或字段缺省，不向 MethodChannel 抛异常。
 */
object AudioQualityController {
    private const val ACTION_CODEC_CONFIG_CHANGED =
        "android.bluetooth.a2dp.profile.action.CODEC_CONFIG_CHANGED"
    private const val EXTRA_CODEC_STATUS = "android.bluetooth.extra.CODEC_STATUS"
    private const val INITIAL_QUERY_COOLDOWN_MS = 4_000L
    private const val INITIAL_QUERY_TIMEOUT_MS = 1_500L

    private val mainHandler = Handler(Looper.getMainLooper())
    private val receiverRegistered = AtomicBoolean(false)
    private val initialQueryInFlight = AtomicBoolean(false)

    @Volatile
    private var appContext: Context? = null

    @Volatile
    private var cachedCodec: CodecSnapshot? = null

    @Volatile
    private var deviceCallback: AudioDeviceCallback? = null

    @Volatile
    private var lastInitialQueryAtMs = 0L

    private data class CodecSnapshot(
        val codec: String?,
        val sampleRateHz: Int?,
        val bitsPerSample: Int?,
        val channelCount: Int?,
        val deviceAddress: String?,
    )

    private val sampleRateTable = linkedMapOf(
        0x01 to 44100,
        0x02 to 48000,
        0x04 to 88200,
        0x08 to 96000,
        0x10 to 176400,
        0x20 to 192000,
    )

    private val bitsPerSampleTable = linkedMapOf(
        0x01 to 16,
        0x02 to 24,
        0x04 to 32,
    )

    private val channelModeTable = linkedMapOf(
        0x01 to 1,
        0x02 to 2,
    )

    fun init(ctx: Context) {
        val app = ctx.applicationContext
        appContext = app
        registerCodecReceiver(app)
        registerAudioDeviceCallback(app)
        maybeQueryInitialCodec(app, force = true)
    }

    /** 同步、只读内存/AudioManager 快照，供 MethodChannel 主线程直接返回。 */
    fun getAudioQualityInfo(): Map<String, Any?> {
        val ctx = appContext ?: return linkedMapOf(
            "ok" to false,
            "reason" to "原生宿主尚未初始化",
        )
        maybeQueryInitialCodec(ctx, force = false)
        return try {
            buildQualityMap(ctx)
        } catch (t: Throwable) {
            NativeLog.log("读取音频音质失败: ${t.javaClass.simpleName}: ${t.message}")
            linkedMapOf(
                "ok" to false,
                "reason" to "读取音频音质失败: ${t.javaClass.simpleName}",
            )
        }
    }

    // ---------------------------------------------------------------------------
    // Broadcast + output route listeners
    // ---------------------------------------------------------------------------

    private fun registerCodecReceiver(ctx: Context) {
        if (!receiverRegistered.compareAndSet(false, true)) return
        val filter = IntentFilter(ACTION_CODEC_CONFIG_CHANGED)
        val registered = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                ctx.registerReceiver(
                    codecReceiver,
                    filter,
                    Manifest.permission.BLUETOOTH_CONNECT,
                    null,
                    Context.RECEIVER_EXPORTED,
                )
            } else {
                ctx.registerReceiver(
                    codecReceiver,
                    filter,
                    Manifest.permission.BLUETOOTH,
                    null,
                )
            }
        }.isSuccess
        if (registered) return
        val fallback = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                ctx.registerReceiver(
                    codecReceiver,
                    filter,
                    null,
                    null,
                    Context.RECEIVER_EXPORTED,
                )
            } else {
                ctx.registerReceiver(codecReceiver, filter, null, null)
            }
        }.isSuccess
        if (!fallback) {
            receiverRegistered.set(false)
            NativeLog.log("注册 A2DP 编码广播失败，音质将仅显示输出路由")
        }
    }

    private val codecReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent == null) return
            val extras = runCatching { intent.extras }.getOrNull()
            val rawStatus = runCatching { extras?.get(EXTRA_CODEC_STATUS) }.getOrNull()
            val snapshot = parseCodecStatus(rawStatus) ?: return
            val rawDevice = runCatching { extras?.get(BluetoothDevice.EXTRA_DEVICE) }.getOrNull()
            val address = runCatching { (rawDevice as? BluetoothDevice)?.address }.getOrNull()
            cachedCodec = snapshot.copy(deviceAddress = address)
            emitQuality()
        }
    }

    private fun registerAudioDeviceCallback(ctx: Context) {
        if (deviceCallback != null) return
        val am = runCatching { ctx.getSystemService(AudioManager::class.java) }.getOrNull() ?: return
        val callback = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
                emitQuality()
            }

            override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
                emitQuality()
            }
        }
        val ok = runCatching { am.registerAudioDeviceCallback(callback, mainHandler) }.isSuccess
        if (ok) deviceCallback = callback
    }

    private fun emitQuality() {
        val ctx = appContext ?: return
        val payload = runCatching { buildQualityMap(ctx) }.getOrNull() ?: return
        PlatformEvents.emit("audioQuality", payload)
    }

    // ---------------------------------------------------------------------------
    // Best-effort initial A2DP codec query (reflection; fails soft)
    // ---------------------------------------------------------------------------

    private fun maybeQueryInitialCodec(ctx: Context, force: Boolean) {
        if (cachedCodec != null) return
        if (!PermissionUtil.isGranted(ctx, Manifest.permission.BLUETOOTH_CONNECT)) return
        val now = SystemClock.elapsedRealtime()
        if (!force && now - lastInitialQueryAtMs < INITIAL_QUERY_COOLDOWN_MS) return
        if (!initialQueryInFlight.compareAndSet(false, true)) return
        lastInitialQueryAtMs = now
        val adapter = runCatching {
            ctx.getSystemService(BluetoothManager::class.java)?.adapter
        }.getOrNull()
        if (adapter == null || !runCatching { adapter.isEnabled }.getOrDefault(false)) {
            initialQueryInFlight.set(false)
            return
        }
        var settled = false
        val listener = object : BluetoothProfile.ServiceListener {
            override fun onServiceConnected(profile: Int, proxy: BluetoothProfile?) {
                if (settled) return
                settled = true
                try {
                    if (profile != BluetoothProfile.A2DP || proxy == null) return
                    val devices = runCatching { proxy.connectedDevices }.getOrNull().orEmpty()
                    val device = devices.firstOrNull() ?: return
                    val status = runCatching {
                        proxy.javaClass
                            .getMethod("getCodecStatus", BluetoothDevice::class.java)
                            .invoke(proxy, device)
                    }.getOrNull()
                    val snapshot = parseCodecStatus(status)
                    if (snapshot != null) {
                        val address = runCatching { device.address }.getOrNull()
                        cachedCodec = snapshot.copy(deviceAddress = address)
                        emitQuality()
                    }
                } catch (t: Throwable) {
                    NativeLog.log("读取 A2DP 编码状态失败: ${t.javaClass.simpleName}")
                } finally {
                    initialQueryInFlight.set(false)
                    if (proxy != null) {
                        runCatching { adapter.closeProfileProxy(BluetoothProfile.A2DP, proxy) }
                    }
                }
            }

            override fun onServiceDisconnected(profile: Int) {
                initialQueryInFlight.set(false)
            }
        }
        val started = runCatching {
            adapter.getProfileProxy(ctx, listener, BluetoothProfile.A2DP)
        }.getOrDefault(false)
        if (!started) {
            initialQueryInFlight.set(false)
            return
        }
        mainHandler.postDelayed(
            { initialQueryInFlight.compareAndSet(true, false) },
            INITIAL_QUERY_TIMEOUT_MS,
        )
    }

    // ---------------------------------------------------------------------------
    // Snapshot building
    // ---------------------------------------------------------------------------

    private fun buildQualityMap(ctx: Context): Map<String, Any?> {
        val am = ctx.getSystemService(AudioManager::class.java)
            ?: return linkedMapOf("ok" to false, "reason" to "无法读取音频输出信息")

        val exactRoute = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU
        val activeDevices: List<AudioDeviceInfo> = if (exactRoute) {
            runCatching {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build()
                am.getAudioDevicesForAttributes(attrs)
            }.getOrElse { emptyList() }
        } else {
            emptyList()
        }
        val exact = exactRoute && activeDevices.isNotEmpty()
        val candidates: List<AudioDeviceInfo> = if (exact) {
            activeDevices
        } else {
            runCatching { am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).toList() }
                .getOrElse { emptyList() }
        }
        val routeDevice = chooseRouteDevice(candidates, exact)
        val outputType = routeDevice?.let { outputTypeOf(it.type) }
        val routeAddress = routeDevice?.let {
            runCatching { it.address }.getOrNull()?.takeIf { value -> value.isNotEmpty() }
        }
        val prefsAddr = Prefs.str("addr", "")
        val prefsName = Prefs.str("name", "")
        var outputName = routeDevice?.let {
            runCatching { it.productName?.toString()?.trim() }.getOrNull()
        }?.takeIf { it.isNotEmpty() }

        val cached = cachedCodec
        val cachedMatchesRoute = cached == null ||
            cached.deviceAddress.isNullOrEmpty() ||
            routeAddress.isNullOrEmpty() ||
            cached.deviceAddress.equals(routeAddress, ignoreCase = true)
        val codecSnapshot = if (outputType == "bluetooth_a2dp" && cachedMatchesRoute) {
            cached
        } else {
            null
        }
        if (outputName == null && outputType == "bluetooth_a2dp") {
            val routeIsSaved = !routeAddress.isNullOrEmpty() &&
                routeAddress.equals(prefsAddr, ignoreCase = true)
            val cachedIsSaved = routeAddress.isNullOrEmpty() &&
                !codecSnapshot?.deviceAddress.isNullOrEmpty() &&
                codecSnapshot?.deviceAddress.equals(prefsAddr, ignoreCase = true)
            if ((routeIsSaved || cachedIsSaved) && prefsName.isNotEmpty()) {
                outputName = prefsName
            }
        }

        val out = LinkedHashMap<String, Any?>()
        out["ok"] = true
        if (outputType != null) out["outputType"] = outputType
        if (!outputName.isNullOrEmpty()) out["outputName"] = outputName

        val codec = codecSnapshot?.codec
        val sampleRate = codecSnapshot?.sampleRateHz
        val bits = codecSnapshot?.bitsPerSample
        val channels = codecSnapshot?.channelCount
        if (!codec.isNullOrEmpty()) out["codec"] = codec
        if (sampleRate != null) out["sampleRateHz"] = sampleRate
        if (bits != null) out["bitsPerSample"] = bits
        if (channels != null) out["channelCount"] = channels
        if (codec != null || sampleRate != null || bits != null || channels != null) {
            out["source"] = "bluetooth_codec"
        }

        val permissionOk = PermissionUtil.isGranted(
            ctx,
            Manifest.permission.BLUETOOTH_CONNECT,
        )
        val reason: String? = when {
            outputType == "bluetooth_a2dp" && !permissionOk ->
                "缺少蓝牙权限，无法读取蓝牙编码信息"
            outputType == "bluetooth_a2dp" && codec == null ->
                "系统未提供当前蓝牙编码信息（可重新连接耳机或切换降噪后重试）"
            outputType == "bluetooth_le" && codec == null ->
                "Android 未向普通应用开放 LE Audio 编码详情"
            routeDevice == null ->
                "无法读取当前音频输出设备"
            else -> null
        }
        if (reason != null) out["reason"] = reason
        return out
    }

    private fun chooseRouteDevice(
        devices: List<AudioDeviceInfo>,
        exact: Boolean,
    ): AudioDeviceInfo? {
        val filtered = devices.filter { it.type != AudioDeviceInfo.TYPE_REMOTE_SUBMIX }
        if (filtered.isEmpty()) return null
        if (exact) return filtered.first()
        val prefsAddr = Prefs.str("addr", "")
        if (prefsAddr.isNotEmpty()) {
            filtered.firstOrNull { device ->
                runCatching { device.address.equals(prefsAddr, ignoreCase = true) }
                    .getOrDefault(false)
            }?.let { return it }
        }
        return filtered.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                it.type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_BLE_SPEAKER
        } ?: filtered.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES
        } ?: filtered.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_USB_DEVICE ||
                it.type == AudioDeviceInfo.TYPE_USB_ACCESSORY
        } ?: filtered.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER } ?: filtered.first()
    }

    private fun outputTypeOf(type: Int): String = when (type) {
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "bluetooth_a2dp"
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "bluetooth_sco"
        AudioDeviceInfo.TYPE_BLE_HEADSET,
        AudioDeviceInfo.TYPE_BLE_SPEAKER,
        AudioDeviceInfo.TYPE_BLE_BROADCAST -> "bluetooth_le"
        AudioDeviceInfo.TYPE_WIRED_HEADSET,
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> "wired"
        AudioDeviceInfo.TYPE_USB_HEADSET,
        AudioDeviceInfo.TYPE_USB_DEVICE,
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "usb"
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER,
        AudioDeviceInfo.TYPE_BUILTIN_EARPIECE,
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER_SAFE -> "speaker"
        else -> "unknown"
    }

    // ---------------------------------------------------------------------------
    // BluetoothCodecStatus reflection (works on API 33+ public classes and falls
    // back gracefully where hidden API access is blocked)
    // ---------------------------------------------------------------------------

    private fun parseCodecStatus(status: Any?): CodecSnapshot? {
        if (status == null) return null
        val config = runCatching {
            status.javaClass.getMethod("getCodecConfig").invoke(status)
        }.getOrNull() ?: return null
        val codecType = runCatching {
            (config.javaClass.getMethod("getCodecType").invoke(config) as? Number)?.toInt()
        }.getOrNull()
        val sampleRateMask = runCatching {
            (config.javaClass.getMethod("getSampleRate").invoke(config) as? Number)?.toInt()
        }.getOrNull() ?: 0
        val bitsMask = runCatching {
            (config.javaClass.getMethod("getBitsPerSample").invoke(config) as? Number)?.toInt()
        }.getOrNull() ?: 0
        val channelMask = runCatching {
            (config.javaClass.getMethod("getChannelMode").invoke(config) as? Number)?.toInt()
        }.getOrNull() ?: 0
        val codec = codecLabelForType(codecType)
        val sampleRate = pickSingleMask(sampleRateMask, sampleRateTable)
        val bits = pickSingleMask(bitsMask, bitsPerSampleTable)
        val channels = pickSingleMask(channelMask, channelModeTable)
        if (codec == null && sampleRate == null && bits == null && channels == null) {
            return null
        }
        return CodecSnapshot(codec, sampleRate, bits, channels, null)
    }

    private fun codecLabelForType(codecType: Int?): String? = when (codecType) {
        // AOSP BluetoothCodecConfig SOURCE_CODEC_TYPE_* (API 33+ public values).
        0 -> "SBC"
        1 -> "AAC"
        2 -> "aptX"
        3 -> "aptX HD"
        4 -> "LDAC"
        5 -> "LC3"
        6 -> "Opus"
        else -> null
    }

    private fun pickSingleMask(mask: Int, table: Map<Int, Int>): Int? {
        if (mask <= 0) return null
        // Capability lists may contain multiple bits; a negotiated config has
        // exactly one. Anything else is left unknown instead of guessed.
        if ((mask and (mask - 1)) != 0) return null
        return table[mask]
    }
}
