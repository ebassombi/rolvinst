import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'diagnostic_erp_repository.dart';
import 'lot_repository.dart';
import 'produit_repository.dart';
import 'stats_repository.dart';

/// Résultat d'un retour client, pour affichage immédiat côté écran.
class RetourResultat {
  final int retourId;
  final double montantRembourse;
  final double coutRepris;
  final bool conforme;
  const RetourResultat({required this.retourId, required this.montantRembourse, required this.coutRepris, required this.conforme});
}

/// Gère les retours clients, partiels ou totaux, sur une ligne de vente déjà
/// facturée.
///
/// Deux issues possibles, jamais mélangées silencieusement :
/// - conforme  -> la marchandise réintègre le stock VENDABLE (lot d'origine
///   réactivé si possible, sinon un nouveau lot au même coût) ;
/// - non conforme -> la marchandise part dans un lot de statut 'quarantaine',
///   exclu de toutes les requêtes de vente/CUMP/alerte (déjà filtrées sur
///   statut='actif' partout dans l'application), en attente de contrôle.
///
/// Le retour est intégralement tracé dans `retours_clients` (jamais de
/// suppression), puis vient réduire la ligne de facture et la facture
/// d'origine à due proportion (section 17 : ajustement explicite plutôt que
/// réécriture silencieuse de l'historique).
class RetourRepository {
  final AppDatabase _db;
  final ProduitRepository _produits;
  final StatsRepository _stats;
  RetourRepository(this._db, this._produits, [StatsRepository? stats]) : _stats = stats ?? StatsRepository(_db);

  Future<T> _g<T>(String code, Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(code, 'Erreur retour client', e);
    }
  }

  Future<void> _ecriture({
    required String compte,
    required double debit,
    required double credit,
    required String sourceType,
    required String sourceId,
    required String description,
  }) async {
    if (debit <= .000001 && credit <= .000001) return;
    await _db.into(_db.accountingEntries).insert(
      AccountingEntriesCompanion(
        journal: const Value('VENTES'),
        accountCode: Value(compte),
        debit: Value(debit),
        credit: Value(credit),
        sourceType: Value(sourceType),
        sourceId: Value(sourceId),
        description: Value(description),
        entryDate: Value(DateTime.now()),
      ),
    );
  }

  Future<void> _posterRetourComptable({
    required int retourId,
    required String numeroFacture,
    required double netHt,
    required double tva,
    required double reductionCreance,
    required double avoirClient,
  }) async {
    final sourceId = '$retourId';
    await _ecriture(
      compte: '707000',
      debit: netHt,
      credit: 0,
      sourceType: 'retour_client',
      sourceId: sourceId,
      description: 'Retour sur vente $numeroFacture',
    );
    await _ecriture(
      compte: '443100',
      debit: tva,
      credit: 0,
      sourceType: 'retour_client',
      sourceId: sourceId,
      description: 'TVA annulée sur retour $numeroFacture',
    );
    await _ecriture(
      compte: '411000',
      debit: 0,
      credit: reductionCreance,
      sourceType: 'retour_client',
      sourceId: sourceId,
      description: 'Réduction de créance $numeroFacture',
    );
    await _ecriture(
      compte: '419000',
      debit: 0,
      credit: avoirClient,
      sourceType: 'retour_client',
      sourceId: sourceId,
      description: 'Avoir client sur retour $numeroFacture',
    );
  }

  Future<void> _recalculerCump(int produitId) async {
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

  Stream<List<RetoursClient>> watchParFacture(int factureId) =>
      (_db.select(_db.retoursClients)..where((t) => t.factureId.equals(factureId))..orderBy([(t) => OrderingTerm.desc(t.date)])).watch();

  /// Quantité déjà retournée (active, non annulée) sur une ligne de vente.
  Future<double> quantiteDejaRetournee(int ligneFactureId) async {
    final rows = await (_db.select(_db.retoursClients)
          ..where((t) => t.ligneFactureId.equals(ligneFactureId) & t.statut.equals('actif')))
        .get();
    return rows.fold<double>(0, (s, r) => s + r.quantiteKg);
  }

  /// Crée un retour client. [quantiteKg] est la quantité RÉELLEMENT
  /// retournée en kilogrammes.
  Future<RetourResultat> creerRetour({
    required int ligneFactureId,
    required double quantiteKg,
    required bool conforme,
    String motif = 'retour_client',
    String? note,
  }) =>
      _g('retour.create', () async {
        if (quantiteKg <= 0) {
          throw const AppException(
            'retour.quantite_invalide',
            'La quantité retournée doit être positive',
          );
        }

        final resultat = await _db.transaction(() async {
          final ligne = await (_db.select(_db.lignesFacture)
                ..where((t) => t.id.equals(ligneFactureId)))
              .getSingleOrNull();
          if (ligne == null) {
            throw const AppException(
              'retour.ligne_absente',
              'Ligne de facture introuvable',
            );
          }
          final facture = await (_db.select(_db.factures)
                ..where((t) => t.id.equals(ligne.factureId)))
              .getSingleOrNull();
          if (facture == null) {
            throw const AppException(
              'retour.facture_absente',
              'Facture introuvable',
            );
          }
          if (facture.statut == 'annulee') {
            throw const AppException(
              'retour.facture_annulee',
              'Impossible de retourner un article d’une facture annulée',
            );
          }

          // La ligne contient déjà le reliquat après les retours antérieurs.
          // Ne jamais soustraire une seconde fois l'historique des retours.
          final disponible = ligne.quantiteStockKg;
          if (quantiteKg > disponible + .000001) {
            throw AppException(
              'retour.quantite_excessive',
              'Quantité retournée (${quantiteKg.toStringAsFixed(2)} kg) '
                  'supérieure à la quantité encore retournable '
                  '(${disponible.toStringAsFixed(2)} kg)',
            );
          }
          if (disponible <= .000001) {
            throw const AppException(
              'retour.ligne_epuisee',
              'Cette ligne a déjà été entièrement retournée.',
            );
          }

          final fraction = (quantiteKg / disponible).clamp(0.0, 1.0).toDouble();
          final montantRembourse = ligne.total * fraction;
          final brutRetourne = ligne.totalBrut * fraction;
          final remiseRetournee = ligne.remiseMontant * fraction;
          final tvaRetournee = ligne.tvaMontant * fraction;
          final netHtRetourne = ligne.totalNetHt * fraction;
          final coutRepris = ligne.coutTotalSortie * fraction;
          final coutParKg = quantiteKg <= 0 ? 0.0 : coutRepris / quantiteKg;
          final produitAvant = await _produits.findById(ligne.produitId);
          final stockAvant = produitAvant?.stockTotalKg ?? 0.0;

          final lotDestinationId = conforme
              ? await _reintegrerAuStockVendable(
                  ligne,
                  quantiteKg,
                  coutParKg,
                )
              : await _mettreEnQuarantaine(
                  ligne,
                  quantiteKg,
                  coutParKg,
                );

          final nouvelleQuantiteCommerciale =
              (ligne.quantite * (1 - fraction)).clamp(0, double.infinity).toDouble();
          final nouvelleQuantiteStockKg =
              (ligne.quantiteStockKg - quantiteKg).clamp(0, double.infinity).toDouble();
          final nouveauBrut =
              (ligne.totalBrut - brutRetourne).clamp(0, double.infinity).toDouble();
          final nouvelleRemise = (ligne.remiseMontant - remiseRetournee)
              .clamp(0, double.infinity)
              .toDouble();
          final nouvelleTva = (ligne.tvaMontant - tvaRetournee)
              .clamp(0, double.infinity)
              .toDouble();
          final nouveauNetHt = (ligne.totalNetHt - netHtRetourne)
              .clamp(0, double.infinity)
              .toDouble();
          final nouveauCoutTotalSortie =
              (ligne.coutTotalSortie - coutRepris).clamp(0, double.infinity).toDouble();
          final nouveauTotal =
              (ligne.total - montantRembourse).clamp(0, double.infinity).toDouble();

          await (_db.update(_db.lignesFacture)
                ..where((t) => t.id.equals(ligneFactureId)))
              .write(
            LignesFactureCompanion(
              quantite: Value(nouvelleQuantiteCommerciale),
              quantiteStockKg: Value(nouvelleQuantiteStockKg),
              coutTotalSortie: Value(nouveauCoutTotalSortie),
              total: Value(nouveauTotal),
              totalBrut: Value(nouveauBrut),
              remiseMontant: Value(nouvelleRemise),
              tvaMontant: Value(nouvelleTva),
              totalNetHt: Value(nouveauNetHt),
              margeBrute: Value(nouveauNetHt - nouveauCoutTotalSortie),
            ),
          );

          final ancienImpayee =
              (facture.total - facture.paye).clamp(0, double.infinity).toDouble();
          final nouveauTotalFacture =
              (facture.total - montantRembourse).clamp(0, double.infinity).toDouble();
          final nouveauPaye = facture.paye > nouveauTotalFacture
              ? nouveauTotalFacture
              : facture.paye;
          final nouvelImpayee =
              (nouveauTotalFacture - nouveauPaye).clamp(0, double.infinity).toDouble();
          final reductionCreance =
              (ancienImpayee - nouvelImpayee).clamp(0, double.infinity).toDouble();
          final nouveauStatut = nouveauPaye >= nouveauTotalFacture - .001
              ? 'payee'
              : 'credit';
          await (_db.update(_db.factures)
                ..where((t) => t.id.equals(facture.id)))
              .write(
            FacturesCompanion(
              total: Value(nouveauTotalFacture),
              paye: Value(nouveauPaye),
              statut: Value(nouveauStatut),
            ),
          );

          if (facture.clientId != null && reductionCreance > 0) {
            final client = await (_db.select(_db.clients)
                  ..where((t) => t.id.equals(facture.clientId!)))
                .getSingleOrNull();
            if (client != null) {
              await (_db.update(_db.clients)
                    ..where((t) => t.id.equals(client.id)))
                  .write(
                ClientsCompanion(
                  solde: Value(
                    (client.solde - reductionCreance)
                        .clamp(0, double.infinity)
                        .toDouble(),
                  ),
                ),
              );
            }
          }

          final tropPaye = (facture.paye - nouveauPaye)
              .clamp(0, double.infinity)
              .toDouble();
          if (tropPaye > .001) {
            final numeroAvoir =
                'AV-${facture.numero}-${DateTime.now().millisecondsSinceEpoch}';
            await _db.customStatement(
              'INSERT INTO credit_notes '
              '(facture_id, numero, montant, raison, statut) '
              'VALUES (?, ?, ?, ?, ?)',
              [
                facture.id,
                numeroAvoir,
                tropPaye,
                'Retour client: $motif',
                'ouvert',
              ],
            );
          }

          final retourId = await _db.into(_db.retoursClients).insert(
                RetoursClientsCompanion.insert(
                  factureId: facture.id,
                  ligneFactureId: ligneFactureId,
                  produitId: ligne.produitId,
                  produitNom: ligne.produitNom,
                  quantiteKg: quantiteKg,
                  lotOrigineId: Value(ligne.lotId),
                  lotDestinationId: Value(lotDestinationId),
                  conforme: conforme,
                  montantRembourse: Value(montantRembourse),
                  coutRepris: Value(coutRepris),
                  motif: Value(motif),
                  note: Value(note),
                ),
              );

          if (conforme) {
            await _recalculerCump(ligne.produitId);
            final produitApres = await _produits.findById(ligne.produitId);
            await _db.into(_db.stockMovements).insert(
                  StockMovementsCompanion(
                    produitId: Value(ligne.produitId),
                    typeMouvement: const Value('RETOUR_CLIENT'),
                    quantite: Value(quantiteKg),
                    stockAvant: Value(stockAvant),
                    stockApres: Value(
                      produitApres?.stockTotalKg ?? stockAvant + quantiteKg,
                    ),
                    coutUnitaire: Value(coutParKg),
                    coutTotal: Value(coutRepris),
                    referenceDocument: Value('RETOUR-${facture.numero}'),
                  ),
                );
          }
          await _posterRetourComptable(
            retourId: retourId,
            numeroFacture: facture.numero,
            netHt: netHtRetourne,
            tva: tvaRetournee,
            reductionCreance: reductionCreance,
            avoirClient: tropPaye,
          );

          await _db.into(_db.journalActions).insert(
                JournalActionsCompanion(
                  module: const Value('retours'),
                  action: Value(
                    conforme ? 'retour_reintegre' : 'retour_quarantaine',
                  ),
                  entite: const Value('retours_clients'),
                  entiteId: Value('$retourId'),
                  detailsJson: Value(
                    '{"quantite":$quantiteKg,"montant":$montantRembourse,'
                    '"conforme":$conforme}',
                  ),
                ),
              );

          return RetourResultat(
            retourId: retourId,
            montantRembourse: montantRembourse,
            coutRepris: coutRepris,
            conforme: conforme,
          );
        });

        // Évite une transaction imbriquée lorsque la réparation doit
        // reconstruire le cache statistique.
        await _stats.reparerCoherence();
        return resultat;
      });

  /// Réintègre la marchandise conforme au stock vendable : réactive le lot
  /// d'origine s'il est encore identifiable, sinon crée un nouveau lot au
  /// même coût que la vente d'origine (jamais au coût courant, qui peut
  /// avoir changé depuis).
  Future<int> _reintegrerAuStockVendable(
    LignesFactureData ligne,
    double quantiteKg,
    double coutParKg,
  ) async {
    final format = ligne.formatPack ?? 1.0;
    final cartonsTheoriques = format > 0 ? quantiteKg / format : 0.0;
    final retourCartonsFermes = ligne.typeVente == palierGros &&
        format > 0 &&
        (cartonsTheoriques - cartonsTheoriques.round()).abs() < .000001;
    final nbCartonsRetournes =
        retourCartonsFermes ? cartonsTheoriques.roundToDouble() : 0.0;

    if (ligne.lotId != null) {
      final lot = await (_db.select(_db.lotsStock)
            ..where((table) => table.id.equals(ligne.lotId!)))
          .getSingleOrNull();
      if (lot != null && lot.statut != 'annule') {
        await (_db.update(_db.lotsStock)
              ..where((table) => table.id.equals(lot.id)))
            .write(
          LotsStockCompanion(
            kgVracRestant: retourCartonsFermes
                ? const Value.absent()
                : Value((lot.kgVracRestant ?? 0) + quantiteKg),
            nbCartonsRestant: retourCartonsFermes
                ? Value((lot.nbCartonsRestant ?? 0) + nbCartonsRetournes)
                : const Value.absent(),
            quantiteRestante: Value(lot.quantiteRestante + quantiteKg),
            quantiteVendue: Value(
              (lot.quantiteVendue - quantiteKg)
                  .clamp(0.0, double.infinity)
                  .toDouble(),
            ),
            statut: const Value('actif'),
          ),
        );
        await DiagnosticErpRepository(_db)
            .synchroniserProduit(ligne.produitId);
        return lot.id;
      }
    }

    final produit = await _produits.findById(ligne.produitId);
    final nouveauLotId = await _db.into(_db.lotsStock).insert(
          LotsStockCompanion(
            produitId: Value(ligne.produitId),
            reference: Value('RETOUR-LIGNE-${ligne.id}'),
            quantiteInitiale: Value(quantiteKg),
            quantiteRestante: Value(quantiteKg),
            prixUnitaire: Value(coutParKg),
            coutReelUnitaire: Value(coutParKg),
            formatPackKg: Value(format > 0 ? format : 1.0),
            nbCartonsInitial: Value(nbCartonsRetournes),
            nbCartonsRestant: Value(nbCartonsRetournes),
            kgVracRestant:
                Value(retourCartonsFermes ? 0.0 : quantiteKg),
            prixGrosPack: ligne.typeVente == palierGros
                ? Value(ligne.prixUnitaire)
                : const Value.absent(),
            prixDemiPack: ligne.typeVente == palierDemiPack
                ? Value(ligne.prixUnitaire)
                : const Value.absent(),
            prixDetailKg: Value(
              ligne.typeVente == palierDetail
                  ? ligne.prixUnitaire
                  : (produit?.prixVente ?? 0),
            ),
            statut: const Value('actif'),
          ),
        );
    await DiagnosticErpRepository(_db).synchroniserProduit(ligne.produitId);
    return nouveauLotId;
  }

  /// Place la marchandise non conforme dans un lot de quarantaine : jamais
  /// vendable (exclu de toutes les requêtes filtrant statut='actif'), en
  /// attente de contrôle/destruction manuelle.
  Future<int> _mettreEnQuarantaine(
    LignesFactureData ligne,
    double quantiteKg,
    double coutParKg,
  ) async {
    final produit = await _produits.findById(ligne.produitId);
    final format = ligne.formatPack ?? 1.0;
    return _db.into(_db.lotsStock).insert(
          LotsStockCompanion(
            produitId: Value(ligne.produitId),
            reference: Value('QUARANTAINE-RETOUR-LIGNE-${ligne.id}'),
            quantiteInitiale: Value(quantiteKg),
            quantiteRestante: Value(quantiteKg),
            prixUnitaire: Value(coutParKg),
            coutReelUnitaire: Value(coutParKg),
            kgVracRestant: Value(quantiteKg),
            nbCartonsInitial: const Value(0),
            nbCartonsRestant: const Value(0),
            formatPackKg: Value(format > 0 ? format : 1.0),
            prixGrosPack: ligne.typeVente == palierGros
                ? Value(ligne.prixUnitaire)
                : const Value.absent(),
            prixDemiPack: ligne.typeVente == palierDemiPack
                ? Value(ligne.prixUnitaire)
                : const Value.absent(),
            prixDetailKg: Value(
              ligne.typeVente == palierDetail
                  ? ligne.prixUnitaire
                  : (produit?.prixVente ?? 0),
            ),
            statut: const Value('quarantaine'),
          ),
        );
  }

  /// Lots actuellement en quarantaine (contrôle qualité), tous produits.
  Stream<List<LotsStockData>> watchQuarantaine() =>
      (_db.select(_db.lotsStock)..where((t) => t.statut.equals('quarantaine'))..orderBy([(t) => OrderingTerm.desc(t.dateEntree)])).watch();

  /// Décision de contrôle qualité sur un lot en quarantaine : soit il
  /// rejoint finalement le stock vendable (contrôle finalement favorable),
  /// soit il est détruit (perte valorisée normale, jamais un simple
  /// effacement silencieux).
  Future<void> statuerSurQuarantaine(
    int lotId, {
    required bool remettreEnVente,
  }) =>
      _g('retour.quarantaine_decision', () async {
        await _db.transaction(() async {
          final lot = await (_db.select(_db.lotsStock)
                ..where((table) => table.id.equals(lotId)))
              .getSingleOrNull();
          if (lot == null || lot.statut != 'quarantaine') {
            throw const AppException(
              'retour.quarantaine_absente',
              'Lot de quarantaine introuvable.',
            );
          }
          final produit = await _produits.findById(lot.produitId);
          if (produit == null) {
            throw const AppException(
              'retour.produit_absent',
              'Produit du lot de quarantaine introuvable.',
            );
          }
          if (remettreEnVente) {
            final stockAvant = produit.stockTotalKg;
            await (_db.update(_db.lotsStock)
                  ..where((table) => table.id.equals(lotId)))
                .write(
              const LotsStockCompanion(statut: Value('actif')),
            );
            await DiagnosticErpRepository(_db)
                .synchroniserProduit(lot.produitId);
            await _recalculerCump(lot.produitId);
            final produitApres = await _produits.findById(lot.produitId);
            await _db.into(_db.stockMovements).insert(
                  StockMovementsCompanion(
                    produitId: Value(lot.produitId),
                    typeMouvement: const Value('SORTIE_QUARANTAINE'),
                    quantite: Value(lot.quantiteRestante),
                    stockAvant: Value(stockAvant),
                    stockApres: Value(
                      produitApres?.stockTotalKg ??
                          stockAvant + lot.quantiteRestante,
                    ),
                    coutUnitaire:
                        Value(lot.coutReelUnitaire ?? lot.prixUnitaire),
                    coutTotal: Value(
                      lot.quantiteRestante *
                          (lot.coutReelUnitaire ?? lot.prixUnitaire),
                    ),
                    referenceDocument: Value('QUARANTAINE-$lotId'),
                  ),
                );
          } else {
            final quantiteDetruite = lot.quantiteRestante;
            final coutUnitaire = lot.coutReelUnitaire ?? lot.prixUnitaire;
            final valeurPerte = quantiteDetruite * coutUnitaire;
            if (quantiteDetruite > .000001) {
              final perteId = await _db.into(_db.pertes).insert(
                    PertesCompanion.insert(
                      produitId: lot.produitId,
                      produitNom: produit.nom,
                      quantite: quantiteDetruite,
                      valeur: valeurPerte,
                      motif: 'destruction_quarantaine',
                      note: Value(
                        'Lot ${lot.reference} détruit après contrôle',
                      ),
                    ),
                  );
              await _ecriture(
                compte: '658000',
                debit: valeurPerte,
                credit: 0,
                sourceType: 'perte_quarantaine',
                sourceId: '$perteId',
                description: 'Destruction du lot ${lot.reference}',
              );
              await _ecriture(
                compte: '310000',
                debit: 0,
                credit: valeurPerte,
                sourceType: 'perte_quarantaine',
                sourceId: '$perteId',
                description: 'Sortie du stock en quarantaine',
              );
            }
            await (_db.update(_db.lotsStock)
                  ..where((table) => table.id.equals(lotId)))
                .write(
              const LotsStockCompanion(
                kgVracRestant: Value(0),
                nbCartonsRestant: Value(0),
                quantiteRestante: Value(0),
                statut: Value('annule'),
              ),
            );
          }
        });
        await _stats.reparerCoherence();
      });

}

final retourRepositoryProvider = Provider<RetourRepository>(
  (ref) => RetourRepository(ref.watch(databaseProvider), ref.watch(produitRepositoryProvider), ref.watch(statsRepositoryProvider)),
);
