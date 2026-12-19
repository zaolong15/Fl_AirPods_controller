package android.content

/** Minimal JVM stand-in for android.content.IntentFilter. */
class IntentFilter {
    val actions: MutableList<String> = ArrayList()

    fun addAction(action: String): IntentFilter {
        actions.add(action)
        return this
    }
}
