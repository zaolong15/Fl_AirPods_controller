package app.podsbridge.audio

import android.media.AudioManager
import android.media.ToneGenerator
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

/**
 * 响铃定位（从 legacy Ringer.kt 移植）。
 * 用最大媒体音量以 900ms 周期播放 700ms 的提示音，`seconds` 秒后自动停止。
 */
object RingerController {
    private var tone: ToneGenerator? = null
    private var timer: ScheduledExecutorService? = null

    @Synchronized
    fun start(seconds: Int = 12) {
        stop()
        val tg = runCatching { ToneGenerator(AudioManager.STREAM_MUSIC, 100) }.getOrNull() ?: return
        tone = tg
        val exec = Executors.newSingleThreadScheduledExecutor { r ->
            Thread(r, "pods-ringer").apply { isDaemon = true }
        }
        timer = exec
        exec.scheduleAtFixedRate({
            runCatching { tg.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 700) }
        }, 0, 900, TimeUnit.MILLISECONDS)
        exec.schedule({ stop() }, seconds.toLong(), TimeUnit.SECONDS)
    }

    @Synchronized
    fun stop() {
        timer?.shutdownNow()
        timer = null
        runCatching { tone?.stopTone() }
        runCatching { tone?.release() }
        tone = null
    }
}
