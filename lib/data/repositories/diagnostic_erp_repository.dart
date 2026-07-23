import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';

class RapportStock {
  final List<String> anomalies;
  final List<String> corrections;

  const RapportStock({
    this.anomalies = const [],
    this.corrections = const [],
  });

  bool get ok => anomalies.isEmpty;
}

class _ResumeStock {
  final double vracKg;
  final double cartons;
  final double totalKg;
  final double valeur;

  const _ResumeStock({
    required this.vracKg,
    required this.cartons,
    required this.totalKg,
    required this.valeur,
  });

  double get cump => totalKg <= .000001 ? 0 : valeur / totalKg;
}

/// Moteur de diagnostic/réparation ERP reconstruit exclusivement depuis les
/// lots actifs. Les lots annulés, épuisés, retournés ou en quarantaine ne
/// doivent jamais gonfler le stock vendable d'un produit.
class DiagnosticErpRepository {
  final AppDatabase _db;

  DiagnosticErpRepository(this._db);

  double _r2(double value) => (value * 100).roundToDouble() / 100;
  double _positif(double? value) => (value ?? 0) < 0 ? 0 : (value ?? 0);

  _ResumeStock _resume(Iterable<LotsStockData> lots) {
    var vrac = 0.0;
    var cartons = 0.0;
    var total = 0.0;
    var valeur = 0.0;
    for (final lot in lots) {
      final kgVrac = _positif(lot.kgVracRestant);
      final nbCartons = _positif(lot.nbCartonsRestant);
      final format = _positif(lot.formatPackKg);
      final quantite = kgVrac + nbCartons * format;
      vrac += kgVrac;
      cartons += nbCartons;
      total += quantite;
      valeur += quantite * (lot.coutReelUnitaire ?? lot.prixUnitaire);
    }
    return _ResumeStock(
      vracKg: _r2(vrac),
      cartons: _r2(cartons),
      totalKg: _r2(total),
      valeur: valeur,
    );
  }

  Future<List<LotsStockData>> _lotsActifs(int produitId) =>
      (_db.select(_db.lotsStock)
            ..where(
              (lot) =>
                  lot.produitId.equals(produitId) &
                  lot.statut.equals('actif'),
            ))
          .get();

  Future<void> synchroniserProduit(int produitId) async {
    final resume = _resume(await _lotsActifs(produitId));
    await (_db.update(_db.produits)
          ..where((produit) => produit.id.equals(produitId)))
        .write(
      ProduitsCompanion(
        stock: Value(resume.vracKg),
        stockKg: Value(resume.vracKg),
        stockCartons: Value(resume.cartons),
        stockTotalKg: Value(resume.totalKg),
        cumpUnitaire: Value(resume.cump),
        prixAchat: Value(resume.cump),
      ),
    );
  }

  Future<void> _synchroniserStocksSansTransaction() async {
    final produits = await _db.select(_db.produits).get();
    for (final produit in produits) {
      await synchroniserProduit(produit.id);
    }
  }

  Future<void> synchroniserStocks() async {
    await _db.transaction(_synchroniserStocksSansTransaction);
  }

  Future<RapportStock> diagnostiquerStock() async {
    final anomalies = <String>[];
    await _db.delete(_db.diagnosticsErp).go();

    final produits = await _db.select(_db.produits).get();
    for (final produit in produits) {
      final lots = await _lotsActifs(produit.id);
      final resume = _resume(lots);
      if (lots.isEmpty && produit.stockTotalKg > .001) {
        anomalies.add(
          'Produit ${produit.nom} avec ${produit.stockTotalKg} kg de stock '
          'mais aucun lot actif.',
        );
      }
      if ((produit.stockKg - resume.vracKg).abs() > .01 ||
          (produit.stockCartons - resume.cartons).abs() > .01 ||
          (produit.stockTotalKg - resume.totalKg).abs() > .01) {
        anomalies.add(
          'Stock incohérent pour ${produit.nom}: produit='
          '${produit.stockKg} kg vrac/${produit.stockCartons} cartons/'
          '${produit.stockTotalKg} kg total, lots actifs='
          '${resume.vracKg} kg vrac/${resume.cartons} cartons/'
          '${resume.totalKg} kg total.',
        );
      }
      if (produit.stockKg < -.001 ||
          produit.stockCartons < -.001 ||
          produit.stockTotalKg < -.001) {
        anomalies.add('Stock négatif pour ${produit.nom}.');
      }
      if ((produit.cumpUnitaire - resume.cump).abs() > .01) {
        anomalies.add(
          'CUMP incohérent pour ${produit.nom}: enregistré='
          '${produit.cumpUnitaire}, calculé=${_r2(resume.cump)}.',
        );
      }
    }

    final lots = await _db.select(_db.lotsStock).get();
    for (final lot in lots) {
      final produit = await (_db.select(_db.produits)
            ..where((p) => p.id.equals(lot.produitId)))
          .getSingleOrNull();
      if (produit == null) {
        anomalies.add('Lot ${lot.reference} sans produit.');
      }
      final vrac = lot.kgVracRestant ?? 0;
      final cartons = lot.nbCartonsRestant ?? 0;
      if (lot.quantiteRestante < -.001 || vrac < -.001 || cartons < -.001) {
        anomalies.add('Lot ${lot.reference} avec quantité négative.');
      }
      final format = lot.formatPackKg ?? 0;
      if (cartons > .001 && format <= 0) {
        anomalies.add(
          'Lot ${lot.reference} avec cartons mais format invalide.',
        );
      }
      final attendu = _r2(
        _positif(lot.kgVracRestant) +
            _positif(lot.nbCartonsRestant) * _positif(lot.formatPackKg),
      );
      if ((lot.quantiteRestante - attendu).abs() > .01) {
        anomalies.add(
          'Lot ${lot.reference} incohérent: restant='
          '${lot.quantiteRestante}, compartiments=$attendu.',
        );
      }
      if (lot.statut == 'actif' && attendu <= .001) {
        anomalies.add(
          'Lot ${lot.reference} actif mais sans quantité disponible.',
        );
      }
      if (lot.statut == 'epuise' && attendu > .001) {
        anomalies.add(
          'Lot ${lot.reference} marqué épuisé avec $attendu kg restants.',
        );
      }
    }

    for (final message in anomalies) {
      await _db.into(_db.diagnosticsErp).insert(
            DiagnosticsErpCompanion(
              type: const Value('STOCK'),
              severite: const Value('CRITIQUE'),
              message: Value(message),
            ),
          );
    }
    return RapportStock(anomalies: anomalies);
  }

  Future<RapportStock> reparerStock() async {
    final corrections = <String>[];
    await _db.transaction(() async {
      final lots = await _db.select(_db.lotsStock).get();
      for (final lot in lots) {
        final format = _positif(lot.formatPackKg);
        final cartons = _positif(lot.nbCartonsRestant);
        final kg = _positif(
          lot.kgVracRestant ??
              (format <= 0 ? lot.quantiteRestante : 0),
        );
        final restant = _r2(kg + cartons * format);
        final statutCorrige = lot.statut == 'actif' && restant <= .001
            ? 'epuise'
            : lot.statut == 'epuise' && restant > .001
                ? 'actif'
                : lot.statut;
        if ((restant - lot.quantiteRestante).abs() > .001 ||
            (lot.kgVracRestant ?? 0) < 0 ||
            (lot.nbCartonsRestant ?? 0) < 0 ||
            statutCorrige != lot.statut) {
          corrections.add('Lot ${lot.reference} recalculé.');
          await (_db.update(_db.lotsStock)
                ..where((row) => row.id.equals(lot.id)))
              .write(
            LotsStockCompanion(
              quantiteRestante: Value(restant),
              kgVracRestant: Value(kg),
              nbCartonsRestant: Value(cartons),
              coutReelUnitaire: Value(
                lot.coutReelUnitaire ?? lot.prixUnitaire,
              ),
              statut: Value(statutCorrige),
            ),
          );
        }
      }
      await _synchroniserStocksSansTransaction();
    });
    final rapport = await diagnostiquerStock();
    return RapportStock(
      anomalies: rapport.anomalies,
      corrections: corrections,
    );
  }

  Future<List<String>> verifierIntegrite() async {
    final rapport = await diagnostiquerStock();
    if (rapport.anomalies.isNotEmpty) {
      throw AppException(
        'diagnostic.integrite',
        'Anomalies ERP détectées',
        rapport.anomalies.join('\n'),
      );
    }
    return rapport.anomalies;
  }
}

final diagnosticErpRepositoryProvider = Provider<DiagnosticErpRepository>(
  (ref) => DiagnosticErpRepository(ref.watch(databaseProvider)),
);
