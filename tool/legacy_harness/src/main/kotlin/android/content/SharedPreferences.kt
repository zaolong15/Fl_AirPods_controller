package android.content

/**
 * Minimal JVM stand-in for android.content.SharedPreferences, sufficient for the
 * legacy Prefs.kt wrapper. Backed by a plain map so golden tests can seed and
 * snapshot values deterministically.
 */
interface SharedPreferences {
    fun getBoolean(key: String, defValue: Boolean): Boolean
    fun getInt(key: String, defValue: Int): Int
    fun getString(key: String, defValue: String?): String?

    fun edit(): Editor

    interface Editor {
        fun putBoolean(key: String, value: Boolean): Editor
        fun putInt(key: String, value: Int): Editor
        fun putString(key: String, value: String?): Editor
        fun apply()
        fun commit(): Boolean
    }
}
