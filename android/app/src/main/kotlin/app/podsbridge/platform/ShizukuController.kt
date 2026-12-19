package app.podsbridge.platform

import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import app.podsbridge.shizuku.PrivilegedBluetooth
import app.podsbridge.shizuku.ShizukuBridge
import rikka.shizuku.Shizuku
import java.util.concurrent.Executors

/**
 * Shizuku 平台通道控制器：
 * - `shizukuWatch`：binder alive/dead 监听 → `shizukuState` 事件（幂等，可重复注册）；
 * - `shizukuRequestPermission`：一次性监听，返回 Future 结果，超时 120s；
 * - `shizukuGrantRuntime`：后台执行 `pm grant`（不阻塞主线程）并回查权限；
 * - `shizukuHardening`：doze 白名单 + 后台 appops。
 */
object ShizukuController {
    private const val PERMISSION_TIMEOUT_MS = 120_000L

    private val mainHandler = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { r ->
        Thread(r, "pods-shizuku").apply { isDaemon = true }
    }
    private val lock = Any()

    @Volatile
    private var appContext: Context? = null

    private var watchStarted = false
    private var listenerAdded = false
    private var pendingCode: Int? = null
    private var pendingCallback: ((Boolean, String?, String?) -> Unit)? = null
    private var pendingTimeout: Runnable? = null

    private val permissionListener =
        Shizuku.OnRequestPermissionResultListener { requestCode, grantResult ->
            onPermissionResult(requestCode, grantResult == PackageManager.PERMISSION_GRANTED)
        }

    fun init(ctx: Context) {
        appContext = ctx.applicationContext
    }

    fun stateMap(): Map<String, Any?> {
        val st = ShizukuBridge.state()
        return mapOf("state" to st.name, "label" to st.label)
    }

    fun emitState(forceNoService: Boolean = false) {
        val map = if (forceNoService) {
            mapOf(
                "state" to ShizukuBridge.State.NO_SERVICE.name,
                "label" to ShizukuBridge.State.NO_SERVICE.label
            )
        } else {
            stateMap()
        }
        PlatformEvents.emit("shizukuState", map)
    }

    fun ensureWatch() {
        synchronized(lock) {
            if (watchStarted) return
            watchStarted = true
        }
        ShizukuBridge.watch(
            onAlive = { emitState() },
            onDead = { emitState(forceNoService = true) }
        )
    }

    /**
     * 请求 Shizuku 授权。回调参数：(granted, errorCode, errorMessage)。
     * 只允许一个请求在途；新请求会以 CANCELLED 结束旧请求。
     */
    fun requestPermission(requestCode: Int, callback: (Boolean, String?, String?) -> Unit) {
        val st = ShizukuBridge.state()
        if (st == ShizukuBridge.State.READY) {
            callback(true, null, null)
            return
        }
        if (st == ShizukuBridge.State.NO_SERVICE) {
            callback(false, null, null)
            return
        }
        runOnMain {
            cancelPending("CANCELLED", "新的 Shizuku 授权请求覆盖了旧请求")
            val added = synchronized(lock) {
                if (!listenerAdded) {
                    listenerAdded = runCatching {
                        Shizuku.addRequestPermissionResultListener(permissionListener)
                        true
                    }.getOrDefault(false)
                }
                listenerAdded
            }
            if (!added) {
                callback(false, "REQUEST_FAILED", "无法注册 Shizuku 授权回调")
                return@runOnMain
            }
            val timeout = Runnable {
                val cb = synchronized(lock) {
                    if (pendingCode == requestCode) {
                        val c = pendingCallback
                        pendingCode = null
                        pendingCallback = null
                        pendingTimeout = null
                        c
                    } else null
                }
                removeListenerIfIdle()
                cb?.invoke(false, "TIMEOUT", "Shizuku 授权超时")
            }
            synchronized(lock) {
                pendingCode = requestCode
                pendingCallback = callback
                pendingTimeout = timeout
            }
            mainHandler.postDelayed(timeout, PERMISSION_TIMEOUT_MS)
            val error = runCatching {
                Shizuku.requestPermission(requestCode)
                null
            }.getOrElse { it.message ?: it.javaClass.simpleName }
            if (error != null) {
                val cb = synchronized(lock) {
                    if (pendingCode == requestCode) {
                        mainHandler.removeCallbacks(timeout)
                        val c = pendingCallback
                        pendingCode = null
                        pendingCallback = null
                        pendingTimeout = null
                        c
                    } else null
                }
                removeListenerIfIdle()
                cb?.invoke(false, "REQUEST_FAILED", error)
            }
        }
    }

    private fun onPermissionResult(code: Int, granted: Boolean) {
        runOnMain {
            val cb = synchronized(lock) {
                if (pendingCode == code) {
                    pendingTimeout?.let { mainHandler.removeCallbacks(it) }
                    val c = pendingCallback
                    pendingCode = null
                    pendingCallback = null
                    pendingTimeout = null
                    c
                } else null
            }
            removeListenerIfIdle()
            emitState()
            cb?.invoke(granted, null, null)
        }
    }

    private fun cancelPending(errorCode: String, message: String) {
        val cb = synchronized(lock) {
            pendingTimeout?.let { mainHandler.removeCallbacks(it) }
            val c = pendingCallback
            if (c != null) {
                pendingCode = null
                pendingCallback = null
                pendingTimeout = null
            }
            c
        }
        if (cb != null) {
            removeListenerIfIdle()
            cb(false, errorCode, message)
        }
    }

    private fun removeListenerIfIdle() {
        val shouldRemove = synchronized(lock) {
            if (pendingCallback == null && listenerAdded) {
                listenerAdded = false
                true
            } else false
        }
        if (shouldRemove) {
            runCatching { Shizuku.removeRequestPermissionResultListener(permissionListener) }
        }
    }

    fun grantRuntime(perms: List<String>, callback: (Map<String, Any?>) -> Unit) {
        val app = appContext
        if (app == null) {
            callback(mapOf("failed" to perms, "stillMissing" to perms))
            return
        }
        worker.execute {
            val pkg = app.packageName
            val failed = ArrayList<String>()
            for (perm in perms) {
                val out = ShizukuBridge.exec("pm grant $pkg $perm 2>&1")
                if (out.contains("Error", true) || out.contains("Exception", true) ||
                    out.contains("not a changeable", true)
                ) failed.add(perm)
            }
            val stillMissing = perms.filter { perm -> !PermissionUtil.isGranted(app, perm) }
            emitState()
            callback(mapOf("failed" to failed, "stillMissing" to stillMissing))
        }
    }

    fun hardenStandby(callback: (String) -> Unit) {
        val app = appContext
        if (app == null) {
            callback("ERR 未初始化")
            return
        }
        worker.execute { callback(ShizukuBridge.hardenStandby(app.packageName)) }
    }

    fun resetCapability() {
        PrivilegedBluetooth.resetCapability()
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post { block() }
        }
    }
}
