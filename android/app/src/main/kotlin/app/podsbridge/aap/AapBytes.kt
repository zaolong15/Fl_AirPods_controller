package app.podsbridge.aap

/**
 * AapLink 建链与握手只需要这几个 AAP 字节；协议解析全部在 Dart 侧完成。
 * 字节与 legacy Aap.kt 的 HANDSHAKE / ENABLE_FEATURES / REQUEST_NOTIFICATIONS 一致。
 */
object AapBytes {
    const val PSM = 0x1001

    val HANDSHAKE: ByteArray = h("00 00 04 00 01 00 02 00 00 00 00 00 00 00 00 00")
    val ENABLE_FEATURES: ByteArray = h("04 00 04 00 4D 00 FF 00 00 00 00 00 00 00")
    val REQUEST_NOTIFICATIONS: ByteArray = h("04 00 04 00 0F 00 FF FF FF FF")

    private fun h(s: String): ByteArray =
        s.trim().split(Regex("\\s+")).map { it.toInt(16).toByte() }.toByteArray()
}
