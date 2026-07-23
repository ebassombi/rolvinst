import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../../core/services/cump_service.dart';
import '../../core/utils/code_generator.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'pagination.dart';
import 'lot_repository.dart';
import 'produit_repository.dart';
import 'diagnostic_erp_repository.dart';

/// Ligne de facture saisie par la couche métier.
class LigneFactureInput {
  final int produitId;
  final String produitNom;
  final double quantite;
  final double prixUnitaire;
  final double prixAchat;
  final String palier;
  /// Format de carton (en kg) explicitement choisi par l'utilisateur pour
  /// une vente au palier gros. Obligatoire dans ce cas : la vente ne doit
  /// jamais mélanger silencieusement des lots de formats différents (ex:
  /// cartons de 10kg et de 15kg du même produit).
  final double? formatPackKg;

  const LigneFactureInput({
    required this.produitId,
    required this.produitNom,
    required this.quantite,
    required this.prixUnitaire,
    this.prixAchat = 0,
    this.palier = palierDetail,
    this.formatPackKg,
  });

  double get total => quantite * prixUnitaire;
  // Pas de getter `benefice` ici : le coût réel de sortie (en kg) n'est
  // connu qu'après consommation FIFO des lots (voir FactureRepository et
  // CumpService.LigneVenteValorisee). Le calculer depuis `prixAchat` ici
  // mélangerait quantité commerciale et coût au kilogramme.
}

/// Repository des factures et lignes de vente.
class FactureRepository {
  final AppDatabase _db;
  final ProduitRepository _produits;
  final LotRepository _lots;

  FactureRepository(this._db, this._produits, [LotRepository? lots])
      : _lots = lots ?? LotRepository(_db);

  Future<T> _guard<T>(String code, Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      if (error is AppException) rethrow;
      throw AppException(code, 'Une erreur technique est survenue.', error);
    }
  }

  /// Observe les factures récentes.
  Stream<List<Facture>> watchAll() => watchPage();

  /// Flux paginé; aucune vue ne peut charger plus de 50 factures.
  Stream<List<Facture>> watchPage([PageRequest page = const PageRequest()]) =>
      (_db.select(_db.factures)
            ..orderBy([(t) => OrderingTerm.desc(t.date)])
            ..limit(page.safeSize, offset: page.offset))
          .watch();

  Future<int> _prochaineSequence() async {
    final row = await _db.customSelect(
      'SELECT COALESCE(MAX(id), 0) + 1 AS sequence FROM factures',
      readsFrom: {_db.factures},
    ).getSingle();
    return row.read<int>('sequence');
  }


  Future<void> _insererEcriture({
    required String journal,
    required String compte,
    required double debit,
    required double credit,
    required String sourceType,
    required String sourceId,
    required String description,
  }) async {
    if (debit.abs() < .000001 && credit.abs() < .000001) return;
    await _db.into(_db.accountingEntries).insert(
          AccountingEntriesCompanion(
            journal: Value(journal),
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

  Future<void> _posterVenteComptable({
    required int factureId,
    required String numero,
    required int? clientId,
    required bool credit,
    required String modePaiement,
    required double totalHt,
    required double tvaCollectee,
    required double totalTtc,
  }) async {
    final sourceId = '$factureId';
    await _insererEcriture(
      journal: 'VENTES',
      compte: credit ? '411000' : '530000',
      debit: totalTtc,
      credit: 0,
      sourceType: 'facture',
      sourceId: sourceId,
      description: credit
          ? 'Créance client ${clientId ?? ''} - $numero'
          : 'Encaissement $modePaiement - $numero',
    );
    await _insererEcriture(
      journal: 'VENTES',
      compte: '707000',
      debit: 0,
      credit: totalHt,
      sourceType: 'facture',
      sourceId: sourceId,
      description: 'Vente de marchandises - $numero',
    );
    await _insererEcriture(
      journal: 'VENTES',
      compte: '443100',
      debit: 0,
      credit: tvaCollectee,
      sourceType: 'facture',
      sourceId: sourceId,
      description: 'TVA collectée - $numero',
    );
  }

  Future<void> _posterEncaissementComptable({
    required int factureId,
    required String numero,
    required double montant,
    required String modePaiement,
  }) async {
    final sourceId = '$factureId:${DateTime.now().microsecondsSinceEpoch}';
    await _insererEcriture(
      journal: 'TRESORERIE',
      compte: '530000',
      debit: montant,
      credit: 0,
      sourceType: 'paiement_client',
      sourceId: sourceId,
      description: 'Encaissement $modePaiement - $numero',
    );
    await _insererEcriture(
      journal: 'TRESORERIE',
      compte: '411000',
      debit: 0,
      credit: montant,
      sourceType: 'paiement_client',
      sourceId: sourceId,
      description: 'Règlement client - $numero',
    );
  }

  Future<void> _posterAnnulationComptable({
    required int factureId,
    required String numero,
    required double totalHt,
    required double tvaCollectee,
    required double montantPaye,
    required double montantImpayee,
  }) async {
    final sourceId = '$factureId:${DateTime.now().microsecondsSinceEpoch}';
    await _insererEcriture(
      journal: 'VENTES',
      compte: '707000',
      debit: totalHt,
      credit: 0,
      sourceType: 'annulation_facture',
      sourceId: sourceId,
      description: 'Annulation vente - $numero',
    );
    await _insererEcriture(
      journal: 'VENTES',
      compte: '443100',
      debit: tvaCollectee,
      credit: 0,
      sourceType: 'annulation_facture',
      sourceId: sourceId,
      description: 'Annulation TVA collectée - $numero',
    );
    await _insererEcriture(
      journal: 'VENTES',
      compte: '411000',
      debit: 0,
      credit: montantImpayee,
      sourceType: 'annulation_facture',
      sourceId: sourceId,
      description: 'Extinction créance client - $numero',
    );
    await _insererEcriture(
      journal: 'VENTES',
      compte: '419000',
      debit: 0,
      credit: montantPaye,
      sourceType: 'annulation_facture',
      sourceId: sourceId,
      description: 'Avoir dû au client - $numero',
    );
  }

  Future<void> _validerAvantTransaction(
    List<LigneFactureInput> lignes, {
    required bool credit,
    int? clientId,
  }) async {
    if (credit && clientId == null) {
      throw const AppException(
        'facture.client_requis',
        'Une vente à crédit doit être rattachée à un client enregistré.',
      );
    }
    if (clientId != null) {
      final client = await (_db.select(_db.clients)
            ..where((row) => row.id.equals(clientId)))
          .getSingleOrNull();
      if (client == null) {
        throw const AppException('facture.client_absent', 'Client introuvable.');
      }
    }

    for (final ligne in lignes) {
      if (!paliersVente.contains(ligne.palier) ||
          ligne.quantite <= 0 ||
          ligne.prixUnitaire < 0) {
        throw const AppException(
          'facture.invalid_line',
          'Format, unité ou prix invalide.',
        );
      }
      final produit = await _produits.findById(ligne.produitId);
      if (produit == null) {
        throw AppException(
          'facture.produit_absent',
          'Produit introuvable: ${ligne.produitNom}',
        );
      }

      if (ligne.palier == palierGros || ligne.palier == palierDemiPack) {
        if ((ligne.quantite - ligne.quantite.roundToDouble()).abs() >=
            .000001) {
          throw AppException(
            'facture.unites_entieres',
            ligne.palier == palierGros
                ? 'Le nombre de cartons doit être entier.'
                : 'Le nombre de demi-cartons doit être entier.',
          );
        }
        final format = ligne.formatPackKg;
        if (format == null || format <= 0) {
          throw AppException(
            'facture.format_manquant',
            'Sélectionnez un format de carton pour ${ligne.produitNom}.',
          );
        }
        final lots = await (_db.select(_db.lotsStock)
              ..where((lot) =>
                  lot.produitId.equals(ligne.produitId) &
                  lot.statut.equals('actif') &
                  lot.formatPackKg.equals(format)))
            .get();
        if (lots.isEmpty) {
          throw AppException(
            'facture.aucun_lot',
            'Aucun lot actif au format ${format.toStringAsFixed(format == format.truncateToDouble() ? 0 : 1)} kg n’est disponible pour ${ligne.produitNom}.',
          );
        }

        final disponibleKg = ligne.palier == palierGros
            ? lots.fold<double>(
                0,
                (s, lot) =>
                    s + (lot.nbCartonsRestant ?? 0) * format,
              )
            : lots.fold<double>(
                0,
                (s, lot) =>
                    s +
                    (lot.kgVracRestant ?? 0) +
                    (lot.nbCartonsRestant ?? 0) * format,
              );
        final demandeKg = ligne.palier == palierGros
            ? ligne.quantite * format
            : ligne.quantite * (format / 2);
        if (disponibleKg + .000001 < demandeKg) {
          throw const AppException(
            'facture.stock_insuffisant',
            'Stock insuffisant pour ce format.',
          );
        }
      } else {
        final lots = await (_db.select(_db.lotsStock)
              ..where((lot) =>
                  lot.produitId.equals(ligne.produitId) &
                  lot.statut.equals('actif')))
            .get();
        final disponible = lots.fold<double>(
          0,
          (s, lot) =>
              s +
              (lot.kgVracRestant ?? 0) +
              (lot.nbCartonsRestant ?? 0) * (lot.formatPackKg ?? 0),
        );
        if (lots.isEmpty || disponible <= 0) {
          throw const AppException(
            'facture.aucun_lot',
            'Aucun lot disponible. Veuillez effectuer un approvisionnement.',
          );
        }
        if (disponible + .000001 < ligne.quantite) {
          throw const AppException(
            'facture.stock_insuffisant',
            'Stock insuffisant.',
          );
        }
      }
    }
  }

  /// Recherche une facture par id.
  Future<Facture?> findById(int id) => _guard(
        'facture.find',
        () => (_db.select(_db.factures)..where((t) => t.id.equals(id))).getSingleOrNull(),
      );

  /// Crée une facture avec ses lignes et mouvements de stock.
  Future<String> creerFacture({
    int? clientId,
    String? clientNom,
    required List<LigneFactureInput> lignes,
    required bool credit,
    String? modePaiement,
    double remise = 0,
    double tva = 0,
  }) =>
      _guard('facture.create', () async {
        if (lignes.isEmpty) {
          throw const AppException(
            'facture.empty',
            'La facture ne contient aucun article',
          );
        }
        final tauxRemise = remise.clamp(0, 100).toDouble();
        final tauxTva = tva.clamp(0, 100).toDouble();
        await _validerAvantTransaction(
          lignes,
          credit: credit,
          clientId: clientId,
        );

        return _db.transaction(() async {
          var nomClientEffectif = clientNom;
          if (clientId != null &&
              (nomClientEffectif == null || nomClientEffectif.trim().isEmpty)) {
            final client = await (_db.select(_db.clients)
                  ..where((row) => row.id.equals(clientId)))
                .getSingle();
            nomClientEffectif = client.nom;
          }
          final sequence = await _prochaineSequence();
          final numero = CodeGen.facture(sequence);
          final factureId = await _db.into(_db.factures).insert(
                FacturesCompanion(
                  numero: Value(numero),
                  clientId: Value(clientId),
                  clientNom: Value(nomClientEffectif),
                  total: const Value(0),
                  paye: const Value(0),
                  remise: Value(tauxRemise),
                  tva: Value(tauxTva),
                  statut: Value(credit ? 'credit' : 'payee'),
                  modePaiement:
                      Value(credit ? null : (modePaiement ?? 'especes')),
                ),
              );

          for (final ligne in lignes) {
            late final List<LigneConsommationLot> sorties;
            if (ligne.palier == palierGros) {
              sorties = await _lots.consommerGrosFIFO(
                produitId: ligne.produitId,
                nbCartons: ligne.quantite,
                formatPackKg: ligne.formatPackKg!,
                venteId: factureId,
              );
            } else if (ligne.palier == palierDemiPack) {
              sorties = await _lots.consommerDemiPackFIFO(
                produitId: ligne.produitId,
                nbDemiPacks: ligne.quantite,
                formatPackKg: ligne.formatPackKg!,
                venteId: factureId,
              );
            } else {
              sorties = await _lots.consommerDetailFIFO(
                produitId: ligne.produitId,
                quantiteKg: ligne.quantite,
                palier: palierDetail,
                venteId: factureId,
              );
            }

            final quantiteConsommee = sorties.fold<double>(
              0,
              (somme, sortie) => somme + sortie.quantiteKg,
            );
            if (quantiteConsommee <= 0) {
              throw const AppException(
                'facture.stock_insuffisant',
                'Stock insuffisant.',
              );
            }

            for (final sortie in sorties) {
              final estPack = sortie.palier == palierGros ||
                  sortie.palier == palierDemiPack;
              final quantiteCommerciale =
                  estPack ? sortie.nbCartons : sortie.quantiteKg;
              // L'interface transmet le prix affiché au panier. Les appels
              // métier historiques peuvent encore passer 0 pour demander le
              // prix du lot : ce fallback conserve la compatibilité sans
              // modifier un prix explicitement validé par l'utilisateur.
              final prixCommercial = ligne.prixUnitaire > 0
                  ? ligne.prixUnitaire
                  : sortie.prixVenteUnitaire;
              final brutHt = quantiteCommerciale * prixCommercial;
              final remiseLigne = brutHt * tauxRemise / 100;
              final unite = sortie.palier == palierGros
                  ? 'carton'
                  : sortie.palier == palierDemiPack
                      ? 'demi_carton'
                      : 'kg';
              final ligneValorisee = LigneVenteValorisee(
                quantiteCommerciale: quantiteCommerciale,
                uniteCommerciale: unite,
                formatPackKg: sortie.formatPackKg ?? 1,
                quantiteStockKg: sortie.quantiteKg,
                prixVenteUnitaireCommercial: prixCommercial,
                cumpUnitaireKg: sortie.coutUnitaire,
                remiseLigne: remiseLigne,
                tauxTva: tauxTva / 100,
              );
              await _db.into(_db.lignesFacture).insert(
                    LignesFactureCompanion(
                      factureId: Value(factureId),
                      produitId: Value(ligne.produitId),
                      produitNom: Value(ligne.produitNom),
                      quantite: Value(quantiteCommerciale),
                      prixUnitaire: Value(prixCommercial),
                      prixAchat: Value(sortie.coutUnitaire),
                      total: Value(ligneValorisee.totalTtc),
                      totalBrut: Value(ligneValorisee.chiffreAffairesBrutHt),
                      remiseMontant: Value(remiseLigne),
                      tvaMontant: Value(ligneValorisee.montantTva),
                      totalNetHt: Value(ligneValorisee.totalHt),
                      lotId: Value(sortie.lotId),
                      codeLot: Value(sortie.codeLot),
                      typeVente: Value(sortie.palier),
                      formatPack: Value(sortie.formatPackKg),
                      unite: Value(unite),
                      quantiteStockKg:
                          Value(ligneValorisee.quantiteStockKg),
                      coutTotalSortie:
                          Value(ligneValorisee.coutTotalSortie),
                      margeBrute: Value(ligneValorisee.margeBrute),
                    ),
                  );
            }
          }

          final totaux = await _db.customSelect(
            'SELECT COALESCE(SUM(total), 0) AS total_ttc, '
            'COALESCE(SUM(total_net_ht), 0) AS total_ht, '
            'COALESCE(SUM(tva_montant), 0) AS total_tva '
            'FROM lignes_facture WHERE facture_id = ?',
            variables: [Variable<int>(factureId)],
            readsFrom: {_db.lignesFacture},
          ).getSingle();
          final totalReel = totaux.read<double>('total_ttc');
          final totalHt = totaux.read<double>('total_ht');
          final totalTva = totaux.read<double>('total_tva');
          await (_db.update(_db.factures)
                ..where((row) => row.id.equals(factureId)))
              .write(
            FacturesCompanion(
              total: Value(totalReel),
              paye: Value(credit ? 0.0 : totalReel),
            ),
          );

          if (credit && clientId != null) {
            final client = await (_db.select(_db.clients)
                  ..where((row) => row.id.equals(clientId)))
                .getSingle();
            await (_db.update(_db.clients)
                  ..where((row) => row.id.equals(clientId)))
                .write(
              ClientsCompanion(solde: Value(client.solde + totalReel)),
            );
          }

          await _posterVenteComptable(
            factureId: factureId,
            numero: numero,
            clientId: clientId,
            credit: credit,
            modePaiement: modePaiement ?? 'especes',
            totalHt: totalHt,
            tvaCollectee: totalTva,
            totalTtc: totalReel,
          );

          await _db.into(_db.journalActions).insert(
                JournalActionsCompanion(
                  module: const Value('ventes'),
                  action: const Value('facture_creee'),
                  entite: const Value('factures'),
                  entiteId: Value('$factureId'),
                  detailsJson: Value(
                    '{"numero":"$numero","total":$totalReel}',
                  ),
                ),
              );
          await DiagnosticErpRepository(_db).synchroniserStocks();
          return numero;
        });
      });

  Future<Facture?> findByNumero(String numero) => _guard(
        'facture.find_numero',
        () => (_db.select(_db.factures)..where((t) => t.numero.equals(numero))).getSingleOrNull(),
      );

  /// Charge les lignes d'une facture.
  Future<List<LignesFactureData>> lignesFacture(int factureId) => _guard(
        'facture.lignes',
        () => (_db.select(_db.lignesFacture)..where((ligne) => ligne.factureId.equals(factureId))).get(),
      );

  /// Encaisse tout ou partie d'une facture à crédit et réduit le solde client.
  Future<void> encaisserCredit(
    int factureId,
    double montant,
    String modePaiement,
  ) =>
      _guard('facture.encaisser', () async {
        if (montant <= 0) {
          throw const AppException(
            'facture.montant',
            'Le montant doit être positif',
          );
        }
        await _db.transaction(() async {
          final facture = await findById(factureId);
          if (facture == null) {
            throw const AppException('facture.absente', 'Facture introuvable');
          }
          final restant = facture.total - facture.paye;
          if (restant <= .001 || facture.statut != 'credit') {
            throw const AppException(
              'facture.soldee',
              'Cette facture est déjà soldée',
            );
          }
          final encaisse = montant > restant ? restant : montant;
          final nouveauPaye = facture.paye + encaisse;
          final soldee = nouveauPaye >= facture.total - .001;
          await (_db.update(_db.factures)
                ..where((row) => row.id.equals(factureId)))
              .write(
            FacturesCompanion(
              paye: Value(nouveauPaye),
              statut: Value(soldee ? 'payee' : 'credit'),
              modePaiement: Value(modePaiement),
            ),
          );

          if (facture.clientId != null) {
            final client = await (_db.select(_db.clients)
                  ..where((row) => row.id.equals(facture.clientId!)))
                .getSingleOrNull();
            if (client != null) {
              await (_db.update(_db.clients)
                    ..where((row) => row.id.equals(client.id)))
                  .write(
                ClientsCompanion(
                  solde: Value((client.solde - encaisse).clamp(0, double.infinity).toDouble()),
                ),
              );
            }
          }

          await _db.customStatement(
            'INSERT INTO client_payments '
            '(facture_id, client_id, montant, mode_paiement, note) '
            'VALUES (?, ?, ?, ?, ?)',
            [
              factureId,
              facture.clientId,
              encaisse,
              modePaiement,
              'Règlement facture ${facture.numero}',
            ],
          );
          await _posterEncaissementComptable(
            factureId: factureId,
            numero: facture.numero,
            montant: encaisse,
            modePaiement: modePaiement,
          );
        });
      });


  /// Annule une facture sans supprimer son historique. Le reliquat de stock
  /// est réintégré dans les lots d'origine, la créance ouverte est supprimée
  /// et tout montant déjà encaissé donne lieu à un avoir client traçable.
  Future<void> annulerFacture(
    int id, {
    String motif = 'annulation_manuelle',
  }) =>
      _guard('facture.annuler', () async {
        await _db.transaction(() async {
          final facture = await findById(id);
          if (facture == null) {
            throw const AppException(
              'facture.absente',
              'Facture introuvable.',
            );
          }
          if (facture.statut == 'annulee') {
            throw const AppException(
              'facture.deja_annulee',
              'Facture déjà annulée.',
            );
          }

          final lignes = await lignesFacture(id);
          for (final ligne in lignes) {
            if (ligne.lotId == null) {
              throw const AppException(
                'facture.annulation_lot_absent',
                'Annulation impossible : lot d’origine absent.',
              );
            }
            final lot = await (_db.select(_db.lotsStock)
                  ..where((row) => row.id.equals(ligne.lotId!)))
                .getSingleOrNull();
            if (lot == null || lot.statut == 'annule') {
              throw AppException(
                'facture.annulation_lot_absent',
                'Le lot d’origine de ${ligne.produitNom} est absent ou annulé.',
              );
            }

            final produitAvant = await _produits.findById(ligne.produitId);
            final stockAvant = produitAvant?.stockTotalKg ??
                await _lots.quantiteActiveKg(ligne.produitId);
            final venteCarton = ligne.typeVente == palierGros;
            final quantiteKg = ligne.quantiteStockKg > 0
                ? ligne.quantiteStockKg
                : venteCarton
                    ? ligne.quantite *
                        (ligne.formatPack ?? lot.formatPackKg ?? 0)
                    : ligne.quantite;
            if (quantiteKg <= 0) continue;

            await (_db.update(_db.lotsStock)
                  ..where((row) => row.id.equals(lot.id)))
                .write(
              LotsStockCompanion(
                quantiteRestante: Value(lot.quantiteRestante + quantiteKg),
                quantiteVendue: Value(
                  (lot.quantiteVendue - quantiteKg)
                      .clamp(0.0, double.infinity)
                      .toDouble(),
                ),
                nbCartonsRestant: venteCarton
                    ? Value((lot.nbCartonsRestant ?? 0) + ligne.quantite)
                    : const Value.absent(),
                kgVracRestant: venteCarton
                    ? const Value.absent()
                    : Value((lot.kgVracRestant ?? 0) + quantiteKg),
                statut: const Value('actif'),
              ),
            );
            await _lots.synchroniserProduit(ligne.produitId);
            final produitApres = await _produits.findById(ligne.produitId);
            await _db.into(_db.stockMovements).insert(
                  StockMovementsCompanion(
                    produitId: Value(ligne.produitId),
                    typeMouvement: const Value('ANNULATION_VENTE'),
                    quantite: Value(quantiteKg),
                    stockAvant: Value(stockAvant),
                    stockApres: Value(
                      produitApres?.stockTotalKg ?? stockAvant + quantiteKg,
                    ),
                    coutUnitaire: Value(ligne.prixAchat),
                    coutTotal: Value(ligne.coutTotalSortie),
                    referenceDocument: Value('ANNUL-${facture.numero}'),
                  ),
                );
          }

          final montantPaye = facture.paye
              .clamp(0.0, facture.total)
              .toDouble();
          final montantImpayee = (facture.total - montantPaye)
              .clamp(0.0, double.infinity)
              .toDouble();
          if (facture.clientId != null && montantImpayee > .001) {
            final client = await (_db.select(_db.clients)
                  ..where((row) => row.id.equals(facture.clientId!)))
                .getSingleOrNull();
            if (client != null) {
              await (_db.update(_db.clients)
                    ..where((row) => row.id.equals(client.id)))
                  .write(
                ClientsCompanion(
                  solde: Value(
                    (client.solde - montantImpayee)
                        .clamp(0.0, double.infinity)
                        .toDouble(),
                  ),
                ),
              );
            }
          }

          if (montantPaye > .001) {
            final numeroAvoir =
                'AV-ANN-${facture.numero}-${DateTime.now().millisecondsSinceEpoch}';
            await _db.customStatement(
              'INSERT INTO credit_notes '
              '(facture_id, numero, montant, raison, statut) '
              'VALUES (?, ?, ?, ?, ?)',
              [
                facture.id,
                numeroAvoir,
                montantPaye,
                'Annulation facture : $motif',
                'ouvert',
              ],
            );
          }

          final totaux = await _db.customSelect(
            'SELECT COALESCE(SUM(total_net_ht), 0.0) AS ht, '
            'COALESCE(SUM(tva_montant), 0.0) AS tva '
            'FROM lignes_facture WHERE facture_id = ?',
            variables: [Variable<int>(id)],
            readsFrom: {_db.lignesFacture},
          ).getSingle();
          await _posterAnnulationComptable(
            factureId: id,
            numero: facture.numero,
            totalHt: totaux.read<num>('ht').toDouble(),
            tvaCollectee: totaux.read<num>('tva').toDouble(),
            montantPaye: montantPaye,
            montantImpayee: montantImpayee,
          );

          await (_db.update(_db.factures)
                ..where((table) => table.id.equals(id)))
              .write(
            const FacturesCompanion(statut: Value('annulee')),
          );
          await _db.into(_db.journalActions).insert(
                JournalActionsCompanion(
                  module: const Value('ventes'),
                  action: const Value('facture_annulee'),
                  entite: const Value('factures'),
                  entiteId: Value('$id'),
                  detailsJson: Value(
                    '{"numero":"${facture.numero}","motif":"$motif",'
                    '"total":${facture.total},"avoir":$montantPaye}',
                  ),
                ),
              );
        });
      });

  /// @deprecated Utiliser [annulerFacture] — la suppression physique viole
  /// l'intégrité référentielle (lignes_facture) et efface l'historique.
  @Deprecated('Utiliser annulerFacture()')
  Future<void> delete(int id) => annulerFacture(id, motif: 'suppression_legacy');

  /// Historique des ventes d'un client.
  Stream<List<Facture>> watchHistoriqueClient(int clientId) =>
      (_db.select(_db.factures)..where((t) => t.clientId.equals(clientId))).watch();
}

final factureRepositoryProvider = Provider<FactureRepository>(
  (ref) => FactureRepository(
    ref.watch(databaseProvider),
    ref.watch(produitRepositoryProvider),
    ref.watch(lotRepositoryProvider),
  ),
);
