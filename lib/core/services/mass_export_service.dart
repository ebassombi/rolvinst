import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';
import 'backup_tables.dart';

enum ExportPeriod { day, week, month, year }

extension ExportPeriodLabel on ExportPeriod {
  String get label => switch (this) {
        ExportPeriod.day => 'jour',
        ExportPeriod.week => 'semaine',
        ExportPeriod.month => 'mois',
        ExportPeriod.year => 'annee',
      };
}

class ExportDateRange {
  final DateTime from;
  final DateTime to;

  const ExportDateRange({required this.from, required this.to});
}

/// Export complet, paginé et directement ré-importable.
class MassExportService {
  static const int chunkSize = 5000;
  final AppDatabase _db;

  MassExportService(this._db);

  Stream<Uint8List> facturesCsv({DateTime? from, DateTime? to}) async* {
    yield Uint8List.fromList(
      utf8.encode('numero;client;total;paye;statut;date\n'),
    );
    var lastId = 0;
    while (true) {
      final clauses = <String>['id > ?'];
      final variables = <Variable<Object>>[Variable(lastId)];
      if (from != null) {
        clauses.add('date >= ?');
        variables.add(Variable(from.millisecondsSinceEpoch ~/ 1000));
      }
      if (to != null) {
        clauses.add('date < ?');
        variables.add(Variable(to.millisecondsSinceEpoch ~/ 1000));
      }
      final rows = await _db.customSelect(
        'SELECT id, numero, client_nom, total, paye, statut, date '
        'FROM factures WHERE ${clauses.join(' AND ')} '
        'ORDER BY id LIMIT $chunkSize',
        variables: variables,
        readsFrom: {_db.factures},
      ).get();
      if (rows.isEmpty) break;
      lastId = rows.last.read<int>('id');
      final serializable = rows
          .map(
            (row) => <Object?>[
              row.read<String>('numero'),
              row.readNullable<String>('client_nom'),
              row.read<double>('total'),
              row.read<double>('paye'),
              row.read<String>('statut'),
              row.read<int>('date'),
            ],
          )
          .toList(growable: false);
      yield await Isolate.run(() => _encoderCsv(serializable));
    }
  }

  ExportDateRange rangeFor(ExportPeriod period, {DateTime? anchor}) {
    final base = anchor ?? DateTime.now();
    final startOfDay = DateTime(base.year, base.month, base.day);
    final startOfWeek =
        startOfDay.subtract(Duration(days: startOfDay.weekday - 1));
    return switch (period) {
      ExportPeriod.day => ExportDateRange(
          from: startOfDay,
          to: startOfDay.add(const Duration(days: 1)),
        ),
      ExportPeriod.week => ExportDateRange(
          from: startOfWeek,
          to: startOfWeek.add(const Duration(days: 7)),
        ),
      ExportPeriod.month => ExportDateRange(
          from: DateTime(base.year, base.month),
          to: DateTime(base.year, base.month + 1),
        ),
      ExportPeriod.year => ExportDateRange(
          from: DateTime(base.year),
          to: DateTime(base.year + 1),
        ),
    };
  }

  Future<Set<String>> _tablesExistantes() async {
    final rows = await _db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%'",
    ).get();
    return rows.map((r) => r.read<String>('name')).toSet();
  }

  Future<File> exportJsonFile({
    required ExportPeriod period,
    DateTime? anchor,
  }) async {
    final range = rangeFor(period, anchor: anchor);
    final directory = await getTemporaryDirectory();
    final stamp = _compactDate(anchor ?? DateTime.now());
    final file = File(
      p.join(directory.path, 'coldroom_export_${period.label}_$stamp.json'),
    );
    final existing = await _tablesExistantes();
    final tables = backupTableOrder.where(existing.contains).toList();
    final sink = file.openWrite();
    try {
      // Toutes les tables sont lues dans une même transaction SQLite afin
      // que l'export JSON représente un instantané cohérent, même si une
      // vente ou un paiement est enregistré pendant la génération du fichier.
      await _db.transaction(() async {
        sink.write('{"metadata":');
        sink.write(
          jsonEncode({
            'application': 'ColdRoom ERP Pro',
            'format': 'coldroom-full-json-v2',
            'scope': 'full_database',
            'selectedPeriod': period.label,
            'from': range.from.toIso8601String(),
            'to': range.to.toIso8601String(),
            'generatedAt': DateTime.now().toIso8601String(),
            'schemaVersion': _db.schemaVersion,
          }),
        );
        sink.write(',"tables":{');
        var firstTable = true;
        for (final table in tables) {
          if (!firstTable) sink.write(',');
          firstTable = false;
          sink.write('${jsonEncode(table)}:[');
          var firstRow = true;
          await for (final row in _rowsForTable(table)) {
            if (!firstRow) sink.write(',');
            firstRow = false;
            sink.write(jsonEncode(row));
          }
          sink.write(']');
        }
        sink.write('}}');
      });
    } finally {
      await sink.flush();
      await sink.close();
    }
    return file;
  }

  Stream<Map<String, Object?>> _rowsForTable(String table) async* {
    var offset = 0;
    while (true) {
      final rows = await _db.customSelect(
        'SELECT * FROM "$table" LIMIT $chunkSize OFFSET $offset',
      ).get();
      if (rows.isEmpty) break;
      for (final row in rows) {
        yield row.data;
      }
      offset += rows.length;
    }
  }
}

String _compactDate(DateTime value) {
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '${year}${month}${day}_${hour}$minute';
}

Uint8List _encoderCsv(List<List<Object?>> rows) {
  String escape(Object? value) {
    final text = (value ?? '').toString().replaceAll('"', '""');
    return '"$text"';
  }

  final buffer = StringBuffer();
  for (final row in rows) {
    buffer.writeln(row.map(escape).join(';'));
  }
  return Uint8List.fromList(utf8.encode(buffer.toString()));
}

final massExportServiceProvider = Provider<MassExportService>(
  (ref) => MassExportService(ref.watch(databaseProvider)),
);
