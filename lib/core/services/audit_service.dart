import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';

class AuditService {
  final AppDatabase _db;

  AuditService(this._db);

  Future<int> enregistrer({
    required String module,
    required String action,
    String? entite,
    Object? entiteId,
    Map<String, Object?> details = const {},
    String? utilisateur,
  }) =>
      _db.into(_db.journalActions).insert(
            JournalActionsCompanion(
              module: Value(module),
              action: Value(action),
              entite: Value(entite),
              entiteId: Value(entiteId?.toString()),
              detailsJson: Value(details.isEmpty ? null : jsonEncode(details)),
              utilisateur: Value(utilisateur),
            ),
          );

  Future<int> mettreEnCorbeille({
    required String table,
    required Object id,
    required Map<String, Object?> donnees,
    String? utilisateur,
    Duration retention = const Duration(days: 90),
  }) =>
      _db.into(_db.corbeille).insert(
            CorbeilleCompanion(
              tableNom: Value(table),
              clePrimaire: Value('$id'),
              donneesJson: Value(jsonEncode(donnees)),
              purgeApres: Value(DateTime.now().add(retention)),
              supprimePar: Value(utilisateur),
            ),
          );

  Stream<List<JournalAction>> watchRecent({int limit = 50}) =>
      (_db.select(_db.journalActions)
            ..orderBy([(row) => OrderingTerm.desc(row.date)])
            ..limit(limit.clamp(1, 50).toInt()))
          .watch();

  Future<int> purgerCorbeille() => (_db.delete(_db.corbeille)
        ..where((row) => row.purgeApres.isNotNull() & row.purgeApres.isSmallerThanValue(DateTime.now())))
      .go();
}

final auditServiceProvider = Provider<AuditService>(
  (ref) => AuditService(ref.watch(databaseProvider)),
);
