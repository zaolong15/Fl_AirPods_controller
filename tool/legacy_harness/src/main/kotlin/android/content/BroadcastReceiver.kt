package android.content

/** Minimal JVM stand-in for android.content.BroadcastReceiver. */
open class BroadcastReceiver {
    open fun onReceive(context: Context, intent: Intent) = Unit
}
