package app.podsbridge.media

import android.content.ComponentName
import android.graphics.Bitmap
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.service.notification.NotificationListenerService
import androidx.palette.graphics.Palette
import app.podsbridge.platform.PlatformEvents
import app.podsbridge.platform.toUnsignedList
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * 读取系统媒体会话（从 legacy MediaListener.kt 移植）。
 *
 * 原生只负责 NotificationListenerService 绑定、MediaController 监听、封面降采样/PNG 与
 * Palette 取色；播放位置插值、主题等全部在 Dart。每次会话切换分配单调 sessionToken，
 * 取色是异步的，若期间会话已切换则丢弃旧结果（Dart 也会按 sessionToken 丢弃）。
 */
class MediaListenerService : NotificationListenerService() {

    companion object {
        @Volatile
        private var controller: MediaController? = null

        @Volatile
        private var currentSessionId: Int = 0

        private var nextSessionId: Int = 1

        @Volatile
        private var metadataGeneration: Int = 0

        private val bg = Executors.newSingleThreadExecutor { r ->
            Thread(r, "pods-media").apply { isDaemon = true }
        }

        fun toggle() {
            val c = controller ?: return
            val playing = c.playbackState?.state == PlaybackState.STATE_PLAYING
            runCatching { if (playing) c.transportControls.pause() else c.transportControls.play() }
        }

        fun next() {
            runCatching { controller?.transportControls?.skipToNext() }
        }

        fun prev() {
            runCatching { controller?.transportControls?.skipToPrevious() }
        }
    }

    private var msm: MediaSessionManager? = null

    private val sessionsChanged = MediaSessionManager.OnActiveSessionsChangedListener { list -> bind(list) }

    private val cb = object : MediaController.Callback() {
        override fun onMetadataChanged(metadata: MediaMetadata?) = pushMeta()
        override fun onPlaybackStateChanged(state: PlaybackState?) = pushState()
        override fun onSessionDestroyed() = clearMedia()
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        PlatformEvents.emit("mediaListenerConnected", mapOf("connected" to true))
        val m = getSystemService(MediaSessionManager::class.java) ?: return
        msm = m
        val t = ComponentName(this, MediaListenerService::class.java)
        runCatching { m.addOnActiveSessionsChangedListener(sessionsChanged, t) }
        bind(runCatching { m.getActiveSessions(t) }.getOrNull())
    }

    override fun onListenerDisconnected() {
        PlatformEvents.emit("mediaListenerConnected", mapOf("connected" to false))
        runCatching { msm?.removeOnActiveSessionsChangedListener(sessionsChanged) }
        detach()
        clearMedia()
        super.onListenerDisconnected()
    }

    override fun onDestroy() {
        PlatformEvents.emit("mediaListenerConnected", mapOf("connected" to false))
        runCatching { msm?.removeOnActiveSessionsChangedListener(sessionsChanged) }
        detach()
        clearMedia()
        super.onDestroy()
    }

    /** 优先接管正在播放的那一条，否则取第一条。 */
    private fun bind(list: List<MediaController>?) {
        val next = list?.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING }
            ?: list?.firstOrNull()
        if (next == null) {
            detach()
            clearMedia()
            return
        }
        if (next.sessionToken == controller?.sessionToken) {
            pushState()
            return
        }
        detach()
        controller = next
        currentSessionId = nextSessionId++
        runCatching { next.registerCallback(cb) }
        pushMeta()
        pushState()
    }

    private fun detach() {
        val old = controller ?: return
        runCatching { old.unregisterCallback(cb) }
        controller = null
    }

    private fun clearMedia() {
        metadataGeneration = metadataGeneration + 1
        PlatformEvents.emit("mediaCleared", emptyMap())
    }

    @Suppress("DEPRECATION")
    private fun pushMeta() {
        val c = controller ?: return
        val md = c.metadata ?: return
        metadataGeneration = metadataGeneration + 1
        val metaGen = metadataGeneration
        val title = md.getString(MediaMetadata.METADATA_KEY_TITLE)
            ?: md.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE) ?: ""
        val artist = md.getString(MediaMetadata.METADATA_KEY_ARTIST)
            ?: md.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST) ?: ""
        val duration = md.getLong(MediaMetadata.METADATA_KEY_DURATION)
        val art = md.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
            ?: md.getBitmap(MediaMetadata.METADATA_KEY_ART)
        val source = c.packageName
        val sessionId = currentSessionId
        if (art == null) {
            val payload = LinkedHashMap<String, Any?>()
            payload["title"] = title
            payload["artist"] = artist
            payload["durationMs"] = duration
            payload["source"] = source
            payload["artPngBytes"] = null
            payload["seedArgb"] = null
            payload["sessionToken"] = sessionId
            PlatformEvents.emit("mediaMetadata", payload)
            return
        }
        val tokenAtRequest = c.sessionToken
        bg.execute {
            val small = downscale(art)
            val rgb = runCatching {
                val p = Palette.from(small).clearFilters().generate()
                (p.vibrantSwatch ?: p.dominantSwatch ?: p.mutedSwatch)?.rgb
            }.getOrNull()
            val png = runCatching {
                val baos = ByteArrayOutputStream()
                if (small.compress(Bitmap.CompressFormat.PNG, 100, baos)) baos.toByteArray() else null
            }.getOrNull()
            // 切歌很快时，慢的取色结果不能覆盖新会话的封面（令牌/会话/元数据代次任一变化都丢弃）。
            if (controller?.sessionToken != tokenAtRequest ||
                currentSessionId != sessionId ||
                metadataGeneration != metaGen
            ) return@execute
            val payload = LinkedHashMap<String, Any?>()
            payload["title"] = title
            payload["artist"] = artist
            payload["durationMs"] = duration
            payload["source"] = source
            payload["artPngBytes"] = png?.toUnsignedList()
            payload["seedArgb"] = rgb?.let { it.toLong() and 0xFFFFFFFFL }
            payload["sessionToken"] = sessionId
            PlatformEvents.emit("mediaMetadata", payload)
        }
    }

    private fun pushState() {
        val ps = controller?.playbackState ?: return
        val payload = LinkedHashMap<String, Any?>()
        payload["playing"] = ps.state == PlaybackState.STATE_PLAYING
        payload["positionMs"] = ps.position.coerceAtLeast(0L)
        payload["updatedAtMs"] = System.currentTimeMillis()
        payload["speed"] = (ps.playbackSpeed.takeIf { s -> s > 0f } ?: 1f).toDouble()
        PlatformEvents.emit("mediaState", payload)
    }

    /** 封面只留 320px：足够 64dp 显示，内存占用降到千分之一量级。 */
    private fun downscale(src: Bitmap, max: Int = 320): Bitmap {
        val w = src.width
        val h = src.height
        if (w <= max && h <= max) return src
        val k = max.toFloat() / maxOf(w, h)
        return runCatching {
            Bitmap.createScaledBitmap(
                src,
                (w * k).toInt().coerceAtLeast(1),
                (h * k).toInt().coerceAtLeast(1),
                true
            )
        }.getOrDefault(src)
    }
}
