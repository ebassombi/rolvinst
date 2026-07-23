import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';

class ArchiveResult {
  final int factures;
  final int achats;
  final int mouvements;
  final int pertes;
  final int depenses;

  const ArchiveResult({
    required this.factures,
    required this.achats,
    required this.mouvements,
    required this.pertes,
    required this.depenses,
  });

  int get total => factures + achats + mouvements + pertes + depenses;
}

class FactureHistorique {
  final int id;
  final String numero;
  final String? clientNom;
  final double total;
  final String statut;
  final DateTime date;
  final bool archivee;

  const FactureHistorique({
    required this.id,
    required this.numero,
    required this.clientNom,
    required this.total,
    required this.statut,
    required this.date,
    required this.archivee,
  });
}

/// Archive l'historique fermé dans une base SQLite séparée.
///
/// La copie respecte l'ensemble des dépendances d'une facture/d'un achat et
/// utilise des listes de colonnes explicites. L'archive reste ainsi compatible
/// lorsque le schéma principal reçoit de nouvelles colonnes.
class ArchiveService {
  static const int pageSize = 50;

  static const _tablesArchivees = <String>[
    'factures',
    'lignes_facture',
    'retours_clients',
    'consommations_lots',
    'client_payments',
    'invoice_versions',
    'invoice_audit_events',
    'credit_notes',
    'bons_achat',
    'lignes_achat',
    'supplier_payments',
    'lots_stock',
    'mouvements_stock',
    'stock_movements',
    'pertes',
    'depenses',
    'transferts_detail',
    'audit_log',
    'journal_actions',
    'accounting_entries',
  ];

  final AppDatabase _db;
  bool _attached = false;

  ArchiveService(this._db);

  Future<Set<String>> _mainTables() async {
    final rows = await _db.customSelect(
      "SELECT name FROM main.sqlite_master WHERE type='table' "
      "AND name NOT LIKE 'sqlite_%'",
    ).get();
    return rows.map((row) => row.read<String>('name')).toSet();
  }

  Future<List<QueryRow>> _columns(String schema, String table) {
    return _db.customSelect('PRAGMA $schema.table_info("$table")').get();
  }

  Future<void> _attach() async {
    if (_attached) return;
    final dir = await getApplicationDocumentsDirectory();
    final archivePath = p.join(dir.path, 'coldroom_archive.sqlite');
    await _db.customStatement('ATTACH DATABASE ? AS archive', [archivePath]);

    final mainTables = await _mainTables();
    for (final table in _tablesArchivees.where(mainTables.contains)) {
      await _assurerTableArchive(table);
    }
    if (mainTables.contains('factures')) {
      await _db.customStatement(
        'CREATE INDEX IF NOT EXISTS archive.idx_archive_factures_date '
        'ON factures(date DESC)',
      );
    }
    _attached = true;
  }

  Future<void> _assurerTableArchive(String table) async {
    await _db.customStatement(
      'CREATE TABLE IF NOT EXISTS archive."$table" AS '
      'SELECT * FROM main."$table" WHERE 0',
    );

    final mainColumns = await _columns('main', table);
    final archiveColumns = await _columns('archive', table);
    final archiveNames = archiveColumns
        .map((row) => row.read<String>('name'))
        .toSet();

    for (final row in mainColumns) {
      final name = row.read<String>('name');
      if (archiveNames.contains(name)) continue;
      final declaredType = row.readNullable<String>('type')?.trim();
      final sqlType = declaredType == null || declaredType.isEmpty
          ? 'BLOB'
          : declaredType;
      await _db.customStatement(
        'ALTER TABLE archive."$table" ADD COLUMN "$name" $sqlType',
      );
    }

    // Une ancienne version pouvait contenir des doublons car CREATE TABLE AS
    // ne conserve pas la clé primaire. On nettoie avant de poser l'index.
    final hasId = mainColumns.any((row) => row.read<String>('name') == 'id');
    if (hasId) {
      await _db.customStatement(
        'DELETE FROM archive."$table" WHERE rowid NOT IN '
        '(SELECT MIN(rowid) FROM archive."$table" GROUP BY id)',
      );
      await _db.customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS '
        'archive."idx_archive_${table}_id" ON "$table"(id)',
      );
    }
  }

  Future<ArchiveResult> archiver({DateTime? avantLe}) async {
    await _attach();
    final limite = avantLe ??
        DateTime(DateTime.now().year, DateTime.now().month - 24);
    final limiteSeconds = limite.millisecondsSinceEpoch ~/ 1000;
    final taskId = await _db.into(_db.tachesArchivage).insert(
          TachesArchivageCompanion(avantLe: Value(limite)),
        );

    try {
      late ArchiveResult result;
      await _db.transaction(() async {
        await _db.customStatement(
          'CREATE TEMP TABLE IF NOT EXISTS tmp_archive_factures '
          '(id INTEGER PRIMARY KEY)',
        );
        await _db.customStatement('DELETE FROM tmp_archive_factures');
        // Une créance ouverte ne doit jamais quitter la base opérationnelle.
        await _db.customStatement(
          'INSERT INTO tmp_archive_factures(id) '
          'SELECT id FROM factures '
          "WHERE date < ? AND statut IN ('payee', 'annulee')",
          [limiteSeconds],
        );

        final facturesCount = await _count(
          'factures',
          'id IN (SELECT id FROM tmp_archive_factures)',
        );

        // Enfants d'une facture, puis facture elle-même.
        await _copierPuisSupprimerSiExiste(
          'credit_notes',
          'facture_id IN (SELECT id FROM tmp_archive_factures)',
        );
        await _copierPuisSupprimerSiExiste(
          'invoice_audit_events',
          'facture_id IN (SELECT id FROM tmp_archive_factures)',
        );
        await _copierPuisSupprimerSiExiste(
          'invoice_versions',
          'facture_id IN (SELECT id FROM tmp_archive_factures)',
        );
        await _copierPuisSupprimerSiExiste(
          'client_payments',
          'facture_id IN (SELECT id FROM tmp_archive_factures)',
        );
        await _copierPuisSupprimerSiExiste(
          'retours_clients',
          'facture_id IN (SELECT id FROM tmp_archive_factures)',
        );
        await _copierPuisSupprimerSiExiste(
          'consommations_lots',
          'vente_id IN (SELECT id FROM tmp_archive_factures)',
        );
        await _copierPuisSupprimerSiExiste(
          'lignes_facture',
          'facture_id IN (SELECT id FROM tmp_archive_factures)',
        );
        await _copierPuisSupprimerSiExiste(
          'factures',
          'id IN (SELECT id FROM tmp_archive_factures)',
        );

        // Historique indépendant. Les lignes restent conservées dans
        // l'archive même lorsqu'elles référencent un produit/lot opérationnel.
        final mouvementsGeneriques = await _copierPuisSupprimerSiExiste(
          'mouvements_stock',
          'date < ?',
          [limiteSeconds],
        );
        final mouvementsErp = await _copierPuisSupprimerSiExiste(
          'stock_movements',
          'date < ?',
          [limiteSeconds],
        );
        final pertes = await _copierPuisSupprimerSiExiste(
          'pertes',
          'date < ?',
          [limiteSeconds],
        );
        final depenses = await _copierPuisSupprimerSiExiste(
          'depenses',
          'date < ?',
          [limiteSeconds],
        );
        await _copierPuisSupprimerSiExiste(
          'transferts_detail',
          'date < ?',
          [limiteSeconds],
        );
        await _copierPuisSupprimerSiExiste(
          'audit_log',
          'date < ?',
          [limiteSeconds],
        );
        await _copierPuisSupprimerSiExiste(
          'journal_actions',
          'date < ?',
          [limiteSeconds],
        );
        // Le grand livre comptable reste dans la base opérationnelle.
        // Supprimer des écritures uniquement sur critère d'âge pourrait
        // casser la traçabilité d'une créance ou d'une dette encore ouverte.

        // Lots épuisés et sans aucune référence encore opérationnelle.
        await _db.customStatement(
          'CREATE TEMP TABLE IF NOT EXISTS tmp_archive_lots '
          '(id INTEGER PRIMARY KEY)',
        );
        await _db.customStatement('DELETE FROM tmp_archive_lots');
        await _db.customStatement(
          '''INSERT INTO tmp_archive_lots(id)
          SELECT l.id FROM lots_stock l
          WHERE l.date_entree < ?
            AND COALESCE(l.quantite_restante, 0) <= 0
            AND COALESCE(l.nb_cartons_restant, 0) <= 0
            AND COALESCE(l.kg_vrac_restant, 0) <= 0
            AND NOT EXISTS (SELECT 1 FROM lignes_facture x WHERE x.lot_id = l.id)
            AND NOT EXISTS (SELECT 1 FROM retours_clients r
              WHERE r.lot_origine_id = l.id OR r.lot_destination_id = l.id)
            AND NOT EXISTS (SELECT 1 FROM consommations_lots c WHERE c.lot_id = l.id)
            AND NOT EXISTS (SELECT 1 FROM depenses d WHERE d.lot_id = l.id)
            AND NOT EXISTS (SELECT 1 FROM transferts_detail t WHERE t.lot_id = l.id)''',
          [limiteSeconds],
        );
        await _copierPuisSupprimerSiExiste(
          'lots_stock',
          'id IN (SELECT id FROM tmp_archive_lots)',
        );

        // Un achat n'est archivable que lorsqu'il n'est plus à crédit et
        // qu'aucun lot opérationnel ne le référence encore.
        await _db.customStatement(
          'CREATE TEMP TABLE IF NOT EXISTS tmp_archive_achats '
          '(id INTEGER PRIMARY KEY)',
        );
        await _db.customStatement('DELETE FROM tmp_archive_achats');
        await _db.customStatement(
          '''INSERT INTO tmp_archive_achats(id)
          SELECT b.id FROM bons_achat b
          WHERE b.date < ? AND b.statut != 'credit'
            AND NOT EXISTS (
              SELECT 1 FROM lots_stock l WHERE l.bon_achat_id = b.id
            )''',
          [limiteSeconds],
        );
        final achatsCount = await _count(
          'bons_achat',
          'id IN (SELECT id FROM tmp_archive_achats)',
        );
        await _copierPuisSupprimerSiExiste(
          'supplier_payments',
          'bon_achat_id IN (SELECT id FROM tmp_archive_achats)',
        );
        await _copierPuisSupprimerSiExiste(
          'lignes_achat',
          'bon_id IN (SELECT id FROM tmp_archive_achats)',
        );
        await _copierPuisSupprimerSiExiste(
          'bons_achat',
          'id IN (SELECT id FROM tmp_archive_achats)',
        );

        final violations =
            await _db.customSelect('PRAGMA foreign_key_check').get();
        if (violations.isNotEmpty) {
          throw StateError(
            'Archivage annulé: ${violations.length} relation(s) seraient '
            'devenues incohérentes.',
          );
        }

        result = ArchiveResult(
          factures: facturesCount,
          achats: achatsCount,
          mouvements: mouvementsGeneriques + mouvementsErp,
          pertes: pertes,
          depenses: depenses,
        );
      });

      await (_db.update(_db.tachesArchivage)
            ..where((row) => row.id.equals(taskId)))
          .write(
        TachesArchivageCompanion(
          statut: const Value('terminee'),
          lignesArchivees: Value(result.total),
          termineLe: Value(DateTime.now()),
        ),
      );
      return result;
    } catch (error) {
      await (_db.update(_db.tachesArchivage)
            ..where((row) => row.id.equals(taskId)))
          .write(
        TachesArchivageCompanion(
          statut: const Value('erreur'),
          erreur: Value('$error'),
          termineLe: Value(DateTime.now()),
        ),
      );
      rethrow;
    }
  }

  Future<int> _count(String table, String condition) async {
    final row = await _db.customSelect(
      'SELECT COUNT(*) AS total FROM main."$table" WHERE $condition',
    ).getSingle();
    return row.read<int>('total');
  }

  Future<int> _copierPuisSupprimerSiExiste(
    String table,
    String condition, [
    List<Object> variables = const [],
  ]) async {
    final mainTables = await _mainTables();
    if (!mainTables.contains(table)) return 0;

    final countRow = await _db.customSelect(
      'SELECT COUNT(*) AS total FROM main."$table" WHERE $condition',
      variables: variables.map((value) => Variable<Object>(value)).toList(),
    ).getSingle();
    final count = countRow.read<int>('total');
    if (count == 0) return 0;

    final mainColumns = await _columns('main', table);
    final archiveColumns = (await _columns('archive', table))
        .map((row) => row.read<String>('name'))
        .toSet();
    final common = mainColumns
        .map((row) => row.read<String>('name'))
        .where(archiveColumns.contains)
        .toList();
    if (common.isEmpty) {
      throw StateError('Aucune colonne commune pour archiver $table.');
    }
    final columnsSql = common.map((name) => '"$name"').join(', ');
    await _db.customStatement(
      'INSERT OR REPLACE INTO archive."$table" ($columnsSql) '
      'SELECT $columnsSql FROM main."$table" WHERE $condition',
      variables,
    );
    await _db.customStatement(
      'DELETE FROM main."$table" WHERE $condition',
      variables,
    );
    return count;
  }

  Future<List<FactureHistorique>> rechercherFactures({
    String recherche = '',
    int page = 0,
  }) async {
    await _attach();
    final motif = '%${recherche.trim()}%';
    final offset = page.clamp(0, 1 << 30).toInt() * pageSize;
    final rows = await _db.customSelect(
      '''SELECT id, numero, client_nom, total, statut, date, 0 AS archivee
      FROM main.factures WHERE numero LIKE ? OR COALESCE(client_nom, '') LIKE ?
      UNION ALL
      SELECT id, numero, client_nom, total, statut, date, 1 AS archivee
      FROM archive.factures WHERE numero LIKE ? OR COALESCE(client_nom, '') LIKE ?
      ORDER BY date DESC LIMIT ? OFFSET ?''',
      variables: [
        Variable(motif),
        Variable(motif),
        Variable(motif),
        Variable(motif),
        Variable(pageSize),
        Variable(offset),
      ],
    ).get();
    return rows
        .map(
          (row) => FactureHistorique(
            id: row.read<int>('id'),
            numero: row.read<String>('numero'),
            clientNom: row.readNullable<String>('client_nom'),
            total: row.read<num>('total').toDouble(),
            statut: row.read<String>('statut'),
            // Les DateTime Drift sont stockés en secondes Unix.
            date: DateTime.fromMillisecondsSinceEpoch(
              row.read<int>('date') * 1000,
            ),
            archivee: row.read<int>('archivee') == 1,
          ),
        )
        .toList(growable: false);
  }
}

final archiveServiceProvider = Provider<ArchiveService>(
  (ref) => ArchiveService(ref.watch(databaseProvider)),
);
