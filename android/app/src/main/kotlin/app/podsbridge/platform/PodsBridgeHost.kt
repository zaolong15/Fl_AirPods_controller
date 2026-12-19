package app.podsbridge.platform

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import app.podsbridge.aap.SelfCheck
import app.podsbridge.audio.EffectsController
import app.podsbridge.audio.RingerController
import app.podsbridge.media.MediaListenerService
import app.podsbridge.service.NcTileService
import app.podsbridge.service.PodsNativeService
import app.podsbridge.shizuku.PrivilegedBluetooth
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Flutter <-> Android 原生平台层入口。
 *
 * 通道：
 * - MethodChannel `app.podsbridge/platform`
 * - EventChannel  `app.podsbridge/events`（广播 JSON map 流，每条含 `type`）
 *
 * 线程约定：MethodChannel 回调在主线程；阻塞操作（L2CAP、反射探测、Shizuku shell、
 * 蓝牙列表）放到后台线程，结果统一 post 回主线程；EventSink 只在主线程调用。
 * 协议细节见 android/PLATFORM_CHANNEL.md。
 */
object PodsBridgeHost {
    private const val METHOD_CHANNEL = "app.podsbridge/platform"
    private const val EVENT_CHANNEL = "app.podsbridge/events"
    private const val PERMISSION_REQUEST_CODE = 4101

    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newCachedThreadPool { r ->
        Thread(r, "pods-platform").apply { isDaemon = true }
    }

    @Volatile
    private var appContext: Context? = null

    @Volatile
    private var activity: Activity? = null

    @Volatile
    private var engine: FlutterEngine? = null

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var pendingPermissionNames: List<String> = emptyList()

    private val streamHandler = object : EventChannel.StreamHandler {
        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            PlatformEvents.attachSink(events)
        }

        override fun onCancel(arguments: Any?) {
            PlatformEvents.detachSink()
        }
    }

    private val methodHandler = MethodChannel.MethodCallHandler { call, result ->
        try {
            handleMethod(call, result)
        } catch (t: Throwable) {
            NativeLog.log("原生方法 ${call.method} 异常: ${t.javaClass.simpleName}: ${t.message}")
            result.error("NATIVE_ERROR", t.message ?: t.javaClass.simpleName, null)
        }
    }

    fun attach(activity: Activity, engine: FlutterEngine) {
        val app = activity.applicationContext
        val oldEngine = this.engine
        if (oldEngine != null && oldEngine !== engine) {
            detach(oldEngine)
        }
        this.activity = activity
        this.engine = engine
        appContext = app
        Prefs.init(app)
        LinkController.init(app)
        BleController.init(app)
        AudioController.init(app)
        AudioQualityController.init(app)
        EffectsController.init(app)
        ShizukuController.init(app)

        val messenger = engine.dartExecutor.binaryMessenger
        if (methodChannel == null) {
            val ch = MethodChannel(messenger, METHOD_CHANNEL)
            ch.setMethodCallHandler(methodHandler)
            methodChannel = ch
        }
        if (eventChannel == null) {
            val ch = EventChannel(messenger, EVENT_CHANNEL)
            ch.setStreamHandler(streamHandler)
            eventChannel = ch
        }
        // 与 legacy PodsApp 一致：启动即监听 Shizuku binder 生死。
        ShizukuController.ensureWatch()
    }

    fun detach(engine: FlutterEngine) {
        if (this.engine !== engine) return
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        PlatformEvents.detachSink()
        pendingPermissionNames = emptyList()
        activity = null
        this.engine = null
    }

    /** MainActivity.onRequestPermissionsResult 转发到这里。 */
    @Suppress("UNUSED_PARAMETER")
    fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        if (requestCode != PERMISSION_REQUEST_CODE) return
        val requested = if (pendingPermissionNames.isNotEmpty()) {
            pendingPermissionNames
        } else {
            permissions.toList()
        }
        pendingPermissionNames = emptyList()
        val app = appContext
        val granted = if (app != null) checkPermissions(app, requested) else requested.associateWith { false }
        val payload = LinkedHashMap<String, Any?>()
        payload["names"] = requested
        payload["granted"] = granted
        PlatformEvents.emit("permissionResult", payload)
    }

    private fun handleMethod(call: MethodCall, result: MethodChannel.Result) {
        val app = appContext
        if (app == null) {
            result.error("NO_CONTEXT", "原生宿主尚未初始化", null)
            return
        }
        when (call.method) {
            // ---------- 存储 ----------
            "prefsGetAll" -> result.success(mapOf("values" to Prefs.all()))
            "prefsPut" -> {
                val key = call.argument<Any>("key") as? String
                val kind = call.argument<Any>("kind") as? String
                val value = call.argument<Any>("value")
                if (key == null || kind == null) {
                    result.error("BAD_ARGS", "prefsPut 需要 key 与 kind", null)
                } else if (!Prefs.putRaw(key, kind, value)) {
                    result.error("BAD_ARGS", "不支持的 prefs 类型或尚未初始化", null)
                } else {
                    result.success(null)
                }
            }

            // ---------- 设备 / 权限 ----------
            "deviceInfo" -> result.success(HyperOsCompat.deviceInfoMap(app))
            "permissionsCheck" -> {
                val names = stringList(call.argument<Any>("names"))
                result.success(mapOf("granted" to checkPermissions(app, names)))
            }
            "permissionsRequest" -> handlePermissionsRequest(call, result)
            "bondedDevices" -> runAsync(result) {
                mapOf("devices" to bondedDevices(app))
            }

            // ---------- AAP L2CAP ----------
            "linkConnect" -> {
                val address = stringArg(call, "address") ?: ""
                val attempts = intArg(call, "attempts", 1)
                LinkController.connect(address, attempts) { map ->
                    postSuccess(result, map)
                }
            }
            "linkSend" -> {
                LinkController.send(bytesFromArg(call.argument<Any>("bytes")))
                result.success(null)
            }
            "linkClose" -> {
                LinkController.close()
                result.success(null)
            }
            "linkIsConnected" -> result.success(LinkController.isConnected())
            "linkDiagnostics" -> {
                val address = stringArg(call, "address")
                runAsync(result) { mapOf("text" to LinkController.diagnostics(address)) }
            }
            "linkProbe" -> runAsync(result) { mapOf("text" to LinkController.probe()) }

            // ---------- 自检 / Shizuku ----------
            "selfCheck" -> runAsync(result) {
                val r = SelfCheck.run()
                val map = LinkedHashMap<String, Any?>()
                map["hiddenApi"] = r.hiddenApi
                map["ctor6"] = r.ctor6
                map["ctor8"] = r.ctor8
                map["l2capMethod"] = r.l2capMethod
                map["summary"] = r.summary
                map
            }
            "shizukuState" -> result.success(ShizukuController.stateMap())
            "shizukuRequestPermission" -> {
                val requestCode = intArg(call, "requestCode", 1001)
                ShizukuController.requestPermission(requestCode) { granted, errorCode, errorMessage ->
                    if (errorCode != null) {
                        postError(result, errorCode, errorMessage ?: errorCode)
                    } else {
                        postSuccess(result, granted)
                    }
                }
            }
            "shizukuGrantRuntime" -> {
                val perms = stringList(call.argument<Any>("perms"))
                ShizukuController.grantRuntime(perms) { map ->
                    postSuccess(result, map)
                }
            }
            "shizukuResetCapability" -> {
                ShizukuController.resetCapability()
                result.success(null)
            }
            "privilegedProbe" -> runAsync(result) { mapOf("text" to PrivilegedBluetooth.probe()) }
            "shizukuHardening" -> ShizukuController.hardenStandby { output ->
                postSuccess(result, mapOf("output" to output))
            }
            "shizukuWatch" -> {
                ShizukuController.ensureWatch()
                ShizukuController.emitState()
                result.success(null)
            }

            // ---------- 系统音效 / 响铃 ----------
            "fxProbe" -> result.success(EffectsController.probe())
            "fxApply" -> {
                val enabled = boolArg(call, "enabled", false)
                val bands = intList(call.argument<Any>("bands"))
                val minMb = intArg(call, "minMb", -1500)
                val maxMb = intArg(call, "maxMb", 1500)
                val bass = intArg(call, "bass", 0)
                val virt = intArg(call, "virt", 0)
                result.success(EffectsController.apply(enabled, bands, minMb, maxMb, bass, virt))
            }
            "ringerStart" -> {
                RingerController.start(intArg(call, "seconds", 12))
                result.success(null)
            }
            "ringerStop" -> {
                RingerController.stop()
                result.success(null)
            }

            // ---------- BLE 扫描 ----------
            "bleStart" -> {
                BleController.start()
                result.success(null)
            }
            "bleStop" -> {
                BleController.stop()
                result.success(null)
            }

            // ---------- 媒体 / 音频 ----------
            "mediaToggle" -> {
                MediaListenerService.toggle()
                result.success(null)
            }
            "mediaNext" -> {
                MediaListenerService.next()
                result.success(null)
            }
            "mediaPrev" -> {
                MediaListenerService.prev()
                result.success(null)
            }
            "audioDispatchMediaKey" -> {
                val key = stringArg(call, "key")
                val keyCode = (call.argument<Any>("keyCode") as? Number)?.toInt()
                result.success(AudioController.dispatchMediaKey(key, keyCode))
            }
            "audioIsMusicActive" -> result.success(AudioController.isMusicActive())
            "audioGetMusicVolume" -> result.success(AudioController.getMusicVolume())
            "audioGetMusicVolumeMax" -> result.success(AudioController.getMusicVolumeMax())
            "audioGetMusicVolumeInfo" -> result.success(AudioController.getMusicVolumeInfo())
            "audioGetAudioQuality" -> result.success(AudioQualityController.getAudioQualityInfo())
            "setAppIcon" -> {
                val variant = stringArg(call, "variant") ?: "default"
                val app = appContext
                if (app == null) {
                    result.success(false)
                } else {
                    result.success(AppIconController.setVariant(app, variant))
                }
            }
            "audioSetMusicVolume" -> {
                val volume = (call.argument<Any>("volume") as? Number)?.toInt()
                if (volume == null) {
                    result.error("BAD_ARGS", "audioSetMusicVolume 需要 volume", null)
                } else {
                    AudioController.setMusicVolume(volume)
                    result.success(null)
                }
            }

            // ---------- 通话 ----------
            "callAccept" -> result.success(AudioController.callAccept())
            "callEnd" -> result.success(AudioController.callEnd())
            "telephonyStart" -> result.success(AudioController.telephonyStart())
            "telephonyStop" -> result.success(AudioController.telephonyStop())

            // ---------- 通知 / 前台服务 ----------
            "notifUpdate" -> {
                val title = stringArg(call, "title")
                val text = stringArg(call, "text")
                val showActions = boolArg(call, "showActions", false)
                val transportLabel = stringArg(call, "transportLabel")
                val degraded = call.argument<Any>("degraded") as? Boolean
                PodsNotificationManager.update(app, title, text, showActions, transportLabel, degraded)
                result.success(null)
            }
            "serviceStartStandby" -> startPodsService(
                app, PodsNativeService.ACTION_STANDBY, result, standby = true
            )
            "serviceStopStandby" -> stopPodsService(
                app, PodsNativeService.ACTION_STOP_STANDBY, result, clearStandby = true
            )
            "serviceStartForeground" -> startPodsService(
                app, PodsNativeService.ACTION_START_FOREGROUND, result, standby = false
            )
            "serviceStopForeground" -> stopPodsService(
                app, PodsNativeService.ACTION_STOP_FOREGROUND, result, clearStandby = false
            )

            // ---------- 磁贴 ----------
            "tileUpdate" -> {
                val connected = boolArg(call, "connected", false)
                val subtitle = stringArg(call, "subtitle")
                NcTileService.update(connected, subtitle)
                result.success(null)
            }
            "tileConsumePendingClick" -> result.success(NcTileService.consumePendingClick())

            // ---------- 设置 / HyperOS ----------
            "openSettings" -> {
                val target = stringArg(call, "target") ?: ""
                result.success(HyperOsCompat.openSettings(app, target))
            }
            "isIgnoringBatteryOptimizations" ->
                result.success(HyperOsCompat.isIgnoringBatteryOptimizations(app))
            "requestIgnoreBatteryOptimizations" ->
                result.success(HyperOsCompat.requestIgnoreBatteryOptimizations(app))
            "hyperOsStatus" -> result.success(HyperOsCompat.statusMap(app))

            else -> result.notImplemented()
        }
    }

    private fun handlePermissionsRequest(call: MethodCall, result: MethodChannel.Result) {
        val app = appContext
        val names = stringList(call.argument<Any>("names")).distinct()
        val act = activity
        if (app == null) {
            result.error("NO_CONTEXT", "原生宿主尚未初始化", null)
            return
        }
        if (act == null) {
            result.error("NO_ACTIVITY", "当前没有可用的 Activity", null)
            return
        }
        val requestable = names.filter { PermissionUtil.isRequestable(it) }
        if (names.isEmpty() || requestable.isEmpty()) {
            val payload = LinkedHashMap<String, Any?>()
            payload["names"] = names
            payload["granted"] = if (names.isEmpty()) emptyMap<String, Boolean>() else checkPermissions(app, names)
            PlatformEvents.emit("permissionResult", payload)
            result.success(null)
            return
        }
        pendingPermissionNames = names
        try {
            act.requestPermissions(requestable.toTypedArray(), PERMISSION_REQUEST_CODE)
            result.success(null)
        } catch (t: Throwable) {
            pendingPermissionNames = emptyList()
            NativeLog.log("请求权限失败: ${t.javaClass.simpleName}: ${t.message}")
            val payload = LinkedHashMap<String, Any?>()
            payload["names"] = names
            payload["granted"] = checkPermissions(app, names)
            PlatformEvents.emit("permissionResult", payload)
            result.error("REQUEST_FAILED", t.message ?: t.javaClass.simpleName, null)
        }
    }

    private fun checkPermissions(ctx: Context, names: List<String>): Map<String, Boolean> {
        val out = LinkedHashMap<String, Boolean>()
        for (n in names) {
            out[n] = PermissionUtil.isGranted(ctx, n)
        }
        return out
    }

    @SuppressLint("MissingPermission")
    private fun bondedDevices(ctx: Context): List<Map<String, Any?>> {
        val adapter = ctx.getSystemService(BluetoothManager::class.java)?.adapter ?: return emptyList()
        return try {
            adapter.bondedDevices
                .map { dev ->
                    val name = runCatching { dev.name }.getOrNull() ?: "未知设备"
                    val address = dev.address
                    val bonded = runCatching { dev.bondState == BluetoothDevice.BOND_BONDED }.getOrDefault(true)
                    Triple(name, address, bonded)
                }
                .sortedByDescending { it.first.contains("AirPods", true) }
                .map { (name, address, bonded) ->
                    val map = LinkedHashMap<String, Any?>()
                    map["name"] = name
                    map["address"] = address
                    map["bonded"] = bonded
                    map
                }
        } catch (_: SecurityException) {
            emptyList()
        } catch (_: Throwable) {
            emptyList()
        }
    }

    @SuppressLint("MissingPermission")
    private fun startPodsService(
        app: Context,
        action: String,
        result: MethodChannel.Result,
        standby: Boolean
    ) {
        if (!PermissionUtil.isGranted(app, Manifest.permission.BLUETOOTH_CONNECT)) {
            NativeLog.log("前台服务启动失败: 缺少 BLUETOOTH_CONNECT 权限")
            result.success(mapOf("ok" to false, "error" to "缺少 BLUETOOTH_CONNECT 权限"))
            return
        }
        try {
            app.startForegroundService(Intent(app, PodsNativeService::class.java).setAction(action))
            val payload = LinkedHashMap<String, Any?>()
            payload["ok"] = true
            if (standby) {
                val addr = Prefs.str("addr", "")
                payload["standby"] = true
                payload["address"] = addr
                payload["systemConnected"] = AudioController.isSystemConnected(app, addr)
            }
            result.success(payload)
        } catch (t: Throwable) {
            NativeLog.log("前台服务启动失败: ${t.javaClass.simpleName}: ${t.message}")
            result.success(mapOf("ok" to false, "error" to (t.message ?: t.javaClass.simpleName)))
        }
    }

    private fun stopPodsService(
        app: Context,
        action: String,
        result: MethodChannel.Result,
        clearStandby: Boolean
    ) {
        if (clearStandby) Prefs.putBool("standby", false)
        if (!PodsNativeService.isRunning) {
            result.success(mapOf("ok" to true))
            return
        }
        try {
            app.startService(Intent(app, PodsNativeService::class.java).setAction(action))
            result.success(mapOf("ok" to true))
        } catch (t: Throwable) {
            NativeLog.log("停止后台服务失败: ${t.javaClass.simpleName}: ${t.message}")
            result.success(mapOf("ok" to false, "error" to (t.message ?: t.javaClass.simpleName)))
        }
    }

    private fun runAsync(result: MethodChannel.Result, task: () -> Any?) {
        worker.execute {
            try {
                val value = task()
                postSuccess(result, value)
            } catch (t: Throwable) {
                NativeLog.log("原生任务异常: ${t.javaClass.simpleName}: ${t.message}")
                postError(result, "NATIVE_ERROR", t.message ?: t.javaClass.simpleName)
            }
        }
    }

    /** 异步结果统一回主线程；引擎销毁等竞态下不让 reply 异常打断主线程。 */
    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { runCatching { result.success(value) } }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String?) {
        mainHandler.post { runCatching { result.error(code, message, null) } }
    }

    private fun intArg(call: MethodCall, key: String, default: Int): Int =
        (call.argument<Any>(key) as? Number)?.toInt() ?: default

    private fun boolArg(call: MethodCall, key: String, default: Boolean): Boolean =
        call.argument<Any>(key) as? Boolean ?: default

    private fun stringArg(call: MethodCall, key: String): String? =
        call.argument<Any>(key) as? String

    private fun stringList(raw: Any?): List<String> =
        (raw as? List<*>)?.mapNotNull { it as? String } ?: emptyList()

    private fun intList(raw: Any?): List<Int> =
        (raw as? List<*>)?.map { (it as? Number)?.toInt() ?: 0 } ?: emptyList()

    private fun bytesFromArg(raw: Any?): ByteArray {
        val list = raw as? List<*> ?: return ByteArray(0)
        val out = ByteArray(list.size)
        for (i in list.indices) {
            out[i] = ((list[i] as? Number)?.toInt() ?: 0).toByte()
        }
        return out
    }
}
