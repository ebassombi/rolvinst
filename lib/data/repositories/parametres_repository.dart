import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/exceptions/app_exception.dart';
import '../../core/services/backup_tables.dart';
import '../../core/printing/printer_config.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'diagnostic_erp_repository.dart';
import 'stats_repository.dart';

/// Repository paramètres DB clé/valeur et secrets chiffrés.
class ParametresRepository {
  final AppDatabase _db;
  final FlutterSecureStorage _secureStorage;

  ParametresRepository(
    this._db, {
    FlutterSecureStorage secureStorage = const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
    ),
  }) : _secureStorage = secureStorage;

  Future<T> _g<T>(String c, Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(c, 'Erreur paramètres', e);
    }
  }

  Future<String?> read(String cle) => _g(
        'param.read',
        () async => (await (_db.select(_db.parametres)
                  ..where((t) => t.cle.equals(cle)))
                .getSingleOrNull())
            ?.valeur,
      );

  Future<void> write(String cle, String valeur) => _g(
        'param.write',
        () async {
          await _db.into(_db.parametres).insertOnConflictUpdate(
                ParametresCompanion(cle: Value(cle), valeur: Value(valeur)),
              );
        },
      );

  Future<String> nomEntreprise() async =>
      await read('entreprise') ?? 'ColdRoom';

  Future<List<double>> formatsCarton() async {
    final raw = await read('formats_carton_kg') ?? '10,15,20';
    final formats = raw
        .split(',')
        .map((e) => double.tryParse(e.trim()))
        .whereType<double>()
        .where((e) => e > 0)
        .toSet()
        .toList()
      ..sort();
    return formats.isEmpty ? [10, 15, 20] : formats;
  }

  Future<void> writeFormatsCarton(List<double> formats) => write(
        'formats_carton_kg',
        (formats.where((e) => e > 0).toSet().toList()..sort())
            .map(
              (e) => e.toStringAsFixed(
                e.truncateToDouble() == e ? 0 : 1,
              ),
            )
            .join(','),
      );

  Future<String> devise() async => await read('devise') ?? 'FCFA';

  Future<void> writeAiKey(String key) => _g(
        'param.ai.write',
        () => _secureStorage.write(key: 'ai_key', value: key),
      );

  Future<String?> readAiKey() => _g(
        'param.ai.read',
        () => _secureStorage.read(key: 'ai_key'),
      );

  Future<PrinterConfig> printerConfig() async {
    final tpeMode = (await read('tpe_mode')) == '1';
    final ticketWidthValue = (await read('ticket_width'))?.trim();
    final ticketWidth = ticketWidthValue == '80'
        ? TicketWidth.mm80
        : TicketWidth.mm58;
    final printerTypeValue =
        (await read('printer_type'))?.trim().toLowerCase();
    final printerType = printerTypeValue == 'usb'
        ? PrinterTransport.usb
        : (printerTypeValue == 'tcp' ||
                printerTypeValue == 'tcpip' ||
                printerTypeValue == 'network')
            ? PrinterTransport.tcpIp
            : PrinterTransport.bluetooth;
    final printerAddress = await read('printer_address') ?? '';
    return PrinterConfig(
      tpeMode: tpeMode,
      ticketWidth: ticketWidth,
      printerType: printerType,
      printerAddress: printerAddress,
    );
  }

  Future<void> writePrinterConfig(PrinterConfig config) => _g(
        'param.printer.write',
        () async {
          await write('tpe_mode', config.tpeMode ? '1' : '0');
          await write(
            'ticket_width',
            config.ticketWidth == TicketWidth.mm80 ? '80' : '58',
          );
          await write('printer_type', config.printerType.name);
          await write('printer_address', config.printerAddress.trim());
        },
      );

  Future<File> databaseFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File(p.join(dir.path, 'coldroom.sqlite'));
  }

  String _sqlQuote(String value) => value.replaceAll("'", "''");

  Future<void> _verifierIntegrite(File file) async {
    final checkDb = AppDatabase.forTesting(NativeDatabase(file));
    try {
      final row = await checkDb.customSelect('PRAGMA integrity_check').getSingle();
      final valeur = row.data.values.first.toString().toLowerCase();
      if (valeur != 'ok') {
        throw AppException(
          'param.backup_corrompu',
          'Le fichier SQLite est invalide: $valeur',
        );
      }
    } finally {
      await checkDb.close();
    }
  }

  /// Crée un instantané SQLite cohérent. `VACUUM INTO` inclut les données
  /// présentes dans le WAL, contrairement à une simple copie du fichier.
  Future<File> sauvegarder() => _g('param.backup', () async {
        await _db.customStatement('PRAGMA wal_checkpoint(FULL)');
        final downloads = await getDownloadsDirectory() ??
            await getApplicationDocumentsDirectory();
        final dest = File(
          p.join(
            downloads.path,
            'coldroom-backup-${DateTime.now().millisecondsSinceEpoch}.sqlite',
          ),
        );
        if (await dest.exists()) await dest.delete();
        await _db.customStatement(
          "VACUUM INTO '${_sqlQuote(dest.path)}'",
        );
        await _verifierIntegrite(dest);
        await Share.shareXFiles(
          [XFile(dest.path)],
          text: 'Sauvegarde ColdRoom ERP Pro',
        );
        return dest;
      });

  Future<Set<String>> _tables(String schema) async {
    final rows = await _db.customSelect(
      "SELECT name FROM $schema.sqlite_master "
      "WHERE type='table' AND name NOT LIKE 'sqlite_%'",
    ).get();
    return rows.map((r) => r.read<String>('name')).toSet();
  }

  Future<List<String>> _colonnes(String schema, String table) async {
    final rows = await _db.customSelect(
      'PRAGMA $schema.table_info("$table")',
    ).get();
    return rows.map((r) => r.read<String>('name')).toList();
  }

  /// Restaure le contenu de la sauvegarde dans la connexion active. Le
  /// fichier ouvert par Drift n'est jamais remplacé sous ses pieds.
  Future<File?> restaurer() => _g('param.restore', () async {
        final pick = await FilePicker.platform.pickFiles(type: FileType.any);
        if (pick == null || pick.files.single.path == null) return null;

        final source = File(pick.files.single.path!);
        final tempDir = await getTemporaryDirectory();
        final candidate = File(
          p.join(
            tempDir.path,
            'coldroom-restore-${DateTime.now().millisecondsSinceEpoch}.sqlite',
          ),
        );
        await source.copy(candidate.path);
        await _verifierIntegrite(candidate);

        final alias = 'restore_db';
        await _db.customStatement(
          "ATTACH DATABASE '${_sqlQuote(candidate.path)}' AS $alias",
        );
        try {
          final versionRow = await _db
              .customSelect('PRAGMA $alias.user_version')
              .getSingle();
          final backupVersion =
              (versionRow.data['user_version'] as num?)?.toInt() ?? 0;
          if (backupVersion > _db.schemaVersion) {
            throw AppException(
              'param.restore_version_future',
              'Cette sauvegarde utilise le schéma $backupVersion, plus récent '
                  'que le schéma ${_db.schemaVersion} de cette application. '
                  'Mettez l’application à jour avant la restauration.',
            );
          }

          final currentTables = await _tables('main');
          final backupTables = await _tables(alias);
          const tablesReconstruites = {
            'stats_journalieres',
            'stats_hebdomadaires',
            'stats_mensuelles',
            'stats_annuelles',
            'diagnostics_erp',
          };
          const tablesTransitoires = <String>{};
          final tablesMetier = backupTableOrder
              .where(currentTables.contains)
              .toList(growable: false);
          final tablesACopier = tablesMetier
              .where(backupTables.contains)
              .where((table) => !tablesReconstruites.contains(table))
              .where((table) => !tablesTransitoires.contains(table))
              .toList(growable: false);

          const tablesIdentite = {'produits', 'factures', 'parametres'};
          if (!backupTables.containsAll(tablesIdentite)) {
            throw const AppException(
              'param.restore_format',
              "Le fichier sélectionné n'est pas une sauvegarde ColdRoom valide.",
            );
          }

          await _db.customStatement('PRAGMA foreign_keys = OFF');
          await _db.transaction(() async {
            // Une restauration complète doit aussi vider les tables absentes
            // d'une ancienne sauvegarde. Sinon des lignes appartenant à la
            // base courante survivraient et se mélangeraient aux données
            // restaurées. L'ordre inverse respecte en plus les dépendances si
            // les clés étrangères sont réactivées ultérieurement.
            for (final table in tablesMetier.reversed) {
              await _db.customStatement('DELETE FROM "$table"');
            }

            // Chaque table est copiée avec l'intersection exacte de ses
            // colonnes pour supporter les sauvegardes créées par une version
            // antérieure. Les statistiques/diagnostics sont reconstruits et
            // Les tables techniques obsolètes ne sont jamais restaurées.
            for (final table in tablesACopier) {
              final mainColumns = await _colonnes('main', table);
              final backupColumns = (await _colonnes(alias, table)).toSet();
              final columns =
                  mainColumns.where(backupColumns.contains).toList();
              if (columns.isEmpty) continue;
              final list = columns.map((c) => '"$c"').join(', ');
              await _db.customStatement(
                'INSERT INTO "$table" ($list) '
                'SELECT $list FROM $alias."$table"',
              );
            }

            // Le contrôle doit rester dans la transaction : toute relation
            // invalide provoque ainsi un rollback intégral, au lieu de laisser
            // une base partiellement restaurée.
            final violations =
                await _db.customSelect('PRAGMA foreign_key_check').get();
            if (violations.isNotEmpty) {
              throw AppException(
                'param.restore_fk',
                'La sauvegarde contient ${violations.length} incohérence(s) '
                    'de clés étrangères.',
              );
            }
          });
          await _db.customStatement('PRAGMA foreign_keys = ON');
          await DiagnosticErpRepository(_db).synchroniserStocks();
          await StatsRepository(_db).reconstruire();
          await _db.customStatement('PRAGMA wal_checkpoint(FULL)');
        } finally {
          await _db.customStatement('PRAGMA foreign_keys = ON');
          await _db.customStatement('DETACH DATABASE restore_db');
          if (await candidate.exists()) await candidate.delete();
        }
        return source;
      });
}

final parametresRepositoryProvider = Provider<ParametresRepository>(
  (ref) => ParametresRepository(ref.watch(databaseProvider)),
);
