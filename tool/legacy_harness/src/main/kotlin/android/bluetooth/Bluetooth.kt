package android.bluetooth

import android.bluetooth.le.BluetoothLeScanner

/** Minimal JVM stand-ins for BluetoothManager / BluetoothAdapter used by ble/BleBattery.kt. */
class BluetoothManager(val adapter: BluetoothAdapter?)

class BluetoothAdapter(val bluetoothLeScanner: BluetoothLeScanner?)
