import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../database/providers.dart';

class EnterpriseKpis {
  final double chiffreAffaires;
  final double beneficeFacture;
  final double beneficeEncaisse;
  final double achats;
  final double pertes;
  final double depenses;
  final int factures;

  const EnterpriseKpis({
    this.chiffreAffaires = 0,
    this.beneficeFacture = 0,
    this.beneficeEncaisse = 0,
    this.achats = 0,
    this.pertes = 0,
    this.depenses = 0,
    this.factures = 0,
  });

  double get beneficeNet => beneficeFacture - pertes - depenses;
}

/// Accès O(nombre de jours) aux KPI, jamais O(nombre de transactions).
class StatsRepository {
  final AppDatabase _db;

  StatsRepository(this._db);

  String _key(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<EnterpriseKpis> kpis({required DateTime from, required DateTime to}) async {
    final row = await _db.customSelect(
      '''SELECT
        COALESCE(SUM(chiffre_affaires), 0.0) AS ca,
        COALESCE(SUM(benefice_facture), 0.0) AS benefice_facture,
        COALESCE(SUM(benefice_encaisse), 0.0) AS benefice_encaisse,
        COALESCE(SUM(achats), 0.0) AS achats,
        COALESCE(SUM(pertes), 0.0) AS pertes,
        COALESCE(SUM(depenses), 0.0) AS depenses,
        COALESCE(SUM(factures_count), 0) AS factures
      FROM stats_journalieres WHERE periode BETWEEN ? AND ?''',
      variables: [Variable(_key(from)), Variable(_key(to))],
      readsFrom: {_db.statsJournalieres},
    ).getSingle();
    return EnterpriseKpis(
      chiffreAffaires: row.read<double>('ca'),
      beneficeFacture: row.read<double>('benefice_facture'),
      beneficeEncaisse: row.read<double>('benefice_encaisse'),
      achats: row.read<double>('achats'),
      pertes: row.read<double>('pertes'),
      depenses: row.read<double>('depenses'),
      factures: row.read<int>('factures'),
    );
  }

  /// Flux réactif calculé EN DIRECT depuis les tables source (factures,
  /// lignes de facture, lots, produits) — jamais depuis le cache
  /// `stats_journalieres`, dont les écritures passent par des triggers SQL
  /// bruts que Drift ne peut pas observer automatiquement (section 13).
  ///
  /// Comme toutes les écritures sur factures/lignesFacture/lotsStock passent
  /// par l'API typée de Drift (`into().insert()`, `.update()`, `.write()`),
  /// ce flux se met à jour automatiquement après chaque vente, achat, perte
  /// ou dépense, sans bouton « Actualiser ».
  Stream<Map<String, dynamic>> watchDashboardSnapshot({required DateTime from, required DateTime to}) {
    final limitePeremption = DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch ~/ 1000;
    return _db.customSelect(
      '''SELECT
        (SELECT COALESCE(SUM(total), 0.0) FROM factures WHERE statut IN ('payee','credit') AND date BETWEEN ? AND ?) ca,
        (SELECT COALESCE(SUM(l.marge_brute), 0.0) FROM lignes_facture l JOIN factures f ON f.id = l.facture_id WHERE f.statut IN ('payee','credit') AND f.date BETWEEN ? AND ?) benefice_facture,
        (SELECT COALESCE(SUM(l.marge_brute), 0.0) FROM lignes_facture l JOIN factures f ON f.id = l.facture_id WHERE f.statut = 'payee' AND f.date BETWEEN ? AND ?) benefice_encaisse,
        (SELECT COALESCE(SUM(total), 0.0) FROM bons_achat WHERE statut != 'annule' AND date BETWEEN ? AND ?) achats,
        (SELECT COALESCE(SUM(valeur), 0.0) FROM pertes WHERE statut != 'annulee' AND date BETWEEN ? AND ?) pertes,
        (SELECT COALESCE(SUM(montant), 0.0) FROM depenses WHERE statut != 'annulee' AND date BETWEEN ? AND ?) depenses,
        (SELECT COUNT(*) FROM factures WHERE statut IN ('payee','credit') AND date BETWEEN ? AND ?) nb_factures,
        (SELECT COALESCE(SUM((COALESCE(kg_vrac_restant, 0) + COALESCE(nb_cartons_restant, 0) * COALESCE(format_pack_kg, 0)) * COALESCE(cout_reel_unitaire, prix_unitaire)), 0.0) FROM lots_stock WHERE statut = 'actif') valeur_stock,
        (SELECT COUNT(*) FROM produits p WHERE p.stock_total_kg <= p.seuil_alerte AND p.nom NOT LIKE '[ARCHIVÉ]%' AND EXISTS (SELECT 1 FROM lots_stock l WHERE l.produit_id = p.id)) produits_alerte,
        (SELECT COUNT(DISTINCT produit_id) FROM lots_stock WHERE statut = 'actif' AND quantite_restante > 0 AND date_peremption IS NOT NULL AND date_peremption <= ?) produits_perimes
      ''',
      variables: [
        Variable(_epoch(from)), Variable(_epoch(to)),
        Variable(_epoch(from)), Variable(_epoch(to)),
        Variable(_epoch(from)), Variable(_epoch(to)),
        Variable(_epoch(from)), Variable(_epoch(to)),
        Variable(_epoch(from)), Variable(_epoch(to)),
        Variable(_epoch(from)), Variable(_epoch(to)),
        Variable(_epoch(from)), Variable(_epoch(to)),
        Variable(limitePeremption),
      ],
      readsFrom: {_db.factures, _db.lignesFacture, _db.bonsAchat, _db.pertes, _db.depenses, _db.lotsStock, _db.produits},
    ).watch().map((rows) {
      final row = rows.first;
      return {
        'ventes': row.read<double>('ca'),
        'benefice_facture': row.read<double>('benefice_facture'),
        'benefice_encaisse': row.read<double>('benefice_encaisse'),
        'achats': row.read<double>('achats'),
        'pertes': row.read<double>('pertes'),
        'depenses': row.read<double>('depenses'),
        'nb_factures': row.read<int>('nb_factures'),
        'valeur_stock': row.read<double>('valeur_stock'),
        'produits_alerte_stock': row.read<int>('produits_alerte'),
        'produits_perimes': row.read<int>('produits_perimes'),
      };
    });
  }

  int _epoch(DateTime value) => value.millisecondsSinceEpoch ~/ 1000;

  /// Vérifie les agrégats et reconstruit si les totaux actifs divergent.
  Future<void> assurerInitialisees() => reparerCoherence();

  /// Auto-réparation sûre: normalise les dates Drift en secondes puis
  /// reconstruit les agrégats si les tables statistiques sont vides,
  /// classées en 1970 ou divergentes des sources actives (factures, achats,
  /// pertes, dépenses). Appelée après chaque mutation qui affecte les
  /// statistiques mais qu'aucun trigger SQL ne couvre (annulation d'achat,
  /// perte, dépense — section 12).
  Future<void> reparerCoherence() async {
    await _normaliserDatesSources();
    final row = await _db.customSelect(
      '''SELECT
        (SELECT COUNT(*) FROM stats_journalieres) stats,
        (SELECT COUNT(*) FROM factures WHERE statut IN ('payee','credit')) factures_actives,
        (SELECT COALESCE(SUM(total), 0.0) FROM factures WHERE statut IN ('payee','credit')) ca_source,
        (SELECT COALESCE(SUM(chiffre_affaires), 0.0) FROM stats_journalieres) ca_stats,
        (SELECT COALESCE(SUM(factures_count), 0) FROM stats_journalieres) count_stats,
        (SELECT COUNT(*) FROM stats_journalieres WHERE periode LIKE '1970-%') stats_1970,
        (SELECT COALESCE(SUM(total), 0.0) FROM bons_achat WHERE statut != 'annule') achats_source,
        (SELECT COALESCE(SUM(achats), 0.0) FROM stats_journalieres) achats_stats,
        (SELECT COALESCE(SUM(valeur), 0.0) FROM pertes WHERE statut != 'annulee') pertes_source,
        (SELECT COALESCE(SUM(pertes), 0.0) FROM stats_journalieres) pertes_stats,
        (SELECT COALESCE(SUM(montant), 0.0) FROM depenses WHERE statut != 'annulee') depenses_source,
        (SELECT COALESCE(SUM(depenses), 0.0) FROM stats_journalieres) depenses_stats,
        (SELECT COALESCE(SUM(l.marge_brute), 0.0) FROM lignes_facture l JOIN factures f ON f.id = l.facture_id WHERE f.statut IN ('payee','credit')) benefice_source,
        (SELECT COALESCE(SUM(benefice_facture), 0.0) FROM stats_journalieres) benefice_stats,
        (SELECT COALESCE(SUM(l.marge_brute), 0.0) FROM lignes_facture l JOIN factures f ON f.id = l.facture_id WHERE f.statut = 'payee') benefice_encaisse_source,
        (SELECT COALESCE(SUM(benefice_encaisse), 0.0) FROM stats_journalieres) benefice_encaisse_stats''',
      readsFrom: {_db.statsJournalieres, _db.factures, _db.bonsAchat, _db.pertes, _db.depenses},
    ).getSingle();
    final factures = row.read<int>('factures_actives');
    final missing = row.read<int>('stats') == 0 && factures > 0;
    final caDelta = (row.read<double>('ca_source') - row.read<double>('ca_stats')).abs();
    final countDelta = (factures - row.read<int>('count_stats')).abs();
    final achatsDelta = (row.read<double>('achats_source') - row.read<double>('achats_stats')).abs();
    final pertesDelta = (row.read<double>('pertes_source') - row.read<double>('pertes_stats')).abs();
    final depensesDelta = (row.read<double>('depenses_source') - row.read<double>('depenses_stats')).abs();
    final beneficeDelta = (row.read<double>('benefice_source') - row.read<double>('benefice_stats')).abs();
    final beneficeEncaisseDelta = (row.read<double>('benefice_encaisse_source') - row.read<double>('benefice_encaisse_stats')).abs();
    if (missing || row.read<int>('stats_1970') > 0 || caDelta > .01 || countDelta > 0 || achatsDelta > .01 || pertesDelta > .01 || depensesDelta > .01 || beneficeDelta > .01 || beneficeEncaisseDelta > .01) {
      await reconstruire();
    }
  }

  Future<void> _normaliserDatesSources() async {
    const tables = <String, List<String>>{
      'factures': ['date'],
      'bons_achat': ['date'],
      'pertes': ['date'],
      'depenses': ['date'],
      'produits': ['date_peremption', 'created_at'],
      'lots_stock': ['date_peremption', 'date_entree'],
      'lignes_facture': [],
      'stats_journalieres': ['updated_at'],
      'stats_hebdomadaires': ['updated_at'],
      'stats_mensuelles': ['updated_at'],
      'stats_annuelles': ['updated_at'],
    };
    for (final entry in tables.entries) {
      if (entry.value.isEmpty) continue;
      final columns = await _db.customSelect('PRAGMA table_info(${entry.key})').get();
      final existing = columns.map((row) => row.data['name'] as String).toSet();
      for (final column in entry.value) {
        if (!existing.contains(column)) continue;
        await _db.customStatement(
          'UPDATE ${entry.key} SET $column = CAST($column / 1000 AS INTEGER) '
          'WHERE $column IS NOT NULL AND $column > 100000000000',
        );
      }
    }
  }

  /// Reconstruit les agrégats en SQL. À exécuter après import/restauration.
  Future<void> reconstruire() async {
    await _db.transaction(() async {
      await _db.delete(_db.statsJournalieres).go();
      await _db.customStatement('''
        INSERT INTO stats_journalieres(
          periode, chiffre_affaires, benefice_facture, benefice_encaisse,
          achats, pertes, depenses, factures_count, updated_at)
        SELECT jours.periode,
          COALESCE(ventes.ca, 0), COALESCE(ventes.bf, 0),
          COALESCE(ventes.be, 0), COALESCE(achats.total, 0),
          COALESCE(pertes.total, 0), COALESCE(depenses.total, 0),
          COALESCE(ventes.nombre, 0), CAST(strftime('%s','now') AS INTEGER)
        FROM (
          SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode FROM factures
          UNION SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM bons_achat
          UNION SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM pertes
          UNION SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM depenses
        ) jours
        LEFT JOIN (
          SELECT vf.periode, vf.ca, vf.nombre,
            COALESCE(marges.bf, 0) bf, COALESCE(marges.be, 0) be
          FROM (
            SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode,
              SUM(total) ca, COUNT(*) nombre
            FROM factures WHERE statut IN ('payee', 'credit') GROUP BY periode
          ) vf
          LEFT JOIN (
            SELECT strftime('%Y-%m-%d', f.date, 'unixepoch', 'localtime') periode,
              SUM(l.marge_brute) bf,
              SUM(CASE WHEN f.statut = 'payee' THEN l.marge_brute ELSE 0 END) be
            FROM factures f JOIN lignes_facture l ON l.facture_id = f.id
            WHERE f.statut IN ('payee', 'credit') GROUP BY periode
          ) marges ON marges.periode = vf.periode
        ) ventes ON ventes.periode = jours.periode
        LEFT JOIN (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode,
          SUM(total) total FROM bons_achat WHERE statut != 'annule' GROUP BY periode) achats ON achats.periode = jours.periode
        LEFT JOIN (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode,
          SUM(valeur) total FROM pertes WHERE statut != 'annulee' GROUP BY periode) pertes ON pertes.periode = jours.periode
        LEFT JOIN (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode,
          SUM(montant) total FROM depenses WHERE statut != 'annulee' GROUP BY periode) depenses ON depenses.periode = jours.periode
      ''');
      await reconstruirePeriodes();
    });
  }

  Future<void> reconstruirePeriodes() async {
    await _reconstruireTable('stats_hebdomadaires', "strftime('%Y-W%W', periode)");
    await _reconstruireTable('stats_mensuelles', "substr(periode, 1, 7)");
    await _reconstruireTable('stats_annuelles', "substr(periode, 1, 4)");
  }

  Future<void> _reconstruireTable(String table, String expression) async {
    await _db.customStatement('DELETE FROM $table');
    await _db.customStatement('''INSERT INTO $table(
      periode, chiffre_affaires, benefice_facture, benefice_encaisse,
      achats, pertes, depenses, factures_count, updated_at)
      SELECT $expression, SUM(chiffre_affaires), SUM(benefice_facture),
        SUM(benefice_encaisse), SUM(achats), SUM(pertes), SUM(depenses),
        SUM(factures_count), MAX(updated_at)
      FROM stats_journalieres GROUP BY $expression''');
  }
}

final statsRepositoryProvider = Provider<StatsRepository>(
  (ref) => StatsRepository(ref.watch(databaseProvider)),
);
