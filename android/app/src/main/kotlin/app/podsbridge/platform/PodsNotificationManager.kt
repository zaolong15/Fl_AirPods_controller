package app.podsbridge.platform

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import app.podsbridge.MainActivity
import app.podsbridge.R
import app.podsbridge.service.PodsNativeService

/**
 * 常驻通知（legacy PodsService.buildNotif 的原生渲染部分）。
 *
 * 渠道 id/名称、通知 id 与 legacy 一致：`pods_status` / "AirPods 状态" / 1。
 * 标题与正文完全由 Dart 通过 notifUpdate 提供（能量/降噪/传输/降级文案都在 Dart 拼好），
 * 原生只负责图标、点击打开 MainActivity、以及 3 个降噪操作按钮（2/3/4）。
 */
object PodsNotificationManager {
    const val CHANNEL_ID = "pods_status"
    const val CHANNEL_NAME = "AirPods 状态"
    const val NOTIFICATION_ID = 1

    private data class Spec(
        val title: String = "PodsBridge",
        val text: String = "未连接",
        val showActions: Boolean = false
    )

    @Volatile
    private var spec = Spec()

    fun ensureChannel(ctx: Context) {
        try {
            val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, CHANNEL_NAME, NotificationManager.IMPORTANCE_LOW)
            )
        } catch (_: Throwable) {
            // 渠道创建失败不影响后续流程；notify 也会在失败时单独记录日志。
        }
    }

    @Suppress("UNUSED_PARAMETER")
    fun update(
        ctx: Context,
        title: String?,
        text: String?,
        showActions: Boolean,
        transportLabel: String?,
        degraded: Boolean?
    ) {
        // transportLabel / degraded 由 Dart 拼进 text；这里保留参数用于协议兼容，不重复渲染。
        spec = Spec(
            title = title?.takeIf { it.isNotEmpty() } ?: "PodsBridge",
            text = text ?: "",
            showActions = showActions
        )
        ensureChannel(ctx)
        try {
            val nm = ctx.getSystemService(NotificationManager::class.java) ?: return
            nm.notify(NOTIFICATION_ID, build(ctx))
        } catch (t: Throwable) {
            NativeLog.log("通知更新失败: ${t.message}")
        }
    }

    fun build(ctx: Context): Notification {
        val current = spec
        val open = PendingIntent.getActivity(
            ctx,
            0,
            Intent(ctx, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val builder = Notification.Builder(ctx, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_pods)
            .setContentTitle(current.title)
            .setContentText(current.text)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
        if (current.showActions) {
            builder.addAction(modeAction(ctx, 2, "降噪"))
            builder.addAction(modeAction(ctx, 3, "通透"))
            builder.addAction(modeAction(ctx, 4, "自适应"))
        }
        return builder.build()
    }

    private fun modeAction(ctx: Context, modeCode: Int, label: String): Notification.Action {
        val intent = Intent(ctx, PodsNativeService::class.java)
            .setAction(PodsNativeService.ACTION_MODE)
            .putExtra(PodsNativeService.EXTRA_MODE, modeCode)
        val pi = PendingIntent.getService(
            ctx,
            modeCode,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        return Notification.Action.Builder(
            Icon.createWithResource(ctx, R.drawable.ic_pods),
            label,
            pi
        ).build()
    }
}
