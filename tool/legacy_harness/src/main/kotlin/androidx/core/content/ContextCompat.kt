package androidx.core.content

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter

/** Minimal JVM stand-in for androidx.core.content.ContextCompat.registerReceiver. */
object ContextCompat {
    const val RECEIVER_EXPORTED = 2

    fun registerReceiver(
        context: Context,
        receiver: BroadcastReceiver,
        filter: IntentFilter,
        flags: Int,
    ): Intent? = context.registerReceiver(receiver, filter)
}
