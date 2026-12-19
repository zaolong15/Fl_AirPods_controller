package app.podsbridge.platform

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import org.lsposed.hiddenapibypass.HiddenApiBypass

/**
 * 设备信息与 Xiaomi HyperOS 3/4（Android 15/16）兼容辅助。
 *
 * - HyperOS 版本通过 `ro.mi.os.version.*` 系统属性识别（反射 + HiddenApiBypass 豁免）；
 * - 自启动/电池优化入口全部 best-effort：Intent 不可用就回退，绝不崩溃；
 * - 无 Android SDK 环境下未编译验证，改动前请对照 Android 15/16 文档确认 Intent/权限。
 */
object HyperOsCompat {
    private const val PROP_MI_OS_VERSION_NAME = "ro.mi.os.version.name"
    private const val PROP_MI_OS_VERSION_CODE = "ro.mi.os.version.code"
    private const val PROP_MI_OS_VERSION_INCREMENTAL = "ro.mi.os.version.incremental"
    private const val PROP_MIUI_VERSION_NAME = "ro.miui.ui.version.name"

    private const val MIUI_SECURITY_PACKAGE = "com.miui.securitycenter"

    private val exemptOnce: Boolean by lazy {
        runCatching { HiddenApiBypass.addHiddenApiExemptions("Landroid/os/SystemProperties;") }.isSuccess
    }

    private fun systemProperty(key: String): String? = try {
        @Suppress("UNUSED_VARIABLE")
        val ignored = exemptOnce
        val cls = Class.forName("android.os.SystemProperties")
        val m = cls.getMethod("get", String::class.java, String::class.java)
        (m.invoke(null, key, "") as? String)?.takeIf { it.isNotBlank() }
    } catch (_: Throwable) {
        null
    }

    fun isHyperOs(): Boolean =
        !systemProperty(PROP_MI_OS_VERSION_NAME).isNullOrBlank() ||
            !systemProperty(PROP_MI_OS_VERSION_CODE).isNullOrBlank() ||
            !systemProperty(PROP_MI_OS_VERSION_INCREMENTAL).isNullOrBlank()

    fun hyperOsVersion(): String? =
        systemProperty(PROP_MI_OS_VERSION_NAME) ?: systemProperty(PROP_MI_OS_VERSION_INCREMENTAL)

    fun miuiVersion(): String? = systemProperty(PROP_MIUI_VERSION_NAME)

    fun isXiaomi(): Boolean {
        val man = (Build.MANUFACTURER ?: "").lowercase()
        val brand = (Build.BRAND ?: "").lowercase()
        if (man.contains("xiaomi") || man.contains("redmi") || man.contains("poco") ||
            brand.contains("xiaomi") || brand.contains("redmi") || brand.contains("poco")
        ) return true
        return !miuiVersion().isNullOrBlank() || !hyperOsVersion().isNullOrBlank() || isHyperOs()
    }

    @Suppress("UNUSED_PARAMETER")
    fun deviceInfoMap(ctx: Context): Map<String, Any?> {
        val hyper = isHyperOs()
        val map = LinkedHashMap<String, Any?>()
        map["manufacturer"] = Build.MANUFACTURER ?: ""
        map["model"] = Build.MODEL ?: ""
        map["androidRelease"] = Build.VERSION.RELEASE ?: ""
        map["sdkInt"] = Build.VERSION.SDK_INT
        map["securityPatch"] = Build.VERSION.SECURITY_PATCH ?: ""
        map["display"] = Build.DISPLAY ?: ""
        map["isHyperOs"] = hyper
        map["hyperOsVersion"] = if (hyper) hyperOsVersion() else null
        map["isXiaomi"] = isXiaomi()
        map["isMiui"] = !miuiVersion().isNullOrBlank()
        map["miuiVersion"] = miuiVersion()
        map["brand"] = Build.BRAND ?: ""
        return map
    }

    fun isIgnoringBatteryOptimizations(ctx: Context): Boolean = try {
        val pm = ctx.getSystemService(PowerManager::class.java)
        pm != null && pm.isIgnoringBatteryOptimizations(ctx.packageName)
    } catch (_: Throwable) {
        false
    }

    private fun appDetailsIntent(pkg: String): Intent =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", pkg, null))

    /**
     * MIUI / HyperOS 自启动管理入口候选（按优先级）。
     * 不同 HyperOS 版本可能移除了部分 Activity，因此逐个尝试并最终回退到应用详情页。
     */
    private fun autostartCandidates(pkg: String): List<Intent> {
        val list = ArrayList<Intent>()
        list.add(
            Intent().setComponent(
                ComponentName(MIUI_SECURITY_PACKAGE, "com.miui.permcenter.autostart.AutoStartManagementActivity")
            )
        )
        list.add(
            Intent("miui.intent.action.OP_AUTO_START")
                .addCategory(Intent.CATEGORY_DEFAULT)
                .putExtra("extra_pkgname", pkg)
        )
        list.add(
            Intent("miui.intent.action.APP_PERM_EDITOR")
                .setComponent(
                    ComponentName(MIUI_SECURITY_PACKAGE, "com.miui.permcenter.permissions.PermissionsEditorActivity")
                )
                .putExtra("extra_pkgname", pkg)
        )
        list.add(
            Intent("miui.intent.action.APP_PERM_EDITOR")
                .setComponent(
                    ComponentName(MIUI_SECURITY_PACKAGE, "com.miui.permcenter.permissions.AppPermissionsEditorActivity")
                )
                .putExtra("extra_pkgname", pkg)
        )
        // 部分 HyperOS 2/3 安全中心把入口换到这个 Activity；不存在时 startActivity 会抛异常并被忽略。
        list.add(
            Intent().setComponent(
                ComponentName(MIUI_SECURITY_PACKAGE, "com.miui.permcenter.autostart.AutoStartActivity")
            )
        )
        return list
    }

    fun autostartIntentAvailable(ctx: Context): Boolean {
        val app = ctx.applicationContext
        val pkg = app.packageName
        return autostartCandidates(pkg).any { intent ->
            runCatching { app.packageManager.resolveActivity(intent, 0) != null }.getOrDefault(false)
        }
    }

    fun statusMap(ctx: Context): Map<String, Any?> {
        val app = ctx.applicationContext
        val map = LinkedHashMap<String, Any?>()
        map["isHyperOs"] = isHyperOs()
        map["isXiaomi"] = isXiaomi()
        map["ignoringBatteryOptimizations"] = isIgnoringBatteryOptimizations(app)
        map["autostartIntentAvailable"] = autostartIntentAvailable(app)
        map["hyperOsVersion"] = hyperOsVersion()
        map["miuiVersion"] = miuiVersion()
        return map
    }

    fun requestIgnoreBatteryOptimizations(ctx: Context): Map<String, Any?> {
        val app = ctx.applicationContext
        if (isIgnoringBatteryOptimizations(app)) {
            return mapOf("ok" to true)
        }
        val pkg = app.packageName
        val primary = Intent(
            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
            Uri.parse("package:$pkg")
        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            app.startActivity(primary)
            return mapOf("ok" to true)
        } catch (t: Throwable) {
            NativeLog.log("请求忽略电池优化失败: ${t.javaClass.simpleName}: ${t.message}")
        }
        // 回退：打开系统的「电池优化 / 不受限制的应用」列表。
        val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            app.startActivity(fallback)
            mapOf("ok" to true)
        } catch (t: Throwable) {
            NativeLog.log("打开电池优化设置失败: ${t.javaClass.simpleName}: ${t.message}")
            mapOf("ok" to false, "error" to (t.message ?: t.javaClass.simpleName))
        }
    }

    fun openSettings(ctx: Context, target: String): Map<String, Any?> {
        val app = ctx.applicationContext
        val pkg = app.packageName
        val candidates: List<Intent> = when (target) {
            "notificationListener" -> listOf(
                Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS),
                Intent(Settings.ACTION_SETTINGS)
            )
            "sound" -> listOf(
                Intent(Settings.ACTION_SOUND_SETTINGS),
                Intent(Settings.ACTION_SETTINGS)
            )
            "bluetooth" -> listOf(
                Intent(Settings.ACTION_BLUETOOTH_SETTINGS),
                Intent(Settings.ACTION_SETTINGS)
            )
            "appDetails" -> listOf(appDetailsIntent(pkg))
            "autostart" -> autostartCandidates(pkg) + appDetailsIntent(pkg)
            "batteryOptimization" -> listOf(
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
                Intent(Settings.ACTION_SETTINGS)
            )
            "ignoreBatteryOptimization" -> return requestIgnoreBatteryOptimizations(app)
            else -> {
                NativeLog.log("打开设置失败: 未知目标 $target")
                return mapOf("ok" to false, "error" to "未知目标: $target")
            }
        }
        var lastError: Throwable? = null
        for (intent in candidates) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            try {
                app.startActivity(intent)
                return mapOf("ok" to true)
            } catch (t: Throwable) {
                lastError = t
            }
        }
        val detail = lastError?.let { "${it.javaClass.simpleName}: ${it.message}" } ?: "无可用 Intent"
        NativeLog.log("打开设置失败($target): $detail")
        return mapOf("ok" to false, "error" to detail)
    }
}
