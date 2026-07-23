import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'printer_config.dart';

class PrinterChannel {
  static const MethodChannel _channel = MethodChannel('com.coldroom.erp/printer');

  static Future<void> printBytes({
    required PrinterConfig config,
    required Uint8List bytes,
  }) async {
    if (Platform.isIOS) {
      throw UnsupportedError(
        'L’impression thermique ESC/POS native n’est pas encore disponible sur iOS. Utilisez l’impression PDF/AirPrint.',
      );
    }
    await _ensureRuntimePermissions(config);
    await _channel.invokeMethod<void>('printBytes', {
      'transport': config.printerType.name,
      'address': config.printerAddress.trim(),
      'width': config.ticketWidth == TicketWidth.mm58 ? 58 : 80,
      'bytes': bytes,
    });
  }

  static Future<void> _ensureRuntimePermissions(PrinterConfig config) async {
    if (config.printerType == PrinterTransport.bluetooth) {
      if (config.printerAddress.trim().isEmpty) {
        throw StateError('Imprimante Bluetooth non configurée.');
      }
      final statuses = await [Permission.bluetoothScan, Permission.bluetoothConnect].request();
      if (statuses.values.any((status) => status.isDenied || status.isPermanentlyDenied || status.isRestricted)) {
        throw StateError('Permission Bluetooth refusée.');
      }
    }
    if (config.printerType == PrinterTransport.usb && config.printerAddress.trim().isEmpty) {
      throw StateError('Imprimante USB non configurée.');
    }
  }
}
