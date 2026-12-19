package app.podsbridge.service

import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import app.podsbridge.platform.PlatformEvents

/**
 * 快速设置磁贴（从 legacy NcTileService.kt 移植）。
 *
 * 标签固定 "AirPods"，副标题与 active 状态由 Dart 通过 tileUpdate 写入缓存；
 * 点击时：有 Dart 订阅者 → 发 `tileClick` 事件；否则置 pendingClick，
 * Dart 启动后可用 `tileConsumePendingClick` 消费（避免重复触发）。
 * 与 legacy 一致，点击后 400ms 用缓存状态刷新一次磁贴（Dart 应在此窗口内 tileUpdate）。
 */
class NcTileService : TileService() {
    companion object {
        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var active: NcTileService? = null

        @Volatile
        private var connected = false

        @Volatile
        private var subtitle = "未连接"

        @Volatile
        private var pendingClick = false

        fun update(connected: Boolean, subtitle: String?) {
            this.connected = connected
            this.subtitle = subtitle?.takeIf { it.isNotEmpty() }
                ?: if (connected) "已连接" else "未连接"
            val service = active ?: return
            runOnMain { service.refresh() }
        }

        fun consumePendingClick(): Boolean {
            val value = pendingClick
            pendingClick = false
            return value
        }

        private fun runOnMain(block: () -> Unit) {
            if (Looper.myLooper() == Looper.getMainLooper()) block() else mainHandler.post { block() }
        }
    }

    override fun onStartListening() {
        active = this
        refresh()
    }

    override fun onStopListening() {
        if (active === this) active = null
    }

    override fun onClick() {
        if (PlatformEvents.hasSink()) {
            PlatformEvents.emit("tileClick", emptyMap())
        } else {
            pendingClick = true
        }
        mainHandler.postDelayed({ refresh() }, 400)
    }

    override fun onDestroy() {
        if (active === this) active = null
        super.onDestroy()
    }

    private fun refresh() {
        val tile = qsTile ?: return
        tile.label = "AirPods"
        tile.subtitle = subtitle
        tile.state = if (connected) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.updateTile()
    }
}
