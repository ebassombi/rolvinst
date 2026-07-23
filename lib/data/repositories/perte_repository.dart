import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/app_exception.dart';
import '../../core/services/cump_service.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'lot_repository.dart';
import 'pagination.dart';
import 'produit_repository.dart';
import 'stats_repository.dart';

/// Repository des pertes et de leur valorisation.
class PerteRepository {
  final AppDatabase _db;
  final ProduitRepository _produits;
  final LotRepository _lots;
  final StatsRepository _stats;

  PerteRepository(
    this._db,
    this._produits, [
    LotRepository? lots,
    StatsRepository? stats,
  ])  : _lots = lots ?? LotRepository(_db),
        _stats = stats ?? StatsRepository(_db);

  Future<T> _g<T>(String code, Future<T> Function() run) async {
    try {
      return await run();
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(code, 'Erreur perte', error);
    }
  }

  Stream<List<Perte>> watchAll() => watchPage();

  Stream<List<Perte>> watchPage([
    PageRequest page = const PageRequest(),
  ]) =>
      (_db.select(_db.pertes)
            ..orderBy([(table) => OrderingTerm.desc(table.date)])
            ..limit(page.safeSize, offset: page.offset))
          .watch();

  Future<void> _ecriture({
    required String compte,
    required double debit,
    required double credit,
    required int perteId,
    required String description,
  }) async {
    if (debit <= 0 && credit <= 0) return;
    await _db.into(_db.accountingEntries).insert(
          AccountingEntriesCompanion(
            journal: const Value('OD'),
            accountCode: Value(compte),
            debit: Value(debit),
            credit: Value(credit),
            sourceType: const Value('perte'),
            sourceId: Value('$perteId'),
            description: Value(description),
            entryDate: Value(DateTime.now()),
          ),
        );
  }

  /// Crée une perte valorisée au CUMP et la retire des lots FEFO.
  Future<int> create(
    PertesCompanion companion, {
    double? formatCartonKg,
    double? nbCartons,
  }) =>
      _g('perte.create', () async {
        final id = await _db.transaction(() async {
          if (!companion.produitId.present || !companion.quantite.present) {
            throw const AppException(
              'perte.donnees_manquantes',
              'Produit et quantité requis pour une perte.',
            );
          }
          final quantite = companion.quantite.value;
          if (quantite <= 0) {
            throw const AppException(
              'perte.quantite_invalide',
              'La quantité perdue doit être positive.',
            );
          }

          final perteParCarton = formatCartonKg != null || nbCartons != null;
          if (perteParCarton) {
            if (formatCartonKg == null ||
                formatCartonKg <= 0 ||
                nbCartons == null ||
                nbCartons <= 0 ||
                (nbCartons - nbCartons.roundToDouble()).abs() > 0.0001) {
              throw const AppException(
                'perte.format_carton_invalide',
                'Le format du carton et un nombre entier de cartons sont requis.',
              );
            }
            final quantiteAttendue = formatCartonKg * nbCartons;
            if ((quantiteAttendue - quantite).abs() > 0.01) {
              throw AppException(
                'perte.quantite_carton_incoherente',
                'La quantité doit correspondre à ${nbCartons.toInt()} carton(s) '
                'de ${formatCartonKg.toStringAsFixed(2)} kg.',
              );
            }
          }
          final produit = await _produits.findById(companion.produitId.value);
          if (produit == null) {
            throw const AppException(
              'perte.produit_absent',
              'Produit introuvable.',
            );
          }
          final cumpMoment = produit.cumpUnitaire > 0
              ? produit.cumpUnitaire
              : produit.prixAchat;
          final valeurFigee = CumpService.valeurPerte(
            quantitePerdueKg: quantite,
            cumpMoment: cumpMoment,
          );
          final perteId = await _db.into(_db.pertes).insert(
                companion.copyWith(
                  valeur: Value(valeurFigee),
                  statut: const Value('active'),
                ),
              );

          final stockAvant = produit.stockTotalKg;
          if (formatCartonKg != null && nbCartons != null) {
            await _lots.enregistrerPerteCartonsFIFO(
              produitId: produit.id,
              nbCartons: nbCartons,
              formatCartonKg: formatCartonKg,
            );
          } else {
            await _lots.enregistrerPerteFIFO(
              produitId: produit.id,
              quantite: quantite,
            );
          }
          final produitApres = await _produits.findById(produit.id);
          final stockApres = produitApres?.stockTotalKg ??
              (stockAvant - quantite).clamp(0.0, double.infinity).toDouble();
          await _db.into(_db.stockMovements).insert(
                StockMovementsCompanion(
                  produitId: Value(produit.id),
                  typeMouvement: const Value('PERTE'),
                  quantite: Value(-quantite),
                  stockAvant: Value(stockAvant),
                  stockApres: Value(stockApres),
                  coutUnitaire: Value(cumpMoment),
                  coutTotal: Value(valeurFigee),
                  referenceDocument: Value('PERTE-$perteId'),
                ),
              );

          await _ecriture(
            compte: '658000',
            debit: valeurFigee,
            credit: 0,
            perteId: perteId,
            description: 'Constatation de la perte de stock',
          );
          await _ecriture(
            compte: '310000',
            debit: 0,
            credit: valeurFigee,
            perteId: perteId,
            description: 'Sortie de stock liée à la perte',
          );
          await _db.into(_db.journalActions).insert(
                JournalActionsCompanion(
                  module: const Value('pertes'),
                  action: const Value('perte_creee'),
                  entite: const Value('pertes'),
                  entiteId: Value('$perteId'),
                  detailsJson: Value(
                    '{"quantite":$quantite,"cump":$cumpMoment,'
                    '"valeur":$valeurFigee,'
                    '"formatCartonKg":${formatCartonKg ?? 'null'},'
                    '"nbCartons":${nbCartons ?? 'null'}}',
                  ),
                ),
              );
          return perteId;
        });
        await _stats.reparerCoherence();
        return id;
      });

  Future<void> _recalculerCumpProduit(int produitId) async {
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) & lot.statut.equals('actif')))
        .get();
    var quantite = 0.0;
    var valeur = 0.0;
    for (final lot in lots) {
      final qte = (lot.kgVracRestant ?? 0) +
          (lot.nbCartonsRestant ?? 0) * (lot.formatPackKg ?? 0);
      quantite += qte;
      valeur += qte * (lot.coutReelUnitaire ?? lot.prixUnitaire);
    }
    final cump = quantite <= 0 ? 0.0 : valeur / quantite;
    await (_db.update(_db.produits)
          ..where((produit) => produit.id.equals(produitId)))
        .write(
      ProduitsCompanion(
        cumpUnitaire: Value(cump),
        prixAchat: Value(cump),
      ),
    );
  }

  /// Annule une perte sans effacer son historique et réintègre la quantité
  /// dans un lot de régularisation valorisé au coût historique de la perte.
  Future<void> annulerPerte(
    int id, {
    String motif = 'annulation_manuelle',
  }) =>
      _g('perte.annuler', () async {
        await _db.transaction(() async {
          final perte = await (_db.select(_db.pertes)
                ..where((table) => table.id.equals(id)))
              .getSingleOrNull();
          if (perte == null) {
            throw const AppException('perte.absente', 'Perte introuvable.');
          }
          if (perte.statut == 'annulee') {
            throw const AppException(
              'perte.deja_annulee',
              'Cette perte est déjà annulée.',
            );
          }
          final produit = await _produits.findById(perte.produitId);
          if (produit == null) {
            throw const AppException(
              'perte.produit_absent',
              'Produit de la perte introuvable.',
            );
          }
          final stockAvant = produit.stockTotalKg;
          final coutUnitaire = perte.quantite > 0
              ? perte.valeur / perte.quantite
              : produit.cumpUnitaire;
          await _db.into(_db.lotsStock).insert(
                LotsStockCompanion(
                  produitId: Value(perte.produitId),
                  reference: Value('ANNUL-PERTE-$id'),
                  quantiteInitiale: Value(perte.quantite),
                  quantiteRestante: Value(perte.quantite),
                  prixUnitaire: Value(coutUnitaire),
                  coutReelUnitaire: Value(coutUnitaire),
                  kgVracRestant: Value(perte.quantite),
                  nbCartonsInitial: const Value(0),
                  nbCartonsRestant: const Value(0),
                  formatPackKg: const Value(1),
                  prixDetailKg: Value(produit.prixVente),
                  statut: const Value('actif'),
                ),
              );
          await _lots.synchroniserProduit(perte.produitId);
          await _recalculerCumpProduit(perte.produitId);
          final produitApres = await _produits.findById(perte.produitId);
          await _db.into(_db.stockMovements).insert(
                StockMovementsCompanion(
                  produitId: Value(perte.produitId),
                  typeMouvement: const Value('ANNULATION_PERTE'),
                  quantite: Value(perte.quantite),
                  stockAvant: Value(stockAvant),
                  stockApres: Value(
                    produitApres?.stockTotalKg ?? stockAvant + perte.quantite,
                  ),
                  coutUnitaire: Value(coutUnitaire),
                  coutTotal: Value(perte.valeur),
                  referenceDocument: Value('ANNUL-PERTE-$id'),
                ),
              );
          await (_db.update(_db.pertes)
                ..where((table) => table.id.equals(id)))
              .write(
            const PertesCompanion(statut: Value('annulee')),
          );

          await _ecriture(
            compte: '310000',
            debit: perte.valeur,
            credit: 0,
            perteId: id,
            description: 'Réintégration du stock après annulation',
          );
          await _ecriture(
            compte: '658000',
            debit: 0,
            credit: perte.valeur,
            perteId: id,
            description: 'Contrepassation de la perte',
          );
          await _db.into(_db.journalActions).insert(
                JournalActionsCompanion(
                  module: const Value('pertes'),
                  action: const Value('perte_annulee'),
                  entite: const Value('pertes'),
                  entiteId: Value('$id'),
                  detailsJson: Value(
                    '{"motif":"$motif","quantite":${perte.quantite}}',
                  ),
                ),
              );
        });
        await _stats.reparerCoherence();
      });

  @Deprecated('Utiliser annulerPerte()')
  Future<void> delete(int id) =>
      annulerPerte(id, motif: 'suppression_legacy');

  Future<double> total({DateTime? from, DateTime? to}) =>
      _g('perte.total', () async {
        final query = _db.selectOnly(_db.pertes)
          ..addColumns([_db.pertes.valeur.sum()])
          ..where(_db.pertes.statut.equals('active'));
        if (from != null) {
          query.where(_db.pertes.date.isBiggerOrEqualValue(from));
        }
        if (to != null) {
          query.where(_db.pertes.date.isSmallerOrEqualValue(to));
        }
        final row = await query.getSingle();
        return row.read(_db.pertes.valeur.sum()) ?? 0;
      });
}

final perteRepositoryProvider = Provider<PerteRepository>(
  (ref) => PerteRepository(
    ref.watch(databaseProvider),
    ref.watch(produitRepositoryProvider),
    ref.watch(lotRepositoryProvider),
  ),
);
