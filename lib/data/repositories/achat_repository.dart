import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../../core/services/cump_service.dart';
import '../../core/utils/code_generator.dart';
import '../database/database.dart';
import 'stats_repository.dart';
import '../database/providers.dart';
import 'produit_repository.dart';
import 'pagination.dart';
import 'diagnostic_erp_repository.dart';
import 'lot_repository.dart';

/// Ligne d'achat validée.
class LigneAchatInput {
  final int produitId;
  final String produitNom;
  final double quantite;
  final double prixUnitaire;
  final double? formatPackKg;
  final double? nbCartons;
  final double fraisAnnexes;
  final double? prixGrosPack;
  final double? prixAchatCarton;
  final DateTime? datePeremption;
  final double? poidsDemiPackKg;
  final double? prixDemiPack;
  final double? prixDetailKg;

  const LigneAchatInput({
    required this.produitId,
    required this.produitNom,
    required this.quantite,
    required this.prixUnitaire,
    this.formatPackKg,
    this.nbCartons,
    this.fraisAnnexes = 0,
    this.prixGrosPack,
    this.prixAchatCarton,
    this.datePeremption,
    this.poidsDemiPackKg,
    this.prixDemiPack,
    this.prixDetailKg,
  });

  bool get parCartons => formatPackKg != null && nbCartons != null && formatPackKg! > 0 && nbCartons! > 0;
  double get quantiteEffective => parCartons ? formatPackKg! * nbCartons! : quantite;
  double get total => quantiteEffective * prixUnitaire + fraisAnnexes;
  double get coutReelUnitaire => quantiteEffective <= 0 ? prixUnitaire : ((quantiteEffective * prixUnitaire) + fraisAnnexes) / quantiteEffective;
}

/// Repository des bons d'achat et du prix moyen pondéré.
class AchatRepository {
  final AppDatabase _db;
  final ProduitRepository _produits;
  late final LotRepository _lots = LotRepository(_db);
  late final StatsRepository _stats = StatsRepository(_db);
  AchatRepository(this._db, this._produits);

  Future<T> _guard<T>(String c, Future<T> Function() f) async {
    try {
      return await f();
    } on AppException {
      rethrow;
    } catch (e) {
      throw AppException(c, 'Erreur achat', e);
    }
  }

  Future<void> _ecriture({
    required String compte,
    required double debit,
    required double credit,
    required int bonId,
    required String description,
  }) async {
    if (debit <= 0 && credit <= 0) return;
    await _db.into(_db.accountingEntries).insert(
      AccountingEntriesCompanion(
        journal: const Value('ACH'),
        accountCode: Value(compte),
        debit: Value(debit),
        credit: Value(credit),
        sourceType: const Value('achat'),
        sourceId: Value('$bonId'),
        description: Value(description),
        entryDate: Value(DateTime.now()),
      ),
    );
  }

  Future<void> _posterAchatComptable({
    required int bonId,
    required double total,
    required bool credit,
    required bool contrepassation,
  }) async {
    await _ecriture(
      compte: '310000',
      debit: contrepassation ? 0 : total,
      credit: contrepassation ? total : 0,
      bonId: bonId,
      description: contrepassation
          ? 'Contrepassation de l’achat'
          : 'Entrée de stock sur achat',
    );
    await _ecriture(
      compte: credit ? '401000' : '530000',
      debit: contrepassation ? total : 0,
      credit: contrepassation ? 0 : total,
      bonId: bonId,
      description: contrepassation
          ? 'Contrepassation du financement de l’achat'
          : (credit ? 'Dette fournisseur' : 'Décaissement achat'),
    );
  }

  /// Observe les bons d'achat.
  Stream<List<BonsAchatData>> watchAll() => watchPage();
  Stream<List<BonsAchatData>> watchPage([PageRequest page = const PageRequest()]) =>
      (_db.select(_db.bonsAchat)
            ..orderBy([(t) => OrderingTerm.desc(t.date)])
            ..limit(page.safeSize, offset: page.offset))
          .watch();

  /// Valide un bon d'achat et met à jour le PMP.
  Future<String> validerBon({
    int? fournisseurId,
    String? fournisseurNom,
    required List<LigneAchatInput> lignes,
    bool credit = false,
  }) =>
      _guard(
        'achat.valider',
        () async => _db.transaction(() async {
          if (lignes.isEmpty) {
            throw const AppException(
              'achat.lignes_vides',
              'Ajoutez au moins une ligne au bon d’achat.',
            );
          }
          if (credit && fournisseurId == null) {
            throw const AppException(
              'achat.fournisseur_requis',
              'Un achat à crédit doit être rattaché à un fournisseur.',
            );
          }
          if (fournisseurId != null) {
            final fournisseur = await (_db.select(_db.fournisseurs)
                  ..where((row) => row.id.equals(fournisseurId)))
                .getSingleOrNull();
            if (fournisseur == null) {
              throw const AppException(
                'achat.fournisseur_absent',
                'Le fournisseur sélectionné est introuvable.',
              );
            }
            fournisseurNom ??= fournisseur.nom;
          }
          for (final l in lignes) {
            if (l.quantiteEffective <= 0 || l.prixUnitaire <= 0) {
              throw AppException(
                'achat.quantite_prix_invalide',
                'Quantité et prix doivent être strictement positifs pour ${l.produitNom}',
              );
            }
          }
          final seq = await _db.customSelect(
            'SELECT COALESCE(MAX(id), 0) + 1 AS sequence FROM bons_achat',
            readsFrom: {_db.bonsAchat},
          ).getSingle();
          final numero = CodeGen.achat(seq.read<int>('sequence'));
          final total = lignes.fold<double>(0, (s, l) => s + l.total);
          final bid = await _db.into(_db.bonsAchat).insert(BonsAchatCompanion(
                numero: Value(numero),
                fournisseurId: Value(fournisseurId),
                fournisseurNom: Value(fournisseurNom),
                total: Value(total),
                paye: Value(credit ? 0 : total),
                statut: Value(credit ? 'credit' : 'recu'),
              ));
          for (final l in lignes) {
            await _db.into(_db.lignesAchat).insert(LignesAchatCompanion(
                  bonId: Value(bid),
                  produitId: Value(l.produitId),
                  produitNom: Value(l.produitNom),
                  quantite: Value(l.quantiteEffective),
                  prixUnitaire: Value(l.prixUnitaire),
                  total: Value(l.total),
                ));
            final p = await _produits.findById(l.produitId);
            if (p == null) {
              throw AppException(
                'achat.produit_absent',
                'Le produit ${l.produitNom} est introuvable.',
              );
            }
            final quantite = l.quantiteEffective;
            if (quantite <= 0 || l.prixUnitaire <= 0) {
              throw AppException('achat.quantite_prix_invalide', 'Quantité et prix doivent être positifs pour ${l.produitNom}');
            }
            // Quantité réellement disponible AVANT l'entrée, calculée depuis
            // les lots actifs (jamais depuis stockKg + stockCartons *
            // poidsParCarton seul : plusieurs lots peuvent avoir des formats
            // différents). Cf. CumpService et section 4.2 du cahier des charges.
            final quantiteAvantKg = await _lots.quantiteActiveKg(l.produitId);
            final cumpAvant = p.cumpUnitaire > 0 ? p.cumpUnitaire : p.prixAchat;
            final resultatCump = CumpService.recalculerCump(
              quantiteAvantKg: quantiteAvantKg,
              cumpAvant: cumpAvant,
              quantiteEntreeKg: quantite,
              coutReelUnitaireEntree: l.coutReelUnitaire,
            );
            final pmp = resultatCump.nouveauCump;
            await _produits.update(
              l.produitId,
              ProduitsCompanion(prixAchat: Value(pmp), cumpUnitaire: Value(pmp)),
            );
            final format = l.formatPackKg ?? p.poidsParCarton;
            // Une réception en vrac ne doit jamais générer des cartons
            // virtuels en plus des kilogrammes reçus.
            final nbCartons = l.parCartons ? l.nbCartons! : 0.0;
            final prixAchatCarton = l.prixAchatCarton ?? l.prixUnitaire * format;
            final prixVenteCarton = l.prixGrosPack ?? prixVenteCartonActif(p, format: format);
            final prixVenteCartonSecurise = prixVenteCarton > 0 ? prixVenteCarton : (p.prixVente * format);
            await _lots.creerReception(
              produitId: l.produitId,
              bonAchatId: bid,
              fournisseurId: fournisseurId,
              reference: numero,
              nbCartons: nbCartons,
              formatPackKg: format,
              prixAchatCarton: prixAchatCarton,
              prixVenteCarton: prixVenteCartonSecurise,
              prixVenteKg: l.prixDetailKg ?? p.prixVente,
              kgVracInitial: l.parCartons ? 0 : quantite,
              fraisAnnexes: l.fraisAnnexes,
              prixDemiPack: l.prixDemiPack,
              datePeremption: l.datePeremption ?? p.datePeremption,
            );
          }
          if (credit && fournisseurId != null) {
            final fournisseur = await (_db.select(_db.fournisseurs)
                  ..where((row) => row.id.equals(fournisseurId)))
                .getSingle();
            await (_db.update(_db.fournisseurs)
                  ..where((row) => row.id.equals(fournisseurId)))
                .write(
              FournisseursCompanion(solde: Value(fournisseur.solde + total)),
            );
          }
          await _posterAchatComptable(
            bonId: bid,
            total: total,
            credit: credit,
            contrepassation: false,
          );
          await DiagnosticErpRepository(_db).synchroniserStocks();
          await _db.into(_db.journalActions).insert(JournalActionsCompanion(
                module: const Value('achats'),
                action: const Value('bon_valide'),
                entite: const Value('bons_achat'),
                entiteId: Value('$bid'),
                detailsJson: Value('{"numero":"$numero","total":$total}'),
              ));
          return numero;
        }),
      );

  /// Annule un bon d'achat : retire le stock rentré et invalide les lots créés.
  Future<void> annulerBon(int id, {String motif = 'annulation_manuelle'}) =>
      _guard('achat.annuler', () async {
        await _db.transaction(() async {
          final bon = await (_db.select(_db.bonsAchat)..where((t) => t.id.equals(id))).getSingleOrNull();
          if (bon == null) {
            throw const AppException('achat.absent', 'Bon introuvable');
          }
          if (bon.statut == 'annule') {
            throw const AppException('achat.deja_annule', 'Bon déjà annulé');
          }

          final paiements = await _db.customSelect(
            'SELECT COALESCE(SUM(montant), 0.0) AS total '
            'FROM supplier_payments WHERE bon_achat_id = ?',
            variables: [Variable<int>(id)],
          ).getSingle();
          final totalPaiements = paiements.read<num>('total').toDouble();
          if (totalPaiements > .000001) {
            throw const AppException(
              'achat.deja_regle',
              'Ce bon possède déjà des règlements. Utilisez un retour ou un '
              'avoir fournisseur au lieu d’une annulation directe.',
            );
          }

          final lignes = await (_db.select(_db.lignesAchat)
                ..where((ligne) => ligne.bonId.equals(id)))
              .get();
          final produitsTouches = lignes.map((ligne) => ligne.produitId).toSet();
          for (final produitId in produitsTouches) {
            final lotsDuBon = await (_db.select(_db.lotsStock)
                  ..where((lot) =>
                      lot.bonAchatId.equals(id) &
                      lot.produitId.equals(produitId)))
                .get();
            for (final lot in lotsDuBon) {
              if (lot.quantiteVendue > .0001 || lot.quantitePerdue > .0001) {
                throw AppException(
                  'achat.lot_partiellement_vendu',
                  'Le lot ${lot.reference} a déjà été partiellement vendu ou '
                  'perdu : utilisez un retour fournisseur.',
                );
              }
            }

            final produitAvant = await _produits.findById(produitId);
            final stockAvant = produitAvant?.stockTotalKg ??
                await _lots.quantiteActiveKg(produitId);
            final quantiteRetiree = lotsDuBon.fold<double>(
              0,
              (somme, lot) =>
                  somme +
                  (lot.kgVracRestant ?? 0) +
                  (lot.nbCartonsRestant ?? 0) * (lot.formatPackKg ?? 0),
            );
            await (_db.update(_db.lotsStock)
                  ..where((lot) =>
                      lot.bonAchatId.equals(id) &
                      lot.produitId.equals(produitId)))
                .write(
              const LotsStockCompanion(
                quantiteRestante: Value(0),
                kgVracRestant: Value(0),
                nbCartonsRestant: Value(0),
                statut: Value('annule'),
              ),
            );
            await _lots.synchroniserProduit(produitId);
            await _recalculerCumpDepuisLots(produitId);
            final produitApres = await _produits.findById(produitId);
            await _db.into(_db.stockMovements).insert(
                  StockMovementsCompanion(
                    produitId: Value(produitId),
                    typeMouvement: const Value('ANNULATION_ACHAT'),
                    quantite: Value(-quantiteRetiree),
                    stockAvant: Value(stockAvant),
                    stockApres: Value(produitApres?.stockTotalKg ?? 0),
                    coutUnitaire: Value(produitAvant?.cumpUnitaire ?? 0),
                    coutTotal: Value(
                      quantiteRetiree * (produitAvant?.cumpUnitaire ?? 0),
                    ),
                    referenceDocument: Value('ANNUL-${bon.numero}'),
                  ),
                );
          }

          if (bon.fournisseurId != null && bon.statut == 'credit') {
            final resteDu = (bon.total - bon.paye)
                .clamp(0.0, double.infinity)
                .toDouble();
            if (resteDu > 0) {
              final fournisseur = await (_db.select(_db.fournisseurs)
                    ..where((row) => row.id.equals(bon.fournisseurId!)))
                  .getSingleOrNull();
              if (fournisseur != null) {
                await (_db.update(_db.fournisseurs)
                      ..where((row) => row.id.equals(fournisseur.id)))
                    .write(
                  FournisseursCompanion(
                    solde: Value(
                      (fournisseur.solde - resteDu)
                          .clamp(0.0, double.infinity)
                          .toDouble(),
                    ),
                  ),
                );
              }
            }
          }
          await _posterAchatComptable(
            bonId: id,
            total: bon.total,
            credit: bon.statut == 'credit',
            contrepassation: true,
          );

          await (_db.update(_db.bonsAchat)..where((t) => t.id.equals(id)))
              .write(const BonsAchatCompanion(statut: Value('annule')));
          await _db.into(_db.journalActions).insert(JournalActionsCompanion(
                module: const Value('achats'),
                action: const Value('bon_annule'),
                entite: const Value('bons_achat'),
                entiteId: Value('$id'),
                detailsJson: Value('{"numero":"${bon.numero}","motif":"$motif"}'),
              ));
        });
        // Aucun trigger SQL ne couvre les achats : on répercute
        // explicitement sur les statistiques (section 12).
        await _stats.reparerCoherence();
      });

  /// Recalcule le CUMP d'un produit à partir de la valeur et de la quantité
  /// réelles de ses lots actifs. Utilisé après toute annulation d'achat afin
  /// que le CUMP ne conserve jamais la trace d'une entrée annulée.
  Future<void> _recalculerCumpDepuisLots(int produitId) async {
    final lotsActifs = await (_db.select(_db.lotsStock)
          ..where((lot) => lot.produitId.equals(produitId) & lot.statut.equals('actif')))
        .get();
    var valeurTotale = 0.0;
    var quantiteTotale = 0.0;
    for (final lot in lotsActifs) {
      final quantiteLot = (lot.kgVracRestant ?? 0) + (lot.nbCartonsRestant ?? 0) * (lot.formatPackKg ?? 0);
      final coutLot = lot.coutReelUnitaire ?? lot.prixUnitaire;
      valeurTotale += quantiteLot * coutLot;
      quantiteTotale += quantiteLot;
    }
    final p = await _produits.findById(produitId);
    final nouveauCump = quantiteTotale <= 0 ? 0.0 : valeurTotale / quantiteTotale;
    if (p != null) {
      await _produits.update(
        produitId,
        ProduitsCompanion(cumpUnitaire: Value(nouveauCump), prixAchat: Value(nouveauCump)),
      );
    }
  }

  @Deprecated('Utiliser annulerBon()')
  Future<void> delete(int id) => annulerBon(id, motif: 'suppression_legacy');
}

final achatRepositoryProvider = Provider<AchatRepository>(
  (ref) => AchatRepository(ref.watch(databaseProvider), ref.watch(produitRepositoryProvider)),
);
