package app.podsbridge.service

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import app.podsbridge.platform.NativeLog
import app.podsbridge.platform.PermissionUtil
import app.podsbridge.platform.Prefs

/**
 * 开机后若用户开启了「待命模式」，自动拉起前台服务等待 AirPods 连接（legacy BootReceiver）。
 * 启动失败（Android 15/16 后台限制、HyperOS 拦截、缺权限）只记日志，不崩溃。
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        Prefs.init(ctx)
        if (!Prefs.bool("standby", false)) return
        if (!PermissionUtil.isGranted(ctx, Manifest.permission.BLUETOOTH_CONNECT)) {
            return
        }
        try {
            ctx.startForegroundService(
                Intent(ctx, PodsNativeService::class.java).setAction(PodsNativeService.ACTION_STANDBY)
            )
        } catch (t: Throwable) {
            NativeLog.log("开机待命启动失败: ${t.javaClass.simpleName}: ${t.message}")
        }
    }
}
