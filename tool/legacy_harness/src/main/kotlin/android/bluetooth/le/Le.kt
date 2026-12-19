package android.bluetooth.le

/** Minimal JVM stand-ins for the BLE scan APIs used by ble/BleBattery.kt. */
open class ScanCallback {
    open fun onScanResult(callbackType: Int, result: ScanResult) = Unit

    open fun onScanFailed(errorCode: Int) = Unit
}

class ScanFilter private constructor(
    val manufacturerId: Int?,
    val manufacturerData: ByteArray?,
    val manufacturerDataMask: ByteArray?,
) {
    class Builder {
        private var id: Int? = null
        private var data: ByteArray? = null
        private var mask: ByteArray? = null

        fun setManufacturerData(manufacturerId: Int, data: ByteArray, mask: ByteArray?): Builder {
            this.id = manufacturerId
            this.data = data
            this.mask = mask
            return this
        }

        fun build(): ScanFilter = ScanFilter(id, data, mask)
    }
}

class ScanSettings private constructor(val scanMode: Int) {
    class Builder {
        private var mode: Int = SCAN_MODE_LOW_POWER

        fun setScanMode(mode: Int): Builder {
            this.mode = mode
            return this
        }

        fun build(): ScanSettings = ScanSettings(mode)
    }

    companion object {
        const val SCAN_MODE_LOW_POWER = 0
    }
}

class ScanRecord(private val manufacturerData: Map<Int, ByteArray> = emptyMap()) {
    fun getManufacturerSpecificData(manufacturerId: Int): ByteArray? = manufacturerData[manufacturerId]
}

class ScanResult(val scanRecord: ScanRecord?, val rssi: Int)

open class BluetoothLeScanner {
    open fun startScan(filters: List<ScanFilter>, settings: ScanSettings, callback: ScanCallback) = Unit

    open fun stopScan(callback: ScanCallback) = Unit
}
