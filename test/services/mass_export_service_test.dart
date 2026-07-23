import 'package:coldroom_erp_pro/core/services/mass_export_service.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late MassExportService service;

  setUp(() {
    db = createTestDb();
    service = MassExportService(db);
  });

  tearDown(() => db.close());

  test('calcule la fenêtre journalière pour un export JSON', () {
    final range = service.rangeFor(
      ExportPeriod.day,
      anchor: DateTime(2026, 6, 29, 15, 30),
    );

    expect(range.from, DateTime(2026, 6, 29));
    expect(range.to, DateTime(2026, 6, 30));
  });

  test('calcule la fenêtre hebdomadaire du lundi au lundi suivant', () {
    final range = service.rangeFor(
      ExportPeriod.week,
      anchor: DateTime(2026, 7, 2),
    );

    expect(range.from, DateTime(2026, 6, 29));
    expect(range.to, DateTime(2026, 7, 6));
  });

  test('calcule les fenêtres mensuelle et annuelle', () {
    final month = service.rangeFor(
      ExportPeriod.month,
      anchor: DateTime(2026, 12, 18),
    );
    final year = service.rangeFor(
      ExportPeriod.year,
      anchor: DateTime(2026, 12, 18),
    );

    expect(month.from, DateTime(2026, 12));
    expect(month.to, DateTime(2027));
    expect(year.from, DateTime(2026));
    expect(year.to, DateTime(2027));
  });
}
