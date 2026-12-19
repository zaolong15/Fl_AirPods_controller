package android.content

/** Minimal JVM stand-in for android.content.Context used by legacy Prefs.kt. */
open class Context {
    open val applicationContext: Context
        get() = this

    open fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
        throw UnsupportedOperationException("Fake Context has no SharedPreferences: $name")

    companion object {
        const val MODE_PRIVATE = 0
    }
}
