package app.podsbridge.platform

import android.content.Context
import android.content.SharedPreferences

/**
 * 与 legacy Prefs.kt 完全相同的持久化：SharedPreferences 文件 `podsbridge`，键平铺。
 * Dart 通过 prefsGetAll / prefsPut 读写同一文件，便于一次性迁移旧设置。
 */
object Prefs {
    private const val FILE = "podsbridge"

    @Volatile
    private var sp: SharedPreferences? = null

    @Synchronized
    fun init(ctx: Context) {
        if (sp == null) {
            sp = ctx.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        }
    }

    private fun prefs(): SharedPreferences? = sp

    fun bool(k: String, d: Boolean): Boolean = runCatching { prefs()?.getBoolean(k, d) ?: d }.getOrDefault(d)

    fun int(k: String, d: Int): Int = runCatching { prefs()?.getInt(k, d) ?: d }.getOrDefault(d)

    fun str(k: String, d: String): String = runCatching { prefs()?.getString(k, d) ?: d }.getOrDefault(d)

    fun putBool(k: String, v: Boolean) {
        runCatching { prefs()?.edit()?.putBoolean(k, v)?.apply() }
    }

    fun putInt(k: String, v: Int) {
        runCatching { prefs()?.edit()?.putInt(k, v)?.apply() }
    }

    fun putStr(k: String, v: String) {
        runCatching { prefs()?.edit()?.putString(k, v)?.apply() }
    }

    /** Dart `prefsGetAll`：只暴露 bool/int/string；其它类型做安全字符串化。 */
    fun all(): Map<String, Any> {
        val p = prefs() ?: return emptyMap()
        val raw = runCatching { p.all }.getOrNull() ?: return emptyMap()
        val out = LinkedHashMap<String, Any>()
        for (k in raw.keys.sorted()) {
            val v = raw[k] ?: continue
            when (v) {
                is Boolean -> out[k] = v
                is Int -> out[k] = v
                is String -> out[k] = v
                is Long -> out[k] = if (v >= Int.MIN_VALUE.toLong() && v <= Int.MAX_VALUE.toLong()) v.toInt() else v.toString()
                else -> out[k] = v.toString()
            }
        }
        return out
    }

    /** Dart `prefsPut`：kind 只能是 bool / int / string。 */
    fun putRaw(key: String, kind: String, value: Any?): Boolean {
        val p = prefs() ?: return false
        return when (kind) {
            "bool" -> {
                val v = value as? Boolean ?: return false
                runCatching { p.edit().putBoolean(key, v).apply() }.isSuccess
            }
            "int" -> {
                val n = value as? Number ?: return false
                runCatching { p.edit().putInt(key, n.toInt()).apply() }.isSuccess
            }
            "string" -> {
                val s = when (value) {
                    null -> ""
                    is String -> value
                    else -> value.toString()
                }
                runCatching { p.edit().putString(key, s).apply() }.isSuccess
            }
            else -> false
        }
    }
}
