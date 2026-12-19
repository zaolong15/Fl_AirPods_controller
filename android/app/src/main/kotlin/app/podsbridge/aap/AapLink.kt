package app.podsbridge.aap

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.bluetooth.BluetoothSocket as AndroidBluetoothSocket
import android.os.ParcelUuid
import app.podsbridge.shizuku.PrivilegedBluetooth
import app.podsbridge.shizuku.ShizukuBridge
import org.lsposed.hiddenapibypass.HiddenApiBypass
import java.io.OutputStream
import java.lang.reflect.InvocationTargetException
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/**
 * L2CAP PSM 0x1001 建链（从 legacy AapLink.kt 移植）。
 *
 * 与 legacy 的差异：读线程不再解析 AAP，而是把原始字节通过 onBytes 交给 Dart；
 * 因此「收到过回包」的判定放宽为「有过任意非空 read」（legacy 要求 parseAll 产出一个事件）。
 * 策略顺序、8 秒看门狗、握手顺序与 sleep、2200ms 确认窗口、日志文本均保持 legacy 一致。
 */
@SuppressLint("MissingPermission")
class AapLink(private val log: (String) -> Unit) {
    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var out: OutputStream? = null
    @Volatile private var closing = false
    @Volatile private var generation = 0L
    @Volatile private var firstEventAt = 0L

    private val sender = Executors.newSingleThreadExecutor { r -> Thread(r, "aap-sender").apply { isDaemon = true } }
    private val timer = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "aap-watchdog").apply { isDaemon = true } }

    /** 读到原始字节时回调（在 aap-reader 线程）。 */
    var onBytes: (ByteArray) -> Unit = {}

    /** 对端关闭 / 读取中断时回调（在 aap-reader 线程）；主动 close() 不触发。 */
    var onClosed: (String) -> Unit = {}

    val isConnected: Boolean get() = socket?.isConnected == true

    /** 本次连接实际走通的通道：NONE / SHIZUKU / REFLECTION。 */
    @Volatile
    var transport: String = "NONE"
        private set

    /** 握手后是否收到过至少一个回包。建链成功 ≠ 通道可用。 */
    @Volatile
    var verified: Boolean = false
        private set

    private fun unlockHiddenApi() {
        // 只放行蓝牙相关类；Android 17（API 37）实测可用。
        runCatching {
            HiddenApiBypass.addHiddenApiExemptions(
                "Landroid/bluetooth/BluetoothSocket;",
                "Landroid/bluetooth/BluetoothDevice;"
            )
        }.onFailure { log("HiddenApiBypass 失败: ${it.message}") }
    }

    private fun unwrap(t: Throwable): Throwable =
        if (t is InvocationTargetException) (t.targetException ?: t) else t

    /**
     * 用隐藏构造器创建 socket。优先用 HiddenApiBypass.newInstance（绕过非 SDK 接口拦截），
     * 失败且签名确实存在时再走普通反射并抛出真实异常；签名不存在返回 null 交给旧签名回退。
     */
    private fun newSocket(params: Array<Any?>, types: Array<Class<*>>): BluetoothSocket? {
        var firstError: Throwable? = null
        try {
            val sock = HiddenApiBypass.newInstance(AndroidBluetoothSocket::class.java, *params)
            if (sock is BluetoothSocket) return sock
        } catch (t: Throwable) {
            firstError = unwrap(t)
        }
        val exists = runCatching {
            AndroidBluetoothSocket::class.java.declaredConstructors.any { it.parameterTypes.contentEquals(types) }
        }.getOrDefault(false)
        if (!exists) return null
        try {
            val c = AndroidBluetoothSocket::class.java.getDeclaredConstructor(*types)
            c.isAccessible = true
            return c.newInstance(*params) as BluetoothSocket
        } catch (t: Throwable) {
            throw firstError ?: unwrap(t)
        }
    }

    /**
     * 直接用 BluetoothSocket 的隐藏构造器建立经典蓝牙 L2CAP（type=3）连接。
     *
     * 兼容两代签名：
     *  - Android <= 16：`(BluetoothDevice, int type, boolean auth, boolean encrypt, int port, ParcelUuid uuid[, boolean mitm, boolean min16DigitPin])`
     *  - Android 17+（API 37）：首位多出 `BluetoothAdapter`，即
     *    `(BluetoothAdapter, BluetoothDevice, int, boolean, boolean, int, ParcelUuid[, boolean, boolean])`
     *
     * Android 17 上 AirPods 的 AAP 通道必须安全（auth=true, encrypt=true）并携带 Apple 服务 UUID
     * `74ec2172-0bad-4d01-8f77-997b2be0722a`；传 null 或不安全通道会导致连上后立刻 EOF / read -1。
     */
    private fun ctor(
        d: BluetoothDevice,
        adapter: BluetoothAdapter?,
        secure: Boolean,
        mitm: Boolean = false,
        uuid: ParcelUuid? = null
    ): BluetoothSocket {
        val bool = Boolean::class.javaPrimitiveType!!
        val int = Int::class.javaPrimitiveType!!
        if (adapter != null) {
            val types: Array<Class<*>> = if (mitm) {
                arrayOf(
                    BluetoothAdapter::class.java, BluetoothDevice::class.java,
                    int, bool, bool, int, ParcelUuid::class.java, bool, bool
                )
            } else {
                arrayOf(
                    BluetoothAdapter::class.java, BluetoothDevice::class.java,
                    int, bool, bool, int, ParcelUuid::class.java
                )
            }
            val params: Array<Any?> = if (mitm) {
                arrayOf(adapter, d, 3, secure, secure, AapBytes.PSM, uuid, true, false)
            } else {
                arrayOf(adapter, d, 3, secure, secure, AapBytes.PSM, uuid)
            }
            newSocket(params, types)?.let { return it }
        }
        val legacyTypes: Array<Class<*>> = if (mitm) {
            arrayOf(
                BluetoothDevice::class.java, int, bool, bool, int, ParcelUuid::class.java, bool, bool
            )
        } else {
            arrayOf(BluetoothDevice::class.java, int, bool, bool, int, ParcelUuid::class.java)
        }
        val legacyParams: Array<Any?> = if (mitm) {
            arrayOf(d, 3, secure, secure, AapBytes.PSM, uuid, true, false)
        } else {
            arrayOf(d, 3, secure, secure, AapBytes.PSM, uuid)
        }
        newSocket(legacyParams, legacyTypes)?.let { return it }
        throw NoSuchMethodException("BluetoothSocket.<init> 无匹配签名（adapter=${adapter != null}, mitm=$mitm）")
    }

    private val aapUuid: ParcelUuid = ParcelUuid.fromString("74ec2172-0bad-4d01-8f77-997b2be0722a")

    /**
     * Android 17+ 在 BluetoothDevice 上提供经典 L2CAP 建 socket 方法：
     * `createL2capSocket(int)` / `createInsecureL2capSocket(int)`。
     * 注意：`createL2capChannel(int)` 是 LE CoC（TYPE_L2CAP_LE），不能承载 AirPods 的经典 AAP 通道，故不使用。
     * 仅在隐藏构造器不可用时兜底。
     */
    private fun deviceSocket(d: BluetoothDevice, secure: Boolean): BluetoothSocket {
        val names = if (secure) {
            arrayOf("createL2capSocket")
        } else {
            arrayOf("createInsecureL2capSocket")
        }
        var last: Throwable? = null
        for (name in names) {
            val method = runCatching {
                d.javaClass.getMethod(name, Int::class.javaPrimitiveType).apply { isAccessible = true }
            }.getOrNull() ?: runCatching {
                d.javaClass.getDeclaredMethod(name, Int::class.javaPrimitiveType).apply { isAccessible = true }
            }.getOrNull() ?: continue
            try {
                val sock = method.invoke(d, AapBytes.PSM) as? BluetoothSocket
                if (sock != null) return sock
            } catch (t: Throwable) {
                last = (t as? InvocationTargetException)?.targetException ?: t
            }
        }
        throw last ?: NoSuchMethodException("createL2capSocket(${AapBytes.PSM})")
    }

    /** 阻塞调用，请在后台线程执行。每种办法最多等 8 秒。 */
    fun connect(device: BluetoothDevice, adapter: BluetoothAdapter? = null): Boolean {
        close()
        closing = false
        firstEventAt = 0L
        verified = false
        transport = "NONE"
        val thisGeneration = generation
        unlockHiddenApi()
        val strategies = listOf<Triple<String, String, () -> BluetoothSocket>>(
            Triple("Shizuku 特权通道（shell 身份建 L2CAP）", "SHIZUKU") {
                PrivilegedBluetooth.openL2cap(device, AapBytes.PSM)
                    ?: throw IllegalStateException("Shizuku 通道不可用")
            },
            Triple("Android 17 隐藏构造器加密（adapter+UUID）", "REFLECTION") {
                ctor(device, adapter, true, mitm = false, uuid = aapUuid)
            },
            Triple("Android 17 隐藏构造器加密（MITM+UUID）", "REFLECTION") {
                ctor(device, adapter, true, mitm = true, uuid = aapUuid)
            },
            Triple("隐藏构造器 L2CAP 加密（旧系统）", "REFLECTION") { ctor(device, adapter, true) },
            Triple("隐藏构造器 L2CAP 加密（Android 16 MITM 旧签名）", "REFLECTION") {
                ctor(device, adapter, true, mitm = true)
            },
            Triple("隐藏构造器 L2CAP 不加密（旧系统）", "REFLECTION") { ctor(device, adapter, false) },
            Triple("设备 L2CAP 方法（Android 17 加密）", "REFLECTION") { deviceSocket(device, true) },
            Triple("设备 L2CAP 方法（Android 17 不加密）", "REFLECTION") { deviceSocket(device, false) },
        )
        for ((name, path, make) in strategies) {
            var current: BluetoothSocket? = null
            val t0 = System.currentTimeMillis()
            val watchdog = timer.schedule(Runnable {
                log("  超过 8 秒无响应，中止本次尝试")
                runCatching { current?.close() }
            }, 8, TimeUnit.SECONDS)
            try {
                log("尝试: $name")
                val sock = make()
                current = sock
                sock.connect()
                watchdog.cancel(false)
                socket = sock
                out = sock.outputStream
                startReader(sock, thisGeneration)
                handshake()
                // 建链成功不代表通道可用：等一个回包，等到才算这条通道真的活了。
                val confirmed = verify(2200)
                verified = confirmed
                transport = path
                if (path == "SHIZUKU") {
                    if (confirmed) PrivilegedBluetooth.markVerified() else PrivilegedBluetooth.markUnverified()
                }
                log(
                    if (confirmed) String.format(Locale.ROOT, "✓ %s 连接成功（PSM 0x%04X，通道已确认）", name, AapBytes.PSM)
                    else "△ $name 已建链，但 2.2s 内没有任何回包，通道未确认"
                )
                return true
            } catch (t: Throwable) {
                watchdog.cancel(false)
                val c = (t as? InvocationTargetException)?.targetException ?: t
                log("✗ $name（${System.currentTimeMillis() - t0}ms）: ${c.javaClass.simpleName}: ${c.message}")
                runCatching { current?.close() }
            }
        }
        return false
    }

    /** 阻塞等待首个回包；在连接线程上调用。 */
    private fun verify(timeoutMs: Long): Boolean {
        val deadline = System.currentTimeMillis() + timeoutMs
        while (System.currentTimeMillis() < deadline) {
            if (firstEventAt > 0L) return true
            Thread.sleep(40)
        }
        return false
    }

    private fun handshake() {
        send(AapBytes.HANDSHAKE)
        Thread.sleep(150)
        send(AapBytes.ENABLE_FEATURES)
        Thread.sleep(100)
        send(AapBytes.REQUEST_NOTIFICATIONS)
    }

    fun send(b: ByteArray) {
        val thisGeneration = generation
        sender.execute {
            if (thisGeneration != generation || closing) return@execute
            try {
                out?.write(b)
                out?.flush()
            } catch (t: Throwable) {
                log("发送失败: ${t.message}")
            }
        }
    }

    private fun startReader(s: BluetoothSocket, thisGeneration: Long) {
        Thread({
            val buf = ByteArray(4096)
            try {
                val inp = s.inputStream
                while (true) {
                    val n = inp.read(buf)
                    if (n < 0) break
                    if (n == 0) continue
                    if (firstEventAt == 0L) firstEventAt = System.currentTimeMillis()
                    onBytes(buf.copyOf(n))
                }
                if (!closing && generation == thisGeneration) onClosed("对端关闭了连接")
            } catch (t: Throwable) {
                if (!closing && generation == thisGeneration) onClosed("读取中断: ${t.message}")
            }
        }, "aap-reader").start()
    }

    fun close() {
        closing = true
        generation++
        runCatching { socket?.close() }
        socket = null
        out = null
    }

    fun diagnostics(device: BluetoothDevice): String = buildString {
        appendLine("设备：${runCatching { device.name }.getOrNull() ?: "未知"} / ${device.address}")
        appendLine("已配对：${runCatching { device.bondState == BluetoothDevice.BOND_BONDED }.getOrDefault(false)}")
        appendLine(String.format(Locale.ROOT, "传输：经典蓝牙 BR/EDR L2CAP，PSM 0x%04X", AapBytes.PSM))
        append(probe())
    }

    /** 列出系统里与 L2CAP 相关的隐藏接口签名，连接失败时把这段日志发回来就能针对性调整。 */
    fun probe(): String {
        unlockHiddenApi()
        return buildString {
            appendLine("== BluetoothSocket 构造器 ==")
            runCatching { BluetoothSocket::class.java.declaredConstructors.forEach { appendLine(it.toString()) } }
                .onFailure { appendLine("失败: ${it.message}") }
            appendLine("== BluetoothSocket TYPE_* ==")
            runCatching {
                BluetoothSocket::class.java.declaredFields.filter { it.name.startsWith("TYPE_") }.forEach {
                    it.isAccessible = true
                    appendLine("${it.name}=${runCatching { it.get(null) }.getOrNull()}")
                }
            }.onFailure { appendLine("失败: ${it.message}") }
            appendLine("== BluetoothDevice 中含 l2cap 的方法 ==")
            runCatching {
                BluetoothDevice::class.java.declaredMethods.filter { it.name.contains("l2cap", true) }
                    .forEach { appendLine(it.toString()) }
            }.onFailure { appendLine("失败: ${it.message}") }
            appendLine("== Shizuku ==")
            appendLine("状态：${ShizukuBridge.state().label}")
            appendLine("特权通道：${PrivilegedBluetooth.capabilityLabel()}")
            appendLine(runCatching { PrivilegedBluetooth.probe() }.getOrElse { "探测失败：${it.message}" })
        }
    }
}
