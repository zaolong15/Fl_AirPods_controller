package app.podsbridge.service

import android.annotation.SuppressLint
import android.app.Service
import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import app.podsbridge.platform.NativeLog
import app.podsbridge.platform.PlatformEvents
import app.podsbridge.platform.PodsNotificationManager
import app.podsbridge.platform.Prefs

/**
 * 前台服务宿主（替代 legacy PodsService 的 Android 壳）。
 *
 * 连接编排、通知文案、BLE 兜底、自动暂停/压低音量/手势来电等业务逻辑全部在 Dart；
 * 原生只维护：
 * - 常驻前台通知（connectedDevice 类型，id 1）；
 * - 待命模式的 prefs `standby` 与 ACL 连接/断开广播 → `standbyEvent`；
 * - 通知操作按钮 ACTION_MODE → `notificationAction {modeCode}`；
 * - 开机后 BootReceiver 依据 `standby` 拉起本服务。
 *
 * 限制：原生不自行调用 linkConnect；若引擎未挂载，ACL 事件会进入 PlatformEvents 队列
 * （最多 256 条），待 Dart 订阅后补发，由 Dart 决定是否连接；进程被杀后队列丢失。
 */
@SuppressLint("MissingPermission")
class PodsNativeService : Service() {
    companion object {
        const val ACTION_START_FOREGROUND = "app.podsbridge.START_FOREGROUND"
        const val ACTION_STOP_FOREGROUND = "app.podsbridge.STOP_FOREGROUND"
        const val ACTION_STANDBY = "app.podsbridge.STANDBY"
        const val ACTION_STOP_STANDBY = "app.podsbridge.STOP_STANDBY"
        const val ACTION_MODE = "app.podsbridge.MODE"
        const val EXTRA_MODE = "mode"

        @Volatile
        var isRunning: Boolean = false
            private set
    }

    private var foregroundRequested = false
    private var standby = false
    private var foregroundStarted = false
    private var aclRegistered = false

    private val aclReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            val dev = extractDevice(i) ?: return
            val address = runCatching { dev.address }.getOrNull() ?: return
            val saved = Prefs.str("addr", "")
            if (saved.isEmpty() || !address.equals(saved, true)) return
            val name = runCatching { dev.name }.getOrNull()
            when (i.action) {
                BluetoothDevice.ACTION_ACL_CONNECTED -> {
                    val payload = LinkedHashMap<String, Any?>()
                    payload["kind"] = "aclConnected"
                    payload["address"] = address
                    payload["name"] = name
                    PlatformEvents.emit("standbyEvent", payload)
                }
                BluetoothDevice.ACTION_ACL_DISCONNECTED -> {
                    val payload = LinkedHashMap<String, Any?>()
                    payload["kind"] = "aclDisconnected"
                    payload["address"] = address
                    payload["name"] = name
                    PlatformEvents.emit("standbyEvent", payload)
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun extractDevice(i: Intent): BluetoothDevice? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            i.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        } else {
            i.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
        }
    }

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        Prefs.init(this)
        PodsNotificationManager.ensureChannel(this)
        standby = Prefs.bool("standby", false)
        if (standby) registerAcl()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            // 极端情况：被 startForegroundService 拉起但 intent 为空，先满足前台契约再退出。
            startForegroundSafely()
            stopSelf()
            return Service.START_NOT_STICKY
        }
        val i = intent
        val action = i.action
        when (action) {
            ACTION_START_FOREGROUND -> {
                foregroundRequested = true
                startForegroundSafely()
                if (!foregroundStarted) {
                    stopSelf()
                    return Service.START_NOT_STICKY
                }
            }

            ACTION_STANDBY -> {
                standby = true
                Prefs.putBool("standby", true)
                registerAcl()
                startForegroundSafely()
                if (!foregroundStarted) {
                    standby = false
                    Prefs.putBool("standby", false)
                    unregisterAcl()
                    stopSelf()
                    return Service.START_NOT_STICKY
                }
            }

            ACTION_STOP_FOREGROUND -> {
                foregroundRequested = false
                finishIfIdle()
            }

            ACTION_STOP_STANDBY -> {
                standby = false
                Prefs.putBool("standby", false)
                unregisterAcl()
                finishIfIdle()
            }

            ACTION_MODE -> {
                if (standby && !foregroundStarted) startForegroundSafely()
                val code = i.getIntExtra(EXTRA_MODE, 0)
                if (code in 1..4) {
                    PlatformEvents.emit("notificationAction", mapOf("modeCode" to code))
                } else {
                    NativeLog.log("通知动作: 忽略无效模式 $code")
                }
                if (!foregroundStarted) stopSelf()
            }

            else -> {
                if (!foregroundRequested && !standby && !foregroundStarted) stopSelf()
            }
        }
        return Service.START_NOT_STICKY
    }

    private fun startForegroundSafely() {
        if (foregroundStarted) return
        try {
            val notification = PodsNotificationManager.build(this)
            startForeground(
                PodsNotificationManager.NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
            )
            foregroundStarted = true
        } catch (t: Throwable) {
            // Android 12+ 后台启动限制（ForegroundServiceStartNotAllowedException）或
            // Android 14+ 缺少 connectedDevice 前置权限（SecurityException）都在这里兜住。
            foregroundStarted = false
            NativeLog.log("前台服务启动失败: ${t.javaClass.simpleName}: ${t.message}")
        }
    }

    private fun finishIfIdle() {
        if (!foregroundRequested && !standby) {
            runCatching { stopForeground(Service.STOP_FOREGROUND_REMOVE) }
            foregroundStarted = false
            stopSelf()
        }
    }

    private fun registerAcl() {
        if (aclRegistered) return
        val filter = IntentFilter().apply {
            addAction(BluetoothDevice.ACTION_ACL_CONNECTED)
            addAction(BluetoothDevice.ACTION_ACL_DISCONNECTED)
        }
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(aclReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(aclReceiver, filter)
            }
            aclRegistered = true
        }.onFailure { NativeLog.log("待命 ACL 监听注册失败: ${it.message}") }
    }

    private fun unregisterAcl() {
        if (!aclRegistered) return
        runCatching { unregisterReceiver(aclReceiver) }
        aclRegistered = false
    }

    override fun onDestroy() {
        unregisterAcl()
        if (foregroundStarted) {
            runCatching { stopForeground(Service.STOP_FOREGROUND_REMOVE) }
            foregroundStarted = false
        }
        isRunning = false
        super.onDestroy()
    }
}
