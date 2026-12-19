package app.podsbridge.platform

import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context

/**
 * BLE 广播扫描（legacy BleBattery 的扫描侧端口）。
 *
 * 过滤条件与 legacy 一致：厂商 ID 0x004C，数据前缀 [0x07, 0x19]（掩码 [FF, FF]），
 * SCAN_MODE_LOW_POWER。命中后只把原始厂商数据与 rssi 交给 Dart；
 * 长度/首字节/rssi 阈值/去重/解码全部由 Dart core 负责（不在原生侧过滤）。
 */
@SuppressLint("MissingPermission")
object BleController {
    private var callback: ScanCallback? = null

    @Volatile
    private var appContext: Context? = null

    fun init(ctx: Context) {
        appContext = ctx.applicationContext
    }

    fun start() {
        if (callback != null) return
        val ctx = appContext ?: return
        val scanner = ctx.getSystemService(BluetoothManager::class.java)
            ?.adapter?.bluetoothLeScanner ?: return
        val filter = ScanFilter.Builder()
            .setManufacturerData(
                0x004C,
                byteArrayOf(0x07, 0x19),
                byteArrayOf(0xFF.toByte(), 0xFF.toByte())
            )
            .build()
        val settings = ScanSettings.Builder()
            .setScanMode(ScanSettings.SCAN_MODE_LOW_POWER)
            .build()
        val cb = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) = handle(result)

            override fun onScanFailed(errorCode: Int) {
                NativeLog.log("BLE 扫描失败: $errorCode")
                PlatformEvents.emit("bleScanFailed", mapOf("code" to errorCode))
            }
        }
        callback = cb
        runCatching { scanner.startScan(listOf(filter), settings, cb) }
            .onFailure {
                NativeLog.log("BLE 扫描无法启动: ${it.message}")
                callback = null
            }
    }

    fun stop() {
        val c = callback ?: return
        runCatching {
            appContext?.getSystemService(BluetoothManager::class.java)
                ?.adapter?.bluetoothLeScanner?.stopScan(c)
        }
        callback = null
    }

    private fun handle(r: ScanResult) {
        val d = r.scanRecord?.getManufacturerSpecificData(0x004C) ?: return
        val address = runCatching { r.device.address }.getOrNull()
        val name = r.scanRecord?.deviceName
            ?: runCatching { r.device.name }.getOrNull()
        val payload = LinkedHashMap<String, Any?>()
        payload["data"] = d.toUnsignedList()
        payload["rssi"] = r.rssi
        payload["address"] = address
        payload["name"] = name
        payload["seenAtMs"] = System.currentTimeMillis()
        PlatformEvents.emit("bleResult", payload)
    }
}
