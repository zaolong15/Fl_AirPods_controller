package app.podsbridge.platform

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/**
 * 切换桌面启动图标（通过 AndroidManifest 中的 activity-alias 变体）。
 *
 * 变体 id 与 `lib/ui/screens/personalization_screen.dart` 中的 `kAppIconOptions` 一致。
 * 切换只修改组件启用状态（DONT_KILL_APP），不重启进程；部分启动器需要刷新或重启桌面。
 */
object AppIconController {
    private val aliases: Map<String, String> = mapOf(
        "default" to "app.podsbridge.LauncherDefault",
        "glass" to "app.podsbridge.LauncherGlass",
        "wave" to "app.podsbridge.LauncherWave",
        "pods" to "app.podsbridge.LauncherPods",
    )

    fun setVariant(context: Context, variant: String): Boolean {
        val targetName = aliases[variant] ?: aliases.getValue("default")
        val pkg = context.packageName
        val pm = context.packageManager
        return runCatching {
            val target = ComponentName(pkg, targetName)
            // 先启用目标，再禁用其余，避免短暂没有启动入口。
            pm.setComponentEnabledSetting(
                target,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
            for (name in aliases.values) {
                if (name == targetName) continue
                val component = ComponentName(pkg, name)
                val state = runCatching { pm.getComponentEnabledSetting(component) }
                    .getOrDefault(PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
                if (state != PackageManager.COMPONENT_ENABLED_STATE_DISABLED) {
                    pm.setComponentEnabledSetting(
                        component,
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                }
            }
            val now = pm.getComponentEnabledSetting(target)
            now != PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }.getOrElse {
            NativeLog.log("切换应用图标失败: ${it.message}")
            false
        }
    }
}
