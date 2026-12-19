package android.content

/** Minimal JVM stand-in for android.content.Intent (int extras and action only). */
class Intent(var action: String? = null) {
    private val intExtras = HashMap<String, Int>()

    fun putExtra(name: String, value: Int): Intent {
        intExtras[name] = value
        return this
    }

    fun getIntExtra(name: String, defaultValue: Int): Int = intExtras[name] ?: defaultValue
}
