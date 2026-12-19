package app.podsbridge.aap

/**
 * Minimal JVM stand-in for app.podsbridge.aap.AapLink. PodsStore.kt only needs the type and
 * a few properties; the real AapLink.kt depends on Android/Shizuku and is not compiled here.
 */
class AapLink(private val log: (String) -> Unit) {
    @Volatile var isConnected: Boolean = false
    @Volatile var transport: Transport = Transport.NONE
    @Volatile var verified: Boolean = false

    fun send(b: ByteArray) = Unit
}
