import 'package:coldroom_erp_pro/core/printing/printer_config.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/parametres_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ParametresRepository repository;

  setUp(() {
    db = createTestDb();
    repository = ParametresRepository(db);
  });

  tearDown(() => db.close());

  test('persiste la configuration TPE dans la table paramètres', () async {
    const config = PrinterConfig(
      tpeMode: true,
      ticketWidth: TicketWidth.mm80,
      printerType: PrinterTransport.tcpIp,
      printerAddress: '192.168.1.20:9100',
    );

    await repository.writePrinterConfig(config);

    final loaded = await repository.printerConfig();
    expect(loaded.tpeMode, isTrue);
    expect(loaded.ticketWidth, TicketWidth.mm80);
    expect(loaded.printerType, PrinterTransport.tcpIp);
    expect(loaded.printerAddress, '192.168.1.20:9100');
    expect(loaded.charsPerLine, 48);
  });
}
