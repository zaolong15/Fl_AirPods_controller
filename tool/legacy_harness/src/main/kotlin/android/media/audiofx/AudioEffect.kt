package android.media.audiofx

/** Minimal JVM stand-in for android.media.audiofx.AudioEffect constants. */
open class AudioEffect {
    companion object {
        const val ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION =
            "android.media.audiofx.AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION"
        const val ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION =
            "android.media.audiofx.AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION"
        const val EXTRA_AUDIO_SESSION = "android.media.audiofx.AudioEffect.extra.audioSessionId"
    }
}

/**
 * Configurable fake device audio effects, shared by Equalizer / BassBoost / Virtualizer stubs.
 * Main.kt resets and configures it for every golden case; every mutating call is recorded in
 * [calls] in invocation order so golden fixtures can assert both outcomes and call sequences.
 */
object FakeAudio {
    var eqFails: Boolean = false
    var bassFails: Boolean = false
    var virtFails: Boolean = false
    var numberOfBands: Int = 5
    /** Center frequencies in Hz; Equalizer.getCenterFreq returns millihertz as on Android. */
    var centerFreqsHz: List<Int> = listOf(60, 230, 910, 3600, 14000)
    var minLevel: Int = -1500
    var maxLevel: Int = 1500
    var bassSupported: Boolean = true
    var virtSupported: Boolean = true
    val calls: MutableList<String> = ArrayList()

    fun reset() {
        eqFails = false
        bassFails = false
        virtFails = false
        numberOfBands = 5
        centerFreqsHz = listOf(60, 230, 910, 3600, 14000)
        minLevel = -1500
        maxLevel = 1500
        bassSupported = true
        virtSupported = true
        calls.clear()
    }
}

class Equalizer(priority: Int, session: Int) : AudioEffect() {
    private val sid = session

    init {
        if (FakeAudio.eqFails) throw IllegalStateException("fake equalizer unavailable")
    }

    val numberOfBands: Short get() = FakeAudio.numberOfBands.coerceIn(0, Short.MAX_VALUE.toInt()).toShort()

    fun getCenterFreq(band: Short): Int = (FakeAudio.centerFreqsHz.getOrNull(band.toInt()) ?: 0) * 1000

    val bandLevelRange: ShortArray
        get() = shortArrayOf(FakeAudio.minLevel.toShort(), FakeAudio.maxLevel.toShort())

    fun setEnabled(enabled: Boolean) {
        FakeAudio.calls.add("eq:$sid:enabled=$enabled")
    }

    fun setBandLevel(band: Short, level: Short) {
        FakeAudio.calls.add("eq:$sid:band=${band.toInt()}:level=${level.toInt()}")
    }

    fun release() {
        FakeAudio.calls.add("eq:$sid:release")
    }
}

class BassBoost(priority: Int, session: Int) : AudioEffect() {
    private val sid = session

    init {
        if (FakeAudio.bassFails) throw IllegalStateException("fake bassboost unavailable")
    }

    val strengthSupported: Boolean get() = FakeAudio.bassSupported

    fun setStrength(strength: Short) {
        if (!FakeAudio.bassSupported) throw IllegalStateException("bass strength unsupported")
        FakeAudio.calls.add("bass:$sid:strength=${strength.toInt()}")
    }

    fun setEnabled(enabled: Boolean) {
        FakeAudio.calls.add("bass:$sid:enabled=$enabled")
    }

    fun release() {
        FakeAudio.calls.add("bass:$sid:release")
    }
}

class Virtualizer(priority: Int, session: Int) : AudioEffect() {
    private val sid = session

    init {
        if (FakeAudio.virtFails) throw IllegalStateException("fake virtualizer unavailable")
    }

    val strengthSupported: Boolean get() = FakeAudio.virtSupported

    fun setStrength(strength: Short) {
        if (!FakeAudio.virtSupported) throw IllegalStateException("virtualizer strength unsupported")
        FakeAudio.calls.add("virt:$sid:strength=${strength.toInt()}")
    }

    fun setEnabled(enabled: Boolean) {
        FakeAudio.calls.add("virt:$sid:enabled=$enabled")
    }

    fun release() {
        FakeAudio.calls.add("virt:$sid:release")
    }
}
