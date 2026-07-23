import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';
import '../../data/repositories/diagnostic_erp_repository.dart';
import '../../data/repositories/stats_repository.dart';
import 'backup_tables.dart';

class ImportProgress {
  final String etape;
  final int index;
  final int total;

  const ImportProgress({
    required this.etape,
    required this.index,
    required this.total,
  });

  double get fraction => total == 0 ? 0 : index / total;
}

class ImportResult {
  final Map<String, int> compteurs;

  const ImportResult(this.compteurs);

  int get total => compteurs.values.fold(0, (s, v) => s + v);
}

typedef ImportProgressCallback = void Function(ImportProgress progress);

/// Import JSON symétrique de l'export complet. Les colonnes sont découvertes
/// depuis le schéma SQLite actif afin que les nouvelles versions ne perdent
/// plus silencieusement les champs ajoutés.
class ImportService {
  final AppDatabase _db;

  ImportService(this._db);

  Future<Set<String>> _tablesExistantes() async {
    final rows = await _db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%'",
    ).get();
    return rows.map((r) => r.read<String>('name')).toSet();
  }

  Future<List<String>> _colonnes(String table) async {
    final rows = await _db.customSelect('PRAGMA table_info("$table")').get();
    return rows.map((r) => r.read<String>('name')).toList();
  }

  Future<ImportResult> importer(
    String source, {
    bool viderAvantImport = false,
    ImportProgressCallback? onProgress,
  }) async {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
        'La racine du fichier JSON doit être un objet.',
      );
    }

    final metadata = decoded['metadata'];
    if (metadata is Map) {
      final version = metadata['schemaVersion'];
      if (version is num && version.toInt() > _db.schemaVersion) {
        throw FormatException(
          'Cette sauvegarde utilise le schéma ${version.toInt()}, plus récent '
          'que le schéma local ${_db.schemaVersion}. Mettez l’application à jour.',
        );
      }
    }

    final rawRoot = decoded['tables'] is Map
        ? decoded['tables'] as Map
        : decoded;
    final root = rawRoot.map(
      (key, value) => MapEntry(_snakeCase(key.toString()), value),
    );
    final tablesExistantes = await _tablesExistantes();
    final tablesAImporter = backupTableOrder
        .where(
          (table) =>
              tablesExistantes.contains(table) && root[table] is List,
        )
        .toList();
    if (tablesAImporter.isEmpty) {
      throw const FormatException(
        'Aucune table ColdRoom reconnue dans le fichier JSON.',
      );
    }

    final compteurs = <String, int>{};
    await _db.customStatement('PRAGMA foreign_keys = OFF');
    try {
      await _db.transaction(() async {
        if (viderAvantImport) {
          onProgress?.call(
            const ImportProgress(
              etape: 'Nettoyage des données existantes',
              index: 0,
              total: 1,
            ),
          );
          for (final table in backupTableOrder.reversed) {
            if (tablesExistantes.contains(table)) {
              await _db.customStatement('DELETE FROM "$table"');
            }
          }
        }

        for (var index = 0; index < tablesAImporter.length; index++) {
          final table = tablesAImporter[index];
          onProgress?.call(
            ImportProgress(
              etape: 'Import $table',
              index: index,
              total: tablesAImporter.length,
            ),
          );
          final schemaColumns = await _colonnes(table);
          final rows = root[table] as List;
          var inserted = 0;

          for (final raw in rows) {
            if (raw is! Map) {
              throw FormatException(
                'Une ligne de $table n’est pas un objet JSON.',
              );
            }
            final normalizedRow = raw.map(
              (key, value) => MapEntry(_snakeCase(key.toString()), value),
            );
            final values = <String, dynamic>{};
            for (final column in schemaColumns) {
              if (!normalizedRow.containsKey(column)) continue;
              final rawValue = normalizedRow[column];
              values[column] = rawValue == null
                  ? null
                  : _normalize(table, column, rawValue);
            }
            if (values.isEmpty) {
              throw FormatException(
                'Aucune colonne reconnue pour une ligne de $table.',
              );
            }
            final columns = values.keys.toList();
            final placeholders = List.filled(columns.length, '?').join(', ');
            await _db.customStatement(
              'INSERT INTO "$table" '
              '(${columns.map((c) => '"$c"').join(', ')}) '
              'VALUES ($placeholders)',
              columns.map((c) => values[c]).toList(),
            );
            inserted++;
          }
          compteurs[table] = inserted;
        }

        // Le contrôle est exécuté AVANT la validation de la transaction :
        // toute incohérence provoque donc un rollback complet, sans laisser
        // une base partiellement importée.
        final violations =
            await _db.customSelect('PRAGMA foreign_key_check').get();
        if (violations.isNotEmpty) {
          throw FormatException(
            'Import annulé: ${violations.length} incohérence(s) de clés '
            'étrangères ont été détectées.',
          );
        }
      });
    } finally {
      await _db.customStatement('PRAGMA foreign_keys = ON');
    }

    await DiagnosticErpRepository(_db).synchroniserStocks();
    await StatsRepository(_db).reconstruire();
    onProgress?.call(
      ImportProgress(
        etape: 'Import terminé',
        index: tablesAImporter.length,
        total: tablesAImporter.length,
      ),
    );
    return ImportResult(compteurs);
  }

  dynamic _normalize(String table, String column, dynamic value) {
    if ((backupDateColumns[table] ?? const {}).contains(column)) {
      if (value is num) {
        // Accepte secondes et millisecondes, mais stocke toujours en secondes.
        final n = value.toInt();
        return n.abs() > 100000000000 ? n ~/ 1000 : n;
      }
      final date = DateTime.tryParse(value.toString());
      if (date == null) {
        throw FormatException('Date invalide pour $table.$column : $value');
      }
      return date.millisecondsSinceEpoch ~/ 1000;
    }
    if (value is bool) return value ? 1 : 0;
    return value;
  }

  String _snakeCase(String value) {
    if (value.contains('_')) return value.toLowerCase();
    return value
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m.group(1)}_${m.group(2)}',
        )
        .toLowerCase();
  }
}

final importServiceProvider = Provider<ImportService>(
  (ref) => ImportService(ref.watch(databaseProvider)),
);
