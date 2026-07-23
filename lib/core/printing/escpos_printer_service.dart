import '../utils/formatters.dart';
import 'escpos_builder.dart';
import 'printer_channel.dart';
import 'printer_config.dart';

/// Impression ticket thermique ESC/POS.
class EscPosPrinterService {
  Future<void> printSale({
    required PrinterConfig config,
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
    final paper = config.ticketWidth == TicketWidth.mm58 ? PaperWidth.mm58 : PaperWidth.mm80;
    final builder = EscPosBuilder(paper).init();

    builder
      ..text(
        entreprise,
        align: EscPosAlign.center,
        bold: true,
        doubleHeight: true,
        doubleWidth: true,
      )
      ..text(telephone, align: EscPosAlign.center);

    if ((adresse ?? '').trim().isNotEmpty) {
      builder.text(adresse!.trim(), align: EscPosAlign.center);
    }

    builder
      ..hr()
      ..text('Ticket: $numero')
      ..text('Date: ${Fmt.dt(date)}')
      ..text('Client: $client')
      ..hr();

    for (final ligne in lignes) {
      builder
        ..text(_ellipsis(ligne.nom, config.charsPerLine), bold: true)
        ..row(
          '${_qty(ligne.quantite)} x ${Fmt.m(ligne.prixUnitaire)}',
          Fmt.m(ligne.total),
        );
    }

    builder
      ..hr()
      ..row('TOTAL', Fmt.m(total));

    if ((qrCodeData ?? '').trim().isNotEmpty) {
      builder
        ..feed(1)
        ..qrCode(qrCodeData!.trim());
    }

    builder
      ..feed(1)
      ..text('Merci pour votre confiance !', align: EscPosAlign.center)
      ..text('ColdRoom ERP Pro', align: EscPosAlign.center, underline: true)
      ..cut();

    await PrinterChannel.printBytes(config: config, bytes: builder.build());
  }

  String _ellipsis(String text, int maxChars) {
    final normalized = text.trim();
    if (normalized.length <= maxChars) return normalized;
    return '${normalized.substring(0, maxChars - 1).trimRight()}…';
  }

  String _qty(double value) => value == value.roundToDouble() ? value.toInt().toString() : value.toStringAsFixed(2);
}
