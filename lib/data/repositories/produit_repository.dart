import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'diagnostic_erp_repository.dart';
import 'lot_repository.dart';

double prixVenteCartonActif(Produit p, {double? format}) {
  final f = (format ?? p.poidsParCarton).round();
  if (f == 10) return p.prix10kg ?? 0;
  if (f == 15) return p.prix15kg ?? 0;
  return p.prix10kg ?? p.prix15kg ?? 0;
}

/// Repository des produits, alertes et mouvements de stock.
class ProduitRepository {
  final AppDatabase _db;
  ProduitRepository(this._db);

  T _guardSync<T>(String code, T Function() run) {
    try { return run(); } catch (e) { throw AppException(code, 'Erreur produit', e); }
  }
  Future<T> _guard<T>(String code, Future<T> Function() run) async {
    try {
      return await run();
    } on AppException {
      rethrow;
    } catch (e) {
      throw AppException(code, 'Erreur produit', e);
    }
  }

  /// Observe tous les produits triés par nom.
  Stream<List<Produit>> watchAll() => _guardSync(
        'produit.watch',
        () => (_db.select(_db.produits)
              ..where((t) => t.nom.like('[ARCHIVÉ]%').not())
              ..orderBy([(t) => OrderingTerm.asc(t.nom)]))
            .watch(),
      );

  /// Recherche un produit par identifiant.
  Future<Produit?> findById(int id) => _guard(
        'produit.find',
        () => (_db.select(_db.produits)
              ..where((t) => t.id.equals(id) & t.nom.like('[ARCHIVÉ]%').not()))
            .getSingleOrNull(),
      );

  double _r2(double value) => (value * 100).roundToDouble() / 100;

  double _positive(double value) => value > 0 ? value : 0;

  Future<void> _synchroniser(int produitId) =>
      DiagnosticErpRepository(_db).synchroniserProduit(produitId);

  Future<int> _creerLotAjustement({
    required Produit produit,
    required double kgVrac,
    required double nbCartons,
    required String reference,
    double? coutKg,
    double? formatKg,
  }) async {
    final format = (formatKg ?? produit.poidsParCarton) > 0
        ? (formatKg ?? produit.poidsParCarton)
        : 1.0;
    final vrac = _r2(_positive(kgVrac));
    final cartons = _r2(_positive(nbCartons));
    final total = _r2(vrac + cartons * format);
    if (total <= 0) {
      throw const AppException(
        'produit.ajustement_nul',
        'La quantité à ajouter doit être positive.',
      );
    }
    final cout = _positive(
      coutKg ??
          (produit.cumpUnitaire > 0
              ? produit.cumpUnitaire
              : produit.prixAchat),
    );
    final prixCarton = prixVenteCartonActif(produit, format: format);
    final now = DateTime.now().microsecondsSinceEpoch;
    final id = await _db.into(_db.lotsStock).insert(
          LotsStockCompanion(
            produitId: Value(produit.id),
            reference: Value('${reference.trim().isEmpty ? 'AJUSTEMENT' : reference}-$now'),
            quantiteInitiale: Value(total),
            quantiteRestante: Value(total),
            prixUnitaire: Value(cout),
            prixAchatCarton: Value(cout * format),
            coutReelUnitaire: Value(cout),
            formatPackKg: Value(format),
            nbCartonsInitial: Value(cartons),
            nbCartonsRestant: Value(cartons),
            kgVracRestant: Value(vrac),
            fraisAnnexes: const Value(0),
            prixGrosPack: Value(prixCarton > 0 ? prixCarton : null),
            poidsDemiPackKg: Value(format / 2),
            prixDemiPack: Value(prixCarton > 0 ? prixCarton / 2 : null),
            prixDetailKg: Value(produit.prixVente > 0 ? produit.prixVente : null),
            cleLot: Value('AJUSTEMENT|${produit.id}|$now'),
            statut: const Value('actif'),
          ),
        );
    await _synchroniser(produit.id);
    return id;
  }

  Future<void> _retirerKgFefo(int produitId, double quantiteKg) async {
    var restant = _r2(quantiteKg);
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) &
              lot.statut.equals('actif') &
              lot.quantiteRestante.isBiggerThanValue(0))
          ..orderBy(LotRepository.fefoOrdering))
        .get();
    final disponible = lots.fold<double>(0, (total, lot) {
      final format = _positive(lot.formatPackKg ?? 0);
      return total +
          _positive(lot.kgVracRestant ?? 0) +
          _positive(lot.nbCartonsRestant ?? 0) * format;
    });
    if (disponible + .000001 < restant) {
      throw AppException(
        'produit.stock_negatif',
        'Stock insuffisant : demandé ${restant.toStringAsFixed(2)} kg, '
            'disponible ${disponible.toStringAsFixed(2)} kg.',
      );
    }

    for (final lot in lots) {
      if (restant <= .000001) break;
      final format = _positive(lot.formatPackKg ?? 0);
      var cartons = _positive(lot.nbCartonsRestant ?? 0);
      var vrac = _positive(lot.kgVracRestant ?? 0);

      if (vrac + .000001 < restant && cartons > 0 && format > 0) {
        final manque = restant - vrac;
        final aOuvrir = (manque / format)
            .ceilToDouble()
            .clamp(0.0, cartons)
            .toDouble();
        cartons = _r2(cartons - aOuvrir);
        vrac = _r2(vrac + aOuvrir * format);
      }
      if (vrac <= .000001) continue;

      final pris = restant < vrac ? restant : vrac;
      final nouveauVrac = _r2(vrac - pris);
      final nouvelleQte = _r2(nouveauVrac + cartons * format);
      await (_db.update(_db.lotsStock)
            ..where((row) => row.id.equals(lot.id)))
          .write(
        LotsStockCompanion(
          kgVracRestant: Value(nouveauVrac),
          nbCartonsRestant: Value(cartons),
          quantiteRestante: Value(nouvelleQte),
          statut: Value(nouvelleQte <= .000001 ? 'epuise' : 'actif'),
        ),
      );
      restant = _r2(restant - pris);
    }
    await _synchroniser(produitId);
  }

  Future<void> _retirerCartonsFefo({
    required int produitId,
    required double nbCartons,
    required double formatKg,
  }) async {
    var restant = _r2(nbCartons);
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) &
              lot.statut.equals('actif') &
              lot.nbCartonsRestant.isBiggerThanValue(0) &
              lot.formatPackKg.equals(formatKg))
          ..orderBy(LotRepository.fefoOrdering))
        .get();
    final disponible = lots.fold<double>(
      0,
      (total, lot) => total + _positive(lot.nbCartonsRestant ?? 0),
    );
    if (disponible + .000001 < restant) {
      throw AppException(
        'produit.stock_negatif',
        'Cartons de ${formatKg.toStringAsFixed(2)} kg insuffisants : '
            'demandé ${restant.toStringAsFixed(2)}, '
            'disponible ${disponible.toStringAsFixed(2)}.',
      );
    }

    for (final lot in lots) {
      if (restant <= .000001) break;
      final dispo = _positive(lot.nbCartonsRestant ?? 0);
      final pris = restant < dispo ? restant : dispo;
      final cartonsApres = _r2(dispo - pris);
      final vrac = _positive(lot.kgVracRestant ?? 0);
      final nouvelleQte = _r2(vrac + cartonsApres * formatKg);
      await (_db.update(_db.lotsStock)
            ..where((row) => row.id.equals(lot.id)))
          .write(
        LotsStockCompanion(
          nbCartonsRestant: Value(cartonsApres),
          quantiteRestante: Value(nouvelleQte),
          statut: Value(nouvelleQte <= .000001 ? 'epuise' : 'actif'),
        ),
      );
      restant = _r2(restant - pris);
    }
    await _synchroniser(produitId);
  }

  Future<void> _journaliserAjustement({
    required Produit avant,
    required double quantiteKg,
    required String type,
    required String reference,
    required double coutKg,
  }) async {
    final apres = await (_db.select(_db.produits)
          ..where((row) => row.id.equals(avant.id)))
        .getSingle();
    await _db.into(_db.stockMovements).insert(
          StockMovementsCompanion(
            produitId: Value(avant.id),
            typeMouvement: Value(type.toUpperCase()),
            quantite: Value(_r2(quantiteKg)),
            stockAvant: Value(_r2(avant.stockTotalKg)),
            stockApres: Value(_r2(apres.stockTotalKg)),
            coutUnitaire: Value(coutKg),
            coutTotal: Value(_r2(quantiteKg.abs() * coutKg)),
            referenceDocument: Value(reference),
          ),
        );
  }

  /// Crée une fiche produit de catalogue sans générer de lot d'ouverture.
  /// Le stock réel ne peut désormais provenir que d'un approvisionnement,
  /// d'un retour validé ou d'un ajustement explicitement journalisé.
  Future<int> create(ProduitsCompanion c) => _guard('produit.create', () async {
        final sanitized = c.copyWith(
          stock: const Value(0),
          stockKg: const Value(0),
          stockCartons: const Value(0),
          stockTotalKg: const Value(0),
          cumpUnitaire: const Value(0),
        );
        final id = await _db.into(_db.produits).insert(sanitized);
        await _synchroniser(id);
        return id;
      });

  /// Met à jour un produit existant.
  Future<void> update(int id, ProduitsCompanion c) => _guard('produit.update', () async { await (_db.update(_db.produits)..where((t) => t.id.equals(id))).write(c); });

  /// Archive un produit sans suppression physique afin de préserver les FK.
  Future<void> delete(int id) => _guard('produit.delete', () async {
    final produit = await findById(id);
    if (produit == null) return;
    if (produit.stockTotalKg > 0.001) {
      throw AppException(
        'produit.stock_non_vide',
        'Impossible de supprimer ${produit.nom} : stock résiduel '
            '${produit.stockTotalKg.toStringAsFixed(2)} kg.',
      );
    }
    await _db.into(_db.corbeille).insert(CorbeilleCompanion(
      tableNom: const Value('produits'),
      clePrimaire: Value('$id'),
      donneesJson: Value('{"id":$id,"code":"${produit.code}","nom":"${produit.nom}"}'),
      supprimePar: const Value('utilisateur'),
      purgeApres: Value(DateTime.now().add(const Duration(days: 90))),
    ));
    await (_db.update(_db.produits)..where((t) => t.id.equals(id))).write(
      ProduitsCompanion(
        nom: Value('[ARCHIVÉ] ${produit.nom}'),
        stock: const Value(0),
        stockKg: const Value(0),
        stockCartons: const Value(0),
        stockTotalKg: const Value(0),
      ),
    );
  });

  /// Observe les produits réellement approvisionnés dont le stock est sous
  /// le seuil. Une simple fiche de catalogue n'est jamais une rupture.
  Stream<List<Produit>> watchEnAlerte() => _guardSync(
        'produit.alerte',
        () => _db.customSelect(
          '''SELECT p.id FROM produits p
             WHERE p.stock_total_kg <= p.seuil_alerte
               AND p.nom NOT LIKE '[ARCHIVÉ]%'
               AND EXISTS (SELECT 1 FROM lots_stock l WHERE l.produit_id = p.id)
             ORDER BY p.nom''',
          readsFrom: {_db.produits, _db.lotsStock},
        ).watch().asyncMap((rows) async {
          final ids = rows.map((row) => row.read<int>('id')).toList(growable: false);
          if (ids.isEmpty) return <Produit>[];
          return (_db.select(_db.produits)
                ..where((produit) => produit.id.isIn(ids))
                ..orderBy([(produit) => OrderingTerm.asc(produit.nom)]))
              .get();
        }),
      );

  /// Observe les produits dont au moins un lot ACTIF arrive à péremption.
  /// La date portée par le produit est seulement un champ historique : les
  /// alertes opérationnelles proviennent des lots réels.
  Stream<List<Produit>> watchBientotPerimes(int joursAvant) =>
      _guardSync('produit.peremption', () {
        final now = DateTime.now();
        final max = now.add(Duration(days: joursAvant));
        return (_db.select(_db.lotsStock)
              ..where((lot) =>
                  lot.statut.equals('actif') &
                  lot.quantiteRestante.isBiggerThanValue(0) &
                  lot.datePeremption.isNotNull() &
                  lot.datePeremption.isBiggerOrEqualValue(now) &
                  lot.datePeremption.isSmallerOrEqualValue(max)))
            .watch()
            .asyncMap((lots) async {
          final ids = lots.map((lot) => lot.produitId).toSet();
          if (ids.isEmpty) return <Produit>[];
          return (_db.select(_db.produits)
                ..where((produit) =>
                    produit.id.isIn(ids) &
                    produit.nom.like('[ARCHIVÉ]%').not())
                ..orderBy([(produit) => OrderingTerm.asc(produit.nom)]))
              .get();
        });
      });

  /// Ajuste le stock en kilogrammes en créant/consommant des lots réels.
  Future<void> ajusterStock(
    int id,
    double delta,
    String type,
    String ref, {
    double? nouveauPA,
  }) =>
      _guard('produit.stock', () async {
        if (delta.abs() <= .000001) return;
        await _db.transaction(() async {
          final produit = await findById(id);
          if (produit == null) {
            throw const AppException(
              'produit.not_found',
              'Produit introuvable',
            );
          }
          final cout = _positive(
            nouveauPA ??
                (produit.cumpUnitaire > 0
                    ? produit.cumpUnitaire
                    : produit.prixAchat),
          );
          if (delta > 0) {
            await _creerLotAjustement(
              produit: produit,
              kgVrac: delta,
              nbCartons: 0,
              reference: ref,
              coutKg: cout,
            );
          } else {
            await _retirerKgFefo(id, delta.abs());
          }
          await _journaliserAjustement(
            avant: produit,
            quantiteKg: delta,
            type: type,
            reference: ref,
            coutKg: cout,
          );
        });
      });

  /// Événement générique sans quantité chiffrée avant/après (ex: notes
  /// d'audit). Pour tout mouvement de quantité de stock, utiliser
  /// [ajusterStock]/[ajusterStockCartons], qui journalisent dans
  /// `stockMovements`.
  Future<void> logMouvement(int produitId, String type, double quantite, String reference) => _guard('produit.mouvement', () async {
    await _db.into(_db.mouvementsStock).insert(MouvementsStockCompanion(
      produitId: Value(produitId),
      type: Value(type),
      quantite: Value(quantite),
      reference: Value(reference),
    ));
  });


  /// Ajuste les cartons fermés en conservant les lots comme source unique.
  Future<void> ajusterStockCartons(
    int id,
    double delta,
    String type,
    String ref, {
    double? nouveauPA,
  }) =>
      _guard('produit.stock_cartons', () async {
        if (delta.abs() <= .000001) return;
        await _db.transaction(() async {
          final produit = await findById(id);
          if (produit == null) {
            throw const AppException(
              'produit.not_found',
              'Produit introuvable',
            );
          }
          final format = produit.poidsParCarton > 0
              ? produit.poidsParCarton
              : 1.0;
          final cout = _positive(
            nouveauPA ??
                (produit.cumpUnitaire > 0
                    ? produit.cumpUnitaire
                    : produit.prixAchat),
          );
          if (delta > 0) {
            await _creerLotAjustement(
              produit: produit,
              kgVrac: 0,
              nbCartons: delta,
              reference: ref,
              coutKg: cout,
              formatKg: format,
            );
          } else {
            await _retirerCartonsFefo(
              produitId: id,
              nbCartons: delta.abs(),
              formatKg: format,
            );
          }
          await _journaliserAjustement(
            avant: produit,
            quantiteKg: delta * format,
            type: type,
            reference: ref,
            coutKg: cout,
          );
        });
      });

}

final produitRepositoryProvider = Provider<ProduitRepository>((ref) => ProduitRepository(ref.watch(databaseProvider)));
