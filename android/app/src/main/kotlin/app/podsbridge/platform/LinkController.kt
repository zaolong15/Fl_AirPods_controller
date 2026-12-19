package app.podsbridge.platform

import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.content.Context
import app.podsbridge.aap.AapBytes
import app.podsbridge.aap.AapLink
import java.util.Locale
import java.util.concurrent.Executors

/**
 * AAP L2CAP 链路宿主：包装 AapLink，负责查找设备、重试、把字节/关闭转成 EventChannel 事件。
 * 业务状态（是否已连接、重试策略展示、日志文案）由 Dart 侧维护。
 */
@SuppressLint("MissingPermission")
object LinkController {
    private val worker = Executors.newSingleThreadExecutor { r ->
        Thread(r, "pods-link").apply { isDaemon = true }
    }

    private val link = AapLink { msg -> NativeLog.log(msg) }

    @Volatile
    private var appContext: Context? = null

    @Volatile
    private var connecting = false

    init {
        link.onBytes = { bytes ->
            PlatformEvents.emit("linkEvent", mapOf("bytes" to bytes.toUnsignedList()))
        }
        link.onClosed = { reason ->
            PlatformEvents.emit("linkClosed", mapOf("reason" to reason))
            PlatformEvents.emit(
                "linkConnection",
                mapOf("connected" to false, "transport" to "NONE", "verified" to false)
            )
        }
    }

    fun init(ctx: Context) {
        appContext = ctx.applicationContext
    }

    fun isConnected(): Boolean = link.isConnected

    fun send(bytes: ByteArray) {
        link.send(bytes)
    }

    fun close() {
        link.close()
        PlatformEvents.emit(
            "linkConnection",
            mapOf("connected" to false, "transport" to "NONE", "verified" to false)
        )
    }

    fun connect(address: String, attempts: Int, result: (Map<String, Any?>) -> Unit) {
        val app = appContext
        if (app == null) {
            result(failure("尚未初始化"))
            return
        }
        val adapter = app.getSystemService(BluetoothManager::class.java)?.adapter
        if (address.isBlank() || adapter == null) {
            result(failure("蓝牙不可用"))
            return
        }
        if (connecting) {
            result(
                mapOf(
                    "ok" to false,
                    "transport" to link.transport,
                    "verified" to link.verified,
                    "error" to "正在连接中"
                )
            )
            return
        }
        if (link.isConnected) {
            result(
                mapOf(
                    "ok" to true,
                    "transport" to link.transport,
                    "verified" to link.verified
                )
            )
            return
        }
        val device = try {
            adapter.getRemoteDevice(address)
        } catch (t: Throwable) {
            NativeLog.log("无效地址: ${t.message}")
            result(failure("无效地址: ${t.message}"))
            return
        }

        connecting = true
        worker.execute {
            var map: Map<String, Any?> = failure("未知错误")
            try {
                runCatching { adapter.cancelDiscovery() }
                var ok = false
                for (n in 1..attempts) {
                    if (n > 1) Thread.sleep(2500)
                    ok = link.connect(device, adapter)
                    if (ok) break
                    NativeLog.log("第 $n/$attempts 次连接失败")
                }
                if (ok) {
                    val name = runCatching { device.name }.getOrNull() ?: "AirPods"
                    Prefs.putStr("addr", address)
                    Prefs.putStr("name", name)
                    map = mapOf(
                        "ok" to true,
                        "transport" to link.transport,
                        "verified" to link.verified
                    )
                } else {
                    val diag = runCatching { link.diagnostics(device) }
                        .getOrElse { "诊断失败: ${it.message}" }
                    NativeLog.log("—— 设备与接口诊断 ——\n$diag")
                    map = failure("AACP 连接失败")
                }
            } catch (t: Throwable) {
                NativeLog.log("连接异常: ${t.javaClass.simpleName}: ${t.message}")
                map = failure(t.message ?: t.javaClass.simpleName)
            } finally {
                connecting = false
            }
            PlatformEvents.emit(
                "linkConnection",
                mapOf(
                    "connected" to (map["ok"] == true),
                    "transport" to (map["transport"] ?: "NONE"),
                    "verified" to (map["verified"] == true)
                )
            )
            result(map)
        }
    }

    private fun failure(error: String): Map<String, Any?> = mapOf(
        "ok" to false,
        "transport" to "NONE",
        "verified" to false,
        "error" to error
    )

    /** 诊断文本：格式与 legacy AapLink.diagnostics 一致；地址缺省时读 prefs `addr`。 */
    fun diagnostics(address: String?): String {
        val app = appContext
        val addr = address?.takeIf { it.isNotBlank() } ?: Prefs.str("addr", "")
        val device = if (app != null && addr.isNotBlank()) {
            runCatching {
                app.getSystemService(BluetoothManager::class.java)?.adapter?.getRemoteDevice(addr)
            }.getOrNull()
        } else null
        if (device != null) return link.diagnostics(device)
        return buildString {
            appendLine("设备：未知 / ${addr.ifEmpty { "未选择" }}")
            appendLine("已配对：false")
            appendLine(String.format(Locale.ROOT, "传输：经典蓝牙 BR/EDR L2CAP，PSM 0x%04X", AapBytes.PSM))
            append(link.probe())
        }
    }

    fun probe(): String = link.probe()
}
