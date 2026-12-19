package app.podsbridge.audio

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.audiofx.AudioEffect
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.Virtualizer
import android.os.Build
import app.podsbridge.platform.NativeLog
import app.podsbridge.platform.PlatformEvents

/**
 * 系统级音效宿主（从 legacy Effects.kt 抽出原生部分）。
 *
 * Dart 负责预设、插值、持久化与 UI；这里只维护每个音频会话的
 * Equalizer / BassBoost / Virtualizer 链，并按最近一次 fxApply 的配置应用。
 * 语义对齐 legacy：会话广播 OPEN→attach、其它→release；全失败时 session 0 记录
 * globalAttached=false，其余会话静默跳过；band 增益 clamp 到 [minMb, maxMb]。
 */
object EffectsController {
    private class Chain(val eq: Equalizer?, val bass: BassBoost?, val virt: Virtualizer?)

    private data class Config(
        val enabled: Boolean = false,
        val bands: List<Int> = emptyList(),
        val minMb: Int = -1500,
        val maxMb: Int = 1500,
        val bass: Int = 0,
        val virt: Int = 0,
    )

    private val lock = Any()
    private val chains = HashMap<Int, Chain>()

    @Volatile
    private var config = Config()

    @Volatile
    private var globalAttached: Boolean? = null

    private var receiverRegistered = false

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            val session = i.getIntExtra(AudioEffect.EXTRA_AUDIO_SESSION, -1)
            if (session < 0) return
            if (i.action == AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION) attach(session)
            else release(session)
        }
    }

    fun init(ctx: Context) {
        val app = ctx.applicationContext
        if (receiverRegistered) return
        val f = IntentFilter().apply {
            addAction(AudioEffect.ACTION_OPEN_AUDIO_EFFECT_CONTROL_SESSION)
            addAction(AudioEffect.ACTION_CLOSE_AUDIO_EFFECT_CONTROL_SESSION)
        }
        receiverRegistered = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                app.registerReceiver(receiver, f, Context.RECEIVER_EXPORTED)
            } else {
                app.registerReceiver(receiver, f)
            }
            true
        }.getOrElse {
            NativeLog.log("音效会话监听注册失败: ${it.message}")
            false
        }
    }

    /** 读取设备均衡器规格；若 session 0 已有链则复用，避免新建 Equalizer(0,0) 抢占控制权。 */
    fun probe(): Map<String, Any?> {
        val existing = synchronized(lock) { chains[0]?.eq }
        if (existing != null) {
            return runCatching {
                val n = existing.numberOfBands.toInt()
                val freqs = (0 until n).map { existing.getCenterFreq(it.toShort()) / 1000 }
                val r = existing.bandLevelRange
                val result = LinkedHashMap<String, Any?>()
                result["ok"] = true
                result["freqsHz"] = freqs
                result["minMb"] = r[0].toInt()
                result["maxMb"] = r[1].toInt()
                result
            }.getOrElse { probeFailure(it) }
        }
        return try {
            val e = Equalizer(0, 0)
            try {
                val n = e.numberOfBands.toInt()
                val freqs = (0 until n).map { e.getCenterFreq(it.toShort()) / 1000 }
                val r = e.bandLevelRange
                val result = LinkedHashMap<String, Any?>()
                result["ok"] = true
                result["freqsHz"] = freqs
                result["minMb"] = r[0].toInt()
                result["maxMb"] = r[1].toInt()
                result
            } finally {
                runCatching { e.release() }
            }
        } catch (t: Throwable) {
            probeFailure(t)
        }
    }

    private fun probeFailure(t: Throwable): Map<String, Any?> {
        NativeLog.log("均衡器探测失败: ${t.message}")
        val map = LinkedHashMap<String, Any?>()
        map["ok"] = false
        map["freqsHz"] = emptyList<Int>()
        map["minMb"] = -1500
        map["maxMb"] = 1500
        map["error"] = t.message ?: t.javaClass.simpleName
        return map
    }

    fun apply(
        enabled: Boolean,
        bands: List<Int>,
        minMb: Int,
        maxMb: Int,
        bass: Int,
        virt: Int
    ): Map<String, Any?> {
        val lo = minOf(minMb, maxMb)
        val hi = maxOf(minMb, maxMb)
        config = Config(enabled, bands, lo, hi, bass, virt)
        if (enabled && synchronized(lock) { !chains.containsKey(0) }) {
            attach(0)
        }
        applyAll()
        val sessions = synchronized(lock) { chains.size }
        val attached = globalAttached
        emitSessions(sessions, attached)
        val map = LinkedHashMap<String, Any?>()
        map["sessions"] = sessions
        map["globalAttached"] = attached
        return map
    }

    private fun attach(session: Int) {
        var added = false
        var changed = false
        synchronized(lock) {
            if (chains.containsKey(session)) return
            val eq = runCatching { Equalizer(0, session) }.getOrNull()
            val bass = runCatching { BassBoost(0, session) }.getOrNull()
            val virt = runCatching { Virtualizer(0, session) }.getOrNull()
            if (eq == null && bass == null && virt == null) {
                if (session == 0) {
                    globalAttached = false
                    changed = true
                }
            } else {
                chains[session] = Chain(eq, bass, virt)
                if (session == 0) globalAttached = true
                added = true
                changed = true
            }
        }
        if (added) applyTo(session)
        if (changed) {
            emitSessions(synchronized(lock) { chains.size }, globalAttached)
        }
    }

    private fun release(session: Int) {
        val removed = synchronized(lock) { chains.remove(session) }
        removed?.let { c ->
            runCatching { c.eq?.release() }
            runCatching { c.bass?.release() }
            runCatching { c.virt?.release() }
        }
        emitSessions(synchronized(lock) { chains.size }, globalAttached)
    }

    private fun applyTo(session: Int) {
        val s = config
        val c = synchronized(lock) { chains[session] } ?: return
        runCatching {
            c.eq?.let { eq ->
                eq.setEnabled(s.enabled)
                for (i in 0 until minOf(eq.numberOfBands.toInt(), s.bands.size)) {
                    eq.setBandLevel(i.toShort(), s.bands[i].coerceIn(s.minMb, s.maxMb).toShort())
                }
            }
        }
        runCatching {
            c.bass?.let { bass ->
                if (bass.strengthSupported) bass.setStrength(s.bass.toShort())
                bass.setEnabled(s.enabled && s.bass > 0)
            }
        }
        runCatching {
            c.virt?.let { virt ->
                if (virt.strengthSupported) virt.setStrength(s.virt.toShort())
                virt.setEnabled(s.enabled && s.virt > 0)
            }
        }
    }

    private fun applyAll() {
        val keys = synchronized(lock) { chains.keys.toList() }
        keys.forEach { applyTo(it) }
    }

    private fun emitSessions(sessions: Int, globalAttached: Boolean?) {
        val map = LinkedHashMap<String, Any?>()
        map["sessions"] = sessions
        map["globalAttached"] = globalAttached
        PlatformEvents.emit("fxSessions", map)
    }
}
