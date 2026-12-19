package app.podsbridge.platform

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log

/** 把 Kotlin ByteArray 转成 Dart 侧统一的 unsigned int 列表（0..255）。 */
fun ByteArray.toUnsignedList(): List<Int> {
    val out = ArrayList<Int>(size)
    for (b in this) out.add(b.toInt() and 0xFF)
    return out
}

/** 原生日志：同时写 logcat 与 `nativeLog` 事件（无引擎时由事件总线排队）。 */
object NativeLog {
    private const val TAG = "PodsBridge"

    fun log(message: String) {
        runCatching { Log.d(TAG, message) }
        PlatformEvents.emit("nativeLog", mapOf("message" to message))
    }
}

/**
 * 跨 Android 版本的权限判定：
 * - API < 31：BLUETOOTH_CONNECT/SCAN 尚未定义，映射到旧的安装期 BLUETOOTH 权限；
 * - API < 33：POST_NOTIFICATIONS 尚未定义，用 NotificationManager.areNotificationsEnabled 表示。
 */
object PermissionUtil {
    fun isGranted(ctx: Context, permission: String): Boolean = try {
        when {
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
                (permission == Manifest.permission.BLUETOOTH_CONNECT || permission == Manifest.permission.BLUETOOTH_SCAN) ->
                ctx.checkSelfPermission(Manifest.permission.BLUETOOTH) == PackageManager.PERMISSION_GRANTED

            Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU &&
                permission == Manifest.permission.POST_NOTIFICATIONS ->
                ctx.getSystemService(NotificationManager::class.java)?.areNotificationsEnabled() ?: false

            else -> ctx.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED
        }
    } catch (_: Throwable) {
        false
    }

    /** 该权限在当前系统版本是否需要（且能够）走运行时弹窗。 */
    fun isRequestable(permission: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
            (permission == Manifest.permission.BLUETOOTH_CONNECT || permission == Manifest.permission.BLUETOOTH_SCAN)
        ) return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU &&
            permission == Manifest.permission.POST_NOTIFICATIONS
        ) return false
        return true
    }
}
