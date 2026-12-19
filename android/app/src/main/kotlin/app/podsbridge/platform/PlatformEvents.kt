package app.podsbridge.platform

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel
import java.util.ArrayDeque

/**
 * `app.podsbridge/events` 的单路广播实现。
 *
 * EventChannel 只允许一个 EventSink；这里保证：
 * - 所有 sink 访问都在主线程；
 * - 没有订阅者（引擎未挂载 / Dart 尚未 listen）时事件进入有界队列；
 * - 下一次 onListen 时按顺序补发。
 */
object PlatformEvents {
    private const val MAX_QUEUE = 256
    private val mainHandler = Handler(Looper.getMainLooper())
    private val queue = ArrayDeque<Map<String, Any?>>()

    @Volatile
    private var sink: EventChannel.EventSink? = null

    fun hasSink(): Boolean = sink != null

    fun attachSink(newSink: EventChannel.EventSink?) {
        if (newSink == null) return
        runOnMain {
            sink = newSink
            while (queue.isNotEmpty()) {
                val next = queue.removeFirst()
                try {
                    newSink.success(next)
                } catch (_: Throwable) {
                    // 补发失败：放回队首，等下一次 attach 再试。
                    queue.addFirst(next)
                    break
                }
            }
        }
    }

    fun detachSink() {
        runOnMain { sink = null }
    }

    fun emit(type: String, payload: Map<String, Any?> = emptyMap()) {
        val event = LinkedHashMap<String, Any?>()
        event["type"] = type
        event.putAll(payload)
        runOnMain { deliver(event) }
    }

    private fun deliver(event: Map<String, Any?>) {
        val current = sink
        if (current == null) {
            enqueue(event)
            return
        }
        try {
            current.success(event)
        } catch (_: Throwable) {
            enqueue(event)
        }
    }

    private fun enqueue(event: Map<String, Any?>) {
        if (queue.size >= MAX_QUEUE) queue.removeFirst()
        queue.addLast(event)
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post { block() }
        }
    }
}
