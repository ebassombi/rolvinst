package com.resistance.coldroomerppro

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbManager
import java.net.InetSocketAddress
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.Socket
import java.util.UUID

class MainActivity : FlutterFragmentActivity() {
    private val channelName = "com.coldroom.erp/printer"
    private val sppUuid = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "printBytes") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val transport = call.argument<String>("transport").orEmpty()
                val address = call.argument<String>("address").orEmpty()
                val bytes = call.argument<ByteArray>("bytes") ?: byteArrayOf()

                Thread {
                    try {
                        when (transport) {
                            "bluetooth" -> printBluetooth(address, bytes)
                            "tcpIp" -> printTcp(address, bytes)
                            "usb" -> printUsb(address, bytes)
                            else -> throw IllegalArgumentException("Unsupported printer transport: $transport")
                        }
                        runOnUiThread { result.success(null) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("PRINT_ERROR", e.message, null) }
                    }
                }.start()
            }
    }

    private fun printBluetooth(address: String, bytes: ByteArray) {
        val adapter = BluetoothAdapter.getDefaultAdapter()
            ?: throw IllegalStateException("Bluetooth is not available on this device")
        val device: BluetoothDevice = adapter.getRemoteDevice(address)
        val socket: BluetoothSocket = device.createRfcommSocketToServiceRecord(sppUuid)
        adapter.cancelDiscovery()
        socket.connect()
        try {
            socket.outputStream.write(bytes)
            socket.outputStream.flush()
            Thread.sleep(500)
        } finally {
            socket.close()
        }
    }

    private fun printTcp(address: String, bytes: ByteArray) {
        val parts = address.split(":", limit = 2)
        val host = parts.firstOrNull().orEmpty()
        val port = parts.getOrNull(1)?.toIntOrNull() ?: 9100
        require(host.isNotBlank()) { "Adresse IP imprimante invalide" }
        require(port in 1..65535) { "Port imprimante invalide" }
        Socket().use { socket ->
            socket.connect(InetSocketAddress(host, port), 5000)
            socket.soTimeout = 5000
            socket.getOutputStream().write(bytes)
            socket.getOutputStream().flush()
        }
    }

    private fun printUsb(address: String, bytes: ByteArray) {
        val manager = getSystemService(USB_SERVICE) as UsbManager
        val configured = address.trim()
        val device = manager.deviceList.values.firstOrNull { device ->
            configured.isNotBlank() && (configured == "${device.vendorId}:${device.productId}" || configured == device.deviceName)
        } ?: throw IllegalStateException("Imprimante USB configurée introuvable")
        if (!manager.hasPermission(device)) {
            throw IllegalStateException("Permission USB refusée ou non accordée pour cette imprimante")
        }
        val usbInterface = device.getInterface(0)
        val endpoint = (0 until usbInterface.endpointCount)
            .map { usbInterface.getEndpoint(it) }
            .firstOrNull { it.direction == UsbConstants.USB_DIR_OUT }
            ?: throw IllegalStateException("No USB output endpoint found")
        val connection = manager.openDevice(device)
            ?: throw IllegalStateException("Unable to open USB printer device")

        connection.claimInterface(usbInterface, true)
        try {
            val written = connection.bulkTransfer(endpoint, bytes, bytes.size, 3000)
            if (written < 0) {
                throw IllegalStateException("USB bulk transfer failed")
            }
        } finally {
            connection.releaseInterface(usbInterface)
            connection.close()
        }
    }
}
