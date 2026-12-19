package android.content

/** Minimal JVM stand-in for android.content.Context used by legacy Prefs.kt and the M4-M7 modules. */
open class Context {
    open val applicationContext: Context
        get() = this

    open fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
        throw UnsupportedOperationException("Fake Context has no SharedPreferences: $name")

    open fun <T> getSystemService(serviceClass: Class<T>): T? = null

    open fun getSystemService(name: String): Any? = null

    open fun registerReceiver(receiver: BroadcastReceiver, filter: IntentFilter): Intent? = null

    open fun unregisterReceiver(receiver: BroadcastReceiver) = Unit

    companion object {
        const val MODE_PRIVATE = 0
    }
}
