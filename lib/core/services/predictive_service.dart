import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';

class PrevisionProduit {
  final int produitId;
  final String produitNom;
  final double stock;
  final double consommationJournaliere;
  final int? joursAvantRupture;
  final double ventes7Jours;
  final double ventes30Jours;
  final double ventes90Jours;
  final bool anomalie;

  const PrevisionProduit({
    required this.produitId,
    required this.produitNom,
    required this.stock,
    required this.consommationJournaliere,
    required this.joursAvantRupture,
    required this.ventes7Jours,
    required this.ventes30Jours,
    required this.ventes90Jours,
    required this.anomalie,
  });
}

/// Modèle local déterministe (moyenne mobile pondérée + score d'écart).
class PredictiveService {
  final AppDatabase _db;

  PredictiveService(this._db);

  Future<List<PrevisionProduit>> previsions({int limite = 50}) async {
    final depuis = DateTime.now().subtract(const Duration(days: 90)).millisecondsSinceEpoch ~/ 1000;
    final rows = await _db.customSelect(
      '''SELECT p.id, p.nom, p.stock,
        COALESCE(SUM(CASE WHEN f.date >= ? THEN lf.quantite ELSE 0 END), 0.0) q7,
        COALESCE(SUM(CASE WHEN f.date >= ? THEN lf.quantite ELSE 0 END), 0.0) q30,
        COALESCE(SUM(CASE WHEN f.id IS NOT NULL THEN lf.quantite ELSE 0 END), 0.0) q90,
        COALESCE(SUM(CASE WHEN f.date >= ? THEN lf.quantite ELSE 0 END), 0.0) q1
      FROM produits p
      LEFT JOIN lignes_facture lf ON lf.produit_id = p.id
      LEFT JOIN factures f ON f.id = lf.facture_id AND f.statut IN ('payee', 'credit') AND f.date >= ?
      GROUP BY p.id ORDER BY p.stock ASC LIMIT ?''',
      variables: [
        Variable(DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000),
        Variable(DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch ~/ 1000),
        Variable(DateTime.now().subtract(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000),
        Variable(depuis),
        Variable(limite.clamp(1, 50).toInt()),
      ],
      readsFrom: {_db.produits, _db.factures, _db.lignesFacture},
    ).get();
    return rows.map((row) {
      final q7 = row.read<double>('q7');
      final q30 = row.read<double>('q30');
      final q90 = row.read<double>('q90');
      final q1 = row.read<double>('q1');
      final velocity = q7 / 7 * .6 + q30 / 30 * .3 + q90 / 90 * .1;
      final stock = row.read<double>('stock');
      final rupture = velocity <= 0 ? null : math.max(0, (stock / velocity).floor());
      final baseline = q30 / 30;
      return PrevisionProduit(
        produitId: row.read<int>('id'),
        produitNom: row.read<String>('nom'),
        stock: stock,
        consommationJournaliere: velocity,
        joursAvantRupture: rupture,
        ventes7Jours: velocity * 7,
        ventes30Jours: velocity * 30,
        ventes90Jours: velocity * 90,
        anomalie: baseline > 0 && q1 > baseline * 3,
      );
    }).toList(growable: false);
  }
}

final predictiveServiceProvider = Provider<PredictiveService>(
  (ref) => PredictiveService(ref.watch(databaseProvider)),
);
