/// Configuration persisted for the POS / TPE printing mode.
enum TicketWidth { mm58, mm80 }

/// Transport used by the thermal printer.
enum PrinterTransport { bluetooth, usb, tcpIp }

/// Immutable thermal-printer configuration.
class PrinterConfig {
  final bool tpeMode;
  final TicketWidth ticketWidth;
  final PrinterTransport printerType;
  final String printerAddress;

  const PrinterConfig({
    required this.tpeMode,
    required this.ticketWidth,
    required this.printerType,
    required this.printerAddress,
  });

  const PrinterConfig.defaults()
      : tpeMode = false,
        ticketWidth = TicketWidth.mm58,
        printerType = PrinterTransport.bluetooth,
        printerAddress = '';

  int get charsPerLine => ticketWidth == TicketWidth.mm58 ? 32 : 48;

  String get ticketWidthLabel => ticketWidth == TicketWidth.mm58 ? '58 mm' : '80 mm';

  String get printerTypeLabel => switch (printerType) {
        PrinterTransport.bluetooth => 'Bluetooth',
        PrinterTransport.usb => 'USB',
        PrinterTransport.tcpIp => 'Réseau TCP/IP',
      };
}

/// Labeled line to print on a thermal ticket.
class PrinterReceiptLine {
  final String nom;
  final double quantite;
  final double prixUnitaire;
  final double total;

  const PrinterReceiptLine({
    required this.nom,
    required this.quantite,
    required this.prixUnitaire,
    required this.total,
  });
}


/// Résultat non bloquant d'une tentative d'impression thermique.
class PrinterAttemptResult {
  final bool printed;
  final String message;
  final Object? error;

  const PrinterAttemptResult._({
    required this.printed,
    required this.message,
    this.error,
  });

  const PrinterAttemptResult.printed()
      : this._(printed: true, message: 'Facture imprimée sur imprimante thermique.');

  const PrinterAttemptResult.skipped(String message)
      : this._(printed: false, message: message);

  PrinterAttemptResult.failed(Object error)
      : this._(
          printed: false,
          message: 'Aucune imprimante thermique disponible. Vous pourrez imprimer la facture plus tard.',
          error: error,
        );
}
