export 'printer_config.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/parametres_repository.dart';
import 'escpos_printer_service.dart';
import 'pdf_printer_service.dart';
import 'printer_config.dart';

/// Abstraction unique pour l'impression des ventes.
abstract class PrinterService {
  Future<void> printSale({
    required String numero,
    required String entreprise,
    required String telephone,
    required String client,
    required DateTime date,
    required List<PrinterReceiptLine> lignes,
    required double total,
    String? adresse,
    String? qrCodeData,
  });

  /// Tente l'impression thermique sans jamais bloquer la facture validée.
  Future<PrinterAttemptResult> printThermalIfAvailable({
    required String numero,
    required String entreprise,
    required String telephone,
    required String client,
    required DateTime date,
    required List<PrinterReceiptLine> lignes,
    required double total,
    String? adresse,
    String? qrCodeData,
  });
}

/// Service applicatif qui bascule automatiquement entre TPE et PDF.
class AppPrinterService implements PrinterService {
  final ParametresRepository _parametres;
  final PdfPrinterService _pdfPrinterService;
  final EscPosPrinterService _escPosPrinterService;

  AppPrinterService(
    this._parametres,
    this._pdfPrinterService,
    this._escPosPrinterService,
  );

  Future<PrinterConfig> _config() => _parametres.printerConfig();

  @override
  Future<void> printSale({
    required String numero,
    required String entreprise,
    required String telephone,
    required String client,
    required DateTime date,
    required List<PrinterReceiptLine> lignes,
    required double total,
    String? adresse,
    String? qrCodeData,
  }) async {
    final config = await _config();
    if (config.tpeMode) {
      await _escPosPrinterService.printSale(
        config: config,
        numero: numero,
        entreprise: entreprise,
        telephone: telephone,
        client: client,
        date: date,
        lignes: lignes,
        total: total,
        adresse: adresse,
        qrCodeData: qrCodeData,
      );
      return;
    }
    await _pdfPrinterService.printSale(
      numero: numero,
      entreprise: entreprise,
      telephone: telephone,
      client: client,
      date: date,
      lignes: lignes,
      total: total,
      adresse: adresse,
      qrCodeData: qrCodeData,
    );
  }

  @override
  Future<PrinterAttemptResult> printThermalIfAvailable({
    required String numero,
    required String entreprise,
    required String telephone,
    required String client,
    required DateTime date,
    required List<PrinterReceiptLine> lignes,
    required double total,
    String? adresse,
    String? qrCodeData,
  }) async {
    final config = await _config();
    if (!config.tpeMode) {
      return const PrinterAttemptResult.skipped('Aucune imprimante thermique configurée. Vous pourrez imprimer la facture plus tard.');
    }
    if (config.printerAddress.trim().isEmpty) {
      return const PrinterAttemptResult.skipped('Adresse imprimante absente. Vous pourrez imprimer la facture plus tard.');
    }
    try {
      await _escPosPrinterService.printSale(
        config: config,
        numero: numero,
        entreprise: entreprise,
        telephone: telephone,
        client: client,
        date: date,
        lignes: lignes,
        total: total,
        adresse: adresse,
        qrCodeData: qrCodeData,
      );
      return const PrinterAttemptResult.printed();
    } catch (error) {
      return PrinterAttemptResult.failed(error);
    }
  }

}

final printerServiceProvider = Provider<PrinterService>((ref) {
  return AppPrinterService(
    ref.watch(parametresRepositoryProvider),
    PdfPrinterService(),
    EscPosPrinterService(),
  );
});
