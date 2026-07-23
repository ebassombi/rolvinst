import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';

class DatabaseHealth {
  final int pageCount;
  final int freePages;
  final int pageSize;
  final int walBytes;
  final String integrity;

  const DatabaseHealth({
    required this.pageCount,
    required this.freePages,
    required this.pageSize,
    required this.walBytes,
    required this.integrity,
  });

  int get databaseBytes => pageCount * pageSize;
  double get fragmentation => pageCount == 0 ? 0 : freePages / pageCount;
}

/// Maintenance SQLite conçue pour être appelée hors des parcours critiques.
class DatabaseMaintenanceService {
  final AppDatabase _db;

  DatabaseMaintenanceService(this._db);

  Future<int> _pragmaInt(String pragma) async {
    final row = await _db.customSelect('PRAGMA $pragma').getSingle();
    return row.data.values.first as int? ?? 0;
  }

  Future<DatabaseHealth> health() async {
    final dir = await getApplicationDocumentsDirectory();
    final wal = File(p.join(dir.path, 'coldroom.sqlite-wal'));
    final integrityRow = await _db.customSelect('PRAGMA quick_check(1)').getSingle();
    return DatabaseHealth(
      pageCount: await _pragmaInt('page_count'),
      freePages: await _pragmaInt('freelist_count'),
      pageSize: await _pragmaInt('page_size'),
      walBytes: await wal.exists() ? await wal.length() : 0,
      integrity: '${integrityRow.data.values.first}',
    );
  }

  /// Checkpoint non bloquant; TRUNCATE n'est utilisé que lorsque le WAL grossit.
  Future<void> checkpointIntelligent({int truncateThresholdBytes = 64 * 1024 * 1024}) async {
    final state = await health();
    final mode = state.walBytes >= truncateThresholdBytes ? 'TRUNCATE' : 'PASSIVE';
    await _db.customSelect('PRAGMA wal_checkpoint($mode)').get();
  }

  Future<void> analyze() => _db.customStatement('ANALYZE');
  Future<void> reindex() => _db.customStatement('REINDEX');
  Future<void> optimize() => _db.customStatement('PRAGMA optimize=0x10002');

  /// VACUUM requiert un verrou exclusif et doit être lancé explicitement.
  Future<void> vacuum() async {
    await checkpointIntelligent(truncateThresholdBytes: 0);
    await _db.customStatement('VACUUM');
  }

  Future<void> maintenanceLegere() async {
    await checkpointIntelligent();
    await optimize();
    await analyze();
  }
}

final databaseMaintenanceProvider = Provider<DatabaseMaintenanceService>(
  (ref) => DatabaseMaintenanceService(ref.watch(databaseProvider)),
);
