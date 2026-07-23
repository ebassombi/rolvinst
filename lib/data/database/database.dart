import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

class Produits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get code => text().unique()();
  TextColumn get nom => text()();
  TextColumn get categorie => text().nullable()();
  TextColumn get unite => text().withDefault(const Constant('kg'))();
  RealColumn get prixAchat => real().withDefault(const Constant(0))();
  RealColumn get prixVente => real().withDefault(const Constant(0))();
  // Déprécié: les prix actifs vivent désormais sur LotsStock par palier.
  RealColumn get prix10kg => real().nullable()();
  // Déprécié: conservé pour compatibilité imports/historique.
  RealColumn get prix15kg => real().nullable()();
  RealColumn get stock => real().withDefault(const Constant(0))();
  RealColumn get stockKg => real().withDefault(const Constant(0))();
  RealColumn get stockCartons => real().withDefault(const Constant(0))();
  RealColumn get poidsParCarton => real().withDefault(const Constant(15))();
  RealColumn get seuilAlerte => real().withDefault(const Constant(10))();
  DateTimeColumn get datePeremption => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  // CUMP (coût unitaire moyen pondéré) par kilogramme, seule source de
  // valorisation comptable officielle (voir CumpService). `prixAchat` reste
  // maintenu en parallèle pour compatibilité mais ne doit plus diverger.
  RealColumn get cumpUnitaire => real().withDefault(const Constant(0))();
  // Stock TOTAL réel en kg, cartons fermés inclus
  // (= SUM(kgVracRestant + nbCartonsRestant*formatPackKg) sur tous les lots
  // actifs). `stockKg` ne reflète que le vrac ouvert : ne jamais utiliser
  // `stockKg` seul pour une alerte de rupture, sous peine de déclarer épuisé
  // un produit qui a en réalité dix cartons fermés en stock (section 18).
  RealColumn get stockTotalKg => real().withDefault(const Constant(0))();
}

class Fournisseurs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nom => text()();
  TextColumn get telephone => text().nullable()();
  TextColumn get adresse => text().nullable()();
  RealColumn get solde => real().withDefault(const Constant(0))();
}

class Clients extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nom => text()();
  TextColumn get telephone => text().nullable()();
  TextColumn get adresse => text().nullable()();
  RealColumn get solde => real().withDefault(const Constant(0))();
}

class Factures extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get numero => text().unique()();
  IntColumn get clientId => integer().nullable().references(Clients, #id)();
  TextColumn get clientNom => text().nullable()();
  RealColumn get total => real()();
  RealColumn get paye => real().withDefault(const Constant(0))();
  RealColumn get remise => real().withDefault(const Constant(0))();
  RealColumn get tva => real().withDefault(const Constant(0))();
  TextColumn get statut => text().withDefault(const Constant('payee'))();
  TextColumn get modePaiement => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
}

class LignesFacture extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get factureId => integer().references(Factures, #id)();
  IntColumn get produitId => integer().references(Produits, #id)();
  TextColumn get produitNom => text()();
  RealColumn get quantite => real()();
  RealColumn get prixUnitaire => real()();
  RealColumn get prixAchat => real().withDefault(const Constant(0))();
  // Montants de ligne : le total final est TTC. Les colonnes dédiées
  // conservent le brut, la remise, la taxe et le net HT afin que les marges
  // et les retours soient toujours calculés sur les montants réellement
  // facturés.
  RealColumn get total => real()();
  RealColumn get totalBrut => real().withDefault(const Constant(0))();
  RealColumn get remiseMontant => real().withDefault(const Constant(0))();
  RealColumn get tvaMontant => real().withDefault(const Constant(0))();
  RealColumn get totalNetHt => real().withDefault(const Constant(0))();
  IntColumn get lotId => integer().nullable().references(LotsStock, #id)();
  TextColumn get codeLot => text().nullable()();
  TextColumn get typeVente => text().nullable()();
  RealColumn get formatPack => real().nullable()();
  TextColumn get unite => text().nullable()();
  // Modèle de ligne de vente correct (section 5/8) : la quantité commerciale
  // (`quantite`, en cartons pour le gros) est distincte de la quantité RÉELLE
  // sortie du stock en kg. `coutTotalSortie` et `margeBrute` sont figés au
  // moment de la vente par CumpService et ne doivent JAMAIS être recalculés
  // en mélangeant une quantité en cartons avec un coût par kilogramme.
  RealColumn get quantiteStockKg => real().withDefault(const Constant(0))();
  RealColumn get coutTotalSortie => real().withDefault(const Constant(0))();
  RealColumn get margeBrute => real().withDefault(const Constant(0))();
  // Faux si le coût de cette ligne a été reconstruit depuis une donnée
  // historique incomplète (prix_achat absent avant l'introduction du CUMP)
  // : `coutTotalSortie`/`margeBrute` valent alors 0 par nécessité technique
  // mais NE DOIVENT PAS être présentés comme une marge réelle de 100% — les
  // écrans doivent afficher « coût inconnu » plutôt que ce chiffre lorsque
  // ce flag est faux (section 21).
  BoolColumn get coutFiable => boolean().withDefault(const Constant(true))();
}

class BonsAchat extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get numero => text().unique()();
  IntColumn get fournisseurId => integer().nullable().references(Fournisseurs, #id)();
  TextColumn get fournisseurNom => text().nullable()();
  RealColumn get total => real()();
  RealColumn get paye => real().withDefault(const Constant(0))();
  TextColumn get statut => text().withDefault(const Constant('recu'))();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
}

class LignesAchat extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get bonId => integer().references(BonsAchat, #id)();
  IntColumn get produitId => integer().references(Produits, #id)();
  TextColumn get produitNom => text()();
  RealColumn get quantite => real()();
  RealColumn get prixUnitaire => real()();
  RealColumn get total => real()();
}

class LotsStock extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get produitId => integer().references(Produits, #id)();
  IntColumn get bonAchatId => integer().nullable().references(BonsAchat, #id)();
  IntColumn get fournisseurId => integer().nullable().references(Fournisseurs, #id)();
  TextColumn get reference => text()();
  RealColumn get quantiteInitiale => real()();
  RealColumn get quantiteRestante => real()();
  RealColumn get quantiteVendue => real().withDefault(const Constant(0))();
  RealColumn get quantitePerdue => real().withDefault(const Constant(0))();
  RealColumn get prixUnitaire => real()();
  RealColumn get prixAchatCarton => real().nullable()();
  RealColumn get coutReelUnitaire => real().nullable()();
  RealColumn get formatPackKg => real().nullable()();
  RealColumn get nbCartonsInitial => real().nullable()();
  RealColumn get nbCartonsRestant => real().nullable()();
  RealColumn get kgVracRestant => real().nullable()();
  RealColumn get fraisAnnexes => real().nullable()();
  RealColumn get prixGrosPack => real().nullable()();
  RealColumn get poidsDemiPackKg => real().nullable()();
  RealColumn get prixDemiPack => real().nullable()();
  RealColumn get prixDetailKg => real().nullable()();
  DateTimeColumn get datePeremption => dateTime().nullable()();
  TextColumn get cleLot => text().nullable()();
  DateTimeColumn get dateEntree => dateTime().withDefault(currentDateAndTime)();
  // Statut du lot: actif | epuise | annule | retourne (section 10).
  // Toutes les requêtes de vente/perte doivent filtrer sur 'actif'.
  TextColumn get statut => text().withDefault(const Constant('actif'))();
}

/// Retour client, partiel ou total, sur une ligne de vente déjà facturée.
/// Ne modifie jamais silencieusement l'historique : chaque retour est un
/// événement tracé (quantité, motif, conformité, lot d'origine, montant
/// remboursé, coût repris) qui vient ensuite ajuster la ligne de facture et
/// la facture concernées — jamais une suppression.
class RetoursClients extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get factureId => integer().references(Factures, #id)();
  IntColumn get ligneFactureId => integer().references(LignesFacture, #id)();
  IntColumn get produitId => integer().references(Produits, #id)();
  TextColumn get produitNom => text()();
  RealColumn get quantiteKg => real()();
  // Lot d'origine de la vente, si identifié.
  IntColumn get lotOrigineId => integer().nullable().references(LotsStock, #id)();
  // Lot où la marchandise retournée est effectivement replacée : soit le
  // lot d'origine réactivé, soit un lot neuf (réintégration), soit un lot
  // de quarantaine (non conforme, non vendable).
  IntColumn get lotDestinationId => integer().nullable().references(LotsStock, #id)();
  // true = remis en stock vendable ; false = mis en quarantaine.
  BoolColumn get conforme => boolean()();
  RealColumn get montantRembourse => real().withDefault(const Constant(0))();
  RealColumn get coutRepris => real().withDefault(const Constant(0))();
  TextColumn get motif => text().withDefault(const Constant('retour_client'))();
  TextColumn get note => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
  // 'actif' | 'annulee' — un retour n'est jamais supprimé physiquement.
  TextColumn get statut => text().withDefault(const Constant('actif'))();
}

class Pertes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get produitId => integer().references(Produits, #id)();
  TextColumn get produitNom => text()();
  RealColumn get quantite => real()();
  RealColumn get valeur => real()();
  TextColumn get motif => text()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
  // 'active' | 'annulee'. Une perte annulée doit rester en base pour la
  // traçabilité (section 17) mais ne doit plus jamais être comptée dans les
  // statistiques (section 12).
  TextColumn get statut => text().withDefault(const Constant('active'))();
}

/// Journal d'événements GÉNÉRIQUES sans quantité chiffrée avant/après (voir
/// [ProduitRepository.logMouvement]). Pour tout mouvement de stock avec
/// quantité, utiliser exclusivement `StockMovements` ci-dessous, qui porte
/// stockAvant/stockApres/coutUnitaire — ces deux tables coexistaient
/// autrefois pour le même usage (section 20), ce n'est plus le cas.
class MouvementsStock extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get produitId => integer().references(Produits, #id)();
  TextColumn get type => text()();
  RealColumn get quantite => real()();
  TextColumn get reference => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
}


// Le module RH (Employes, Presences, Avances, Salaires) a été supprimé
// définitivement (section 19). Ces tables ne sont plus déclarées ici et ne
// sont donc plus jamais créées par `createAll()`. Sur les bases existantes,
// la migration `from < 15` (voir `_supprimerAncienModulePersonnel`) les
// détruit une fois pour toutes via `DROP TABLE IF EXISTS`.

class Depenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get lotId => integer().nullable().references(LotsStock, #id)();
  TextColumn get libelle => text()();
  TextColumn get categorie => text().nullable()();
  RealColumn get montant => real()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
  TextColumn get note => text().nullable()();
  // 'active' | 'annulee'. Une dépense n'est jamais supprimée physiquement
  // (section 17) : on la marque annulée et on l'exclut de tous les agrégats.
  TextColumn get statut => text().withDefault(const Constant('active'))();
}


/// Journal ERP append-only: source de vérité stock professionnelle.
/// Source UNIQUE d'audit des mouvements de stock chiffrés (quantité, stock
/// avant/après, coût). Alimentée par [ProduitRepository.ajusterStock] et
/// [ProduitRepository.ajusterStockCartons].
class StockMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
  IntColumn get produitId => integer().references(Produits, #id)();
  TextColumn get typeMouvement => text()();
  RealColumn get quantite => real()();
  RealColumn get stockAvant => real()();
  RealColumn get stockApres => real()();
  RealColumn get coutUnitaire => real().withDefault(const Constant(0))();
  RealColumn get coutTotal => real().withDefault(const Constant(0))();
  TextColumn get utilisateur => text().nullable()();
  TextColumn get referenceDocument => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

/// Stocks logistiques distincts: carton 10kg, carton 15kg et détail.
class StockFormats extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get produitId => integer().references(Produits, #id)();
  RealColumn get formatKg => real()();
  RealColumn get nbCartons => real().withDefault(const Constant(0))();
  RealColumn get poidsTotal => real().withDefault(const Constant(0))();
  RealColumn get prixAchat => real().withDefault(const Constant(0))();
  RealColumn get prixVente => real().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

/// Traçabilité des transferts gros vers détail avec coût historique conservé.
class TransfertsDetail extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get lotId => integer().nullable().references(LotsStock, #id)();
  IntColumn get produitId => integer().references(Produits, #id)();
  RealColumn get formatSourceKg => real()();
  RealColumn get nbCartons => real()();
  RealColumn get quantiteDetailKg => real()();
  RealColumn get pertesDecoupeKg => real().withDefault(const Constant(0))();
  RealColumn get coutUnitaireHistorique => real()();
  RealColumn get coutTotalHistorique => real()();
  TextColumn get referenceDocument => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
}

/// Consommation FIFO immuable par vente.
class ConsommationsLots extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get lotId => integer().references(LotsStock, #id)();
  IntColumn get venteId => integer().references(Factures, #id)();
  RealColumn get quantite => real()();
  RealColumn get coutUnitaire => real()();
  RealColumn get coutTotal => real()();
  TextColumn get palier => text().withDefault(const Constant('detail'))();
  RealColumn get prixVenteUnitaire => real().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
}

class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get utilisateur => text().nullable()();
  TextColumn get action => text()();
  TextColumn get tableNom => text()();
  TextColumn get avant => text().nullable()();
  TextColumn get apres => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
  TextColumn get ip => text().nullable()();
  TextColumn get appareil => text().nullable()();
}

class Inventaires extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get produitId => integer().references(Produits, #id)();
  RealColumn get stockSysteme => real()();
  RealColumn get stockReel => real()();
  RealColumn get ecart => real()();
  TextColumn get justification => text()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
}

class CloturesMensuelles extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get mois => integer()();
  IntColumn get annee => integer()();
  TextColumn get snapshotJson => text()();
  DateTimeColumn get dateCloture => dateTime().withDefault(currentDateAndTime)();

  @override
  List<Set<Column>> get uniqueKeys => [
        {mois, annee},
      ];
}

class DiagnosticsErp extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get type => text()();
  TextColumn get severite => text()();
  TextColumn get message => text()();
  TextColumn get reference => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get resolu => boolean().withDefault(const Constant(false))();
}

/// Agrégats pré-calculés utilisés par le dashboard et les rapports Enterprise.
mixin _StatsColumns on Table {
  TextColumn get periode => text()();
  RealColumn get chiffreAffaires => real().withDefault(const Constant(0))();
  RealColumn get beneficeFacture => real().withDefault(const Constant(0))();
  RealColumn get beneficeEncaisse => real().withDefault(const Constant(0))();
  RealColumn get achats => real().withDefault(const Constant(0))();
  RealColumn get pertes => real().withDefault(const Constant(0))();
  RealColumn get depenses => real().withDefault(const Constant(0))();
  IntColumn get facturesCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {periode};
}

class StatsJournalieres extends Table with _StatsColumns {}
class StatsHebdomadaires extends Table with _StatsColumns {}
class StatsMensuelles extends Table with _StatsColumns {}
class StatsAnnuelles extends Table with _StatsColumns {}

/// Journal append-only des opérations sensibles.
class JournalActions extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get module => text()();
  TextColumn get action => text()();
  TextColumn get entite => text().nullable()();
  TextColumn get entiteId => text().nullable()();
  TextColumn get detailsJson => text().nullable()();
  TextColumn get utilisateur => text().nullable()();
  DateTimeColumn get date => dateTime().withDefault(currentDateAndTime)();
}

/// Corbeille générique permettant une restauration contrôlée.
class Corbeille extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get tableNom => text()();
  TextColumn get clePrimaire => text()();
  TextColumn get donneesJson => text()();
  DateTimeColumn get supprimeLe => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get purgeApres => dateTime().nullable()();
  TextColumn get supprimePar => text().nullable()();
}

/// Suivi des opérations longues d'archivage et de maintenance.
class TachesArchivage extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get statut => text().withDefault(const Constant('planifiee'))();
  DateTimeColumn get avantLe => dateTime()();
  IntColumn get lignesArchivees => integer().withDefault(const Constant(0))();
  TextColumn get erreur => text().nullable()();
  DateTimeColumn get creeLe => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get termineLe => dateTime().nullable()();
}

/// File d’attente durable pour les écritures différées hors ligne.
class SyncOutbox extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get operationId => text().unique()();
  TextColumn get tenantId => text()();
  TextColumn get tableNom => text()();
  TextColumn get action => text()();
  TextColumn get recordId => text().nullable()();
  TextColumn get payloadJson => text()();
  TextColumn get statut => text().withDefault(const Constant('pending'))();
  IntColumn get tentatives => integer().withDefault(const Constant(0))();
  TextColumn get derniereErreur => text().nullable()();
  DateTimeColumn get creeLe => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get modifieLe => dateTime().withDefault(currentDateAndTime)();
}

class Parametres extends Table {
  TextColumn get cle => text()();
  TextColumn get valeur => text()();
  @override
  Set<Column> get primaryKey => {cle};
}

/// Comptes financiers manuels (capital initial, apports, emprunts, caisse,
/// banque, Mobile Money, autres actifs...). Remplace la table SQL brute
/// `financial_accounts` par une déclaration Drift typée (section 16).
/// `type` attendu : 'capital' | 'apport' | 'emprunt' | 'caisse' | 'banque'
/// | 'mobile_money' | 'autre_actif'.
class FinancialAccounts extends Table {
  @override
  String get tableName => 'financial_accounts';
  IntColumn get id => integer().autoIncrement()();
  TextColumn get tenantId => text().withDefault(const Constant('local')).named('tenant_id')();
  TextColumn get code => text()();
  TextColumn get nom => text()();
  TextColumn get type => text()();
  RealColumn get solde => real().withDefault(const Constant(0))();
  BoolColumn get actif => boolean().withDefault(const Constant(true))();
  @override
  List<Set<Column>> get uniqueKeys => [
        {tenantId, code},
      ];
}

/// Caisses physiques (espèces/mobile money) — déclaration Drift typée de la
/// table SQL brute `cash_registers` (section 16). Non exploitée en détail
/// dans cette version (le bilan dérive la trésorerie des encaissements /
/// décaissements par mode de paiement), mais conservée typée pour évolution
/// future plutôt que de rester une table SQL non typée.
class CashRegisters extends Table {
  @override
  String get tableName => 'cash_registers';
  IntColumn get id => integer().autoIncrement()();
  TextColumn get tenantId => text().withDefault(const Constant('local')).named('tenant_id')();
  TextColumn get nom => text()();
  RealColumn get soldeOuverture => real().withDefault(const Constant(0)).named('solde_ouverture')();
  RealColumn get soldeCourant => real().withDefault(const Constant(0)).named('solde_courant')();
  BoolColumn get ouverte => boolean().withDefault(const Constant(false))();
  DateTimeColumn get openedAt => dateTime().nullable().named('opened_at')();
  DateTimeColumn get closedAt => dateTime().nullable().named('closed_at')();
}

/// Écritures comptables brutes — déclaration Drift typée de la table SQL
/// brute `accounting_entries` (section 16). Journal simple mono-tenant.
class AccountingEntries extends Table {
  @override
  String get tableName => 'accounting_entries';
  IntColumn get id => integer().autoIncrement()();
  TextColumn get tenantId => text().withDefault(const Constant('local')).named('tenant_id')();
  TextColumn get journal => text()();
  TextColumn get accountCode => text().named('account_code')();
  RealColumn get debit => real().withDefault(const Constant(0))();
  RealColumn get credit => real().withDefault(const Constant(0))();
  TextColumn get sourceType => text().named('source_type')();
  TextColumn get sourceId => text().named('source_id')();
  TextColumn get description => text().nullable()();
  DateTimeColumn get entryDate => dateTime().named('entry_date')();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime).named('created_at')();
}

@DriftDatabase(tables: [
  Produits, Fournisseurs, Clients, Factures, LignesFacture,
  BonsAchat, LignesAchat, LotsStock, Pertes, MouvementsStock,
  Depenses, Parametres, FinancialAccounts, CashRegisters, AccountingEntries, RetoursClients,
  StatsJournalieres, StatsHebdomadaires, StatsMensuelles, StatsAnnuelles,
  JournalActions, Corbeille, TachesArchivage,
  StockMovements, StockFormats, TransfertsDetail, ConsommationsLots,
  AuditLog, Inventaires, CloturesMensuelles, DiagnosticsErp,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_open());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 26;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 3) {
            await m.addColumn(lignesFacture, lignesFacture.prixAchat);
          }
          if (from < 4) {
            await m.addColumn(factures, factures.remise);
            await m.addColumn(factures, factures.tva);
            await m.createTable(lotsStock);
          }
          if (from < 5) {
            if (from >= 4) {
              await m.addColumn(lotsStock, lotsStock.fournisseurId);
              await m.addColumn(lotsStock, lotsStock.quantiteVendue);
              await m.addColumn(lotsStock, lotsStock.quantitePerdue);
            }
            await m.createTable(statsJournalieres);
            await m.createTable(statsHebdomadaires);
            await m.createTable(statsMensuelles);
            await m.createTable(statsAnnuelles);
            await m.createTable(journalActions);
            await m.createTable(corbeille);
            await m.createTable(tachesArchivage);
          }
          if (from < 6) {
            await m.createTable(stockMovements);
            await m.createTable(stockFormats);
            await m.createTable(transfertsDetail);
            await m.createTable(consommationsLots);
            await m.createTable(auditLog);
            await m.createTable(inventaires);
            await m.createTable(cloturesMensuelles);
            await m.createTable(diagnosticsErp);
          }
          if (from < 8) {
            if (from >= 4) {
              await m.addColumn(lotsStock, lotsStock.coutReelUnitaire);
              await m.addColumn(lotsStock, lotsStock.formatPackKg);
              await m.addColumn(lotsStock, lotsStock.nbCartonsInitial);
              await m.addColumn(lotsStock, lotsStock.nbCartonsRestant);
              await m.addColumn(lotsStock, lotsStock.kgVracRestant);
              await m.addColumn(lotsStock, lotsStock.fraisAnnexes);
              await m.addColumn(lotsStock, lotsStock.prixGrosPack);
              await m.addColumn(lotsStock, lotsStock.poidsDemiPackKg);
              await m.addColumn(lotsStock, lotsStock.prixDemiPack);
              await m.addColumn(lotsStock, lotsStock.prixDetailKg);
            }
            if (from >= 6) {
              await m.addColumn(transfertsDetail, transfertsDetail.lotId);
              await m.addColumn(transfertsDetail, transfertsDetail.pertesDecoupeKg);
              await m.addColumn(consommationsLots, consommationsLots.palier);
              await m.addColumn(consommationsLots, consommationsLots.prixVenteUnitaire);
            }
            await customStatement('''
              UPDATE lots_stock
              SET kg_vrac_restant = quantite_restante,
                  cout_reel_unitaire = prix_unitaire
              WHERE kg_vrac_restant IS NULL
            ''');
          }
          if (from < 9) {
            if (from >= 1) {
              await m.addColumn(depenses, depenses.lotId);
            }
          }
          if (from < 10) {
            await m.addColumn(produits, produits.stockKg);
            await m.addColumn(produits, produits.stockCartons);
            await m.addColumn(produits, produits.poidsParCarton);
            await customStatement('UPDATE produits SET stock_kg = stock WHERE stock_kg = 0');
          }
          if (from < 12) {
            await m.addColumn(lignesFacture, lignesFacture.lotId);
            await m.addColumn(lignesFacture, lignesFacture.codeLot);
            await m.addColumn(lignesFacture, lignesFacture.typeVente);
            await m.addColumn(lignesFacture, lignesFacture.formatPack);
            await m.addColumn(lignesFacture, lignesFacture.unite);
          }
          if (from < 13) {
            await m.addColumn(lotsStock, lotsStock.prixAchatCarton);
            await m.addColumn(lotsStock, lotsStock.datePeremption);
            await m.addColumn(lotsStock, lotsStock.cleLot);
            await customStatement('UPDATE lots_stock SET prix_achat_carton = prix_unitaire * COALESCE(format_pack_kg, 1) WHERE prix_achat_carton IS NULL');
            await customStatement('UPDATE lots_stock SET date_peremption = (SELECT date_peremption FROM produits WHERE produits.id = lots_stock.produit_id) WHERE date_peremption IS NULL');
            await customStatement("UPDATE lots_stock SET cle_lot = 'LEGACY-' || id WHERE cle_lot IS NULL");
          }
          if (from < 14) {
            await _dropTriggersStatistiques(this);
            await _reconstruireStatsDepuisSources(this);
          }
          if (from < 15) {
            await _supprimerAncienModulePersonnel(this);
            await _installerTablesCommercialesV15(this);
          }
          if (from < 16) {
            await _normaliserTimestampsDriftEnSecondes(this);
            await _dropTriggersStatistiques(this);
            await _reconstruireStatsDepuisSources(this);
          }
          if (from < 17) {
            await m.addColumn(produits, produits.cumpUnitaire);
            await m.addColumn(lotsStock, lotsStock.statut);
            await _migrerCumpEtStatutLots(this);
          }
          if (from < 18) {
            await m.addColumn(lignesFacture, lignesFacture.quantiteStockKg);
            await m.addColumn(lignesFacture, lignesFacture.coutTotalSortie);
            await m.addColumn(lignesFacture, lignesFacture.margeBrute);
            await _migrerValorisationLignesFacture(this);
          }
          if (from < 19) {
            await m.addColumn(pertes, pertes.statut);
          }
          if (from < 20) {
            // financial_accounts / cash_registers / accounting_entries
            // existent déjà physiquement (créées par beforeOpen via SQL brut
            // depuis longtemps) : on ne fait que les déclarer typées côté
            // Drift à partir de maintenant (section 16). Rien à migrer.
          }
          if (from < 21) {
            await m.addColumn(depenses, depenses.statut);
          }
          if (from < 22) {
            await m.addColumn(produits, produits.stockTotalKg);
            await _renseignerStockTotalKg(this);
          }
          if (from < 23) {
            await m.addColumn(lignesFacture, lignesFacture.coutFiable);
            await _marquerCoutsHistoriquesIrrecuperables(this);
          }
          if (from < 24) {
            await _assurerSchemaRetoursClientsV24(this);
          }
          if (from < 25) {
            await m.addColumn(lignesFacture, lignesFacture.totalBrut);
            await m.addColumn(lignesFacture, lignesFacture.remiseMontant);
            await m.addColumn(lignesFacture, lignesFacture.tvaMontant);
            await m.addColumn(lignesFacture, lignesFacture.totalNetHt);
            await _migrerMontantsLignesV25(this);
          }
          if (from < 26) {
            await _installerContraintesSecuriteV26(this);
          }
        },
        beforeOpen: (details) async {
          await _configurerSqlite(this);
          await _assurerSchemaRetoursClientsV24(this);
          await _installerTablesErpPro(this);
          await _supprimerAncienModulePersonnel(this);
          await _installerTablesCommercialesV15(this);
          await _assurerColonnesLotsV13(this);
          // Le catalogue produit ne crée plus aucun lot de stock initial.
          // Les anciens lots restent intacts pour préserver l'historique.
          await _creerIndexEnterprise(this);
          await _installerContraintesSecuriteV26(this);
          await _installerSeoaisTables(this);
          await _normaliserTimestampsDriftEnSecondes(this);
          await _dropTriggersStatistiques(this);
          await _reconstruireStatsSiIncoherentes(this);
          await _installerTriggersStatistiques(this);
        },
      );
}

LazyDatabase _open() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'coldroom.sqlite'));
    return NativeDatabase.createInBackground(file, setup: (db) {
      db.execute('PRAGMA journal_mode = WAL;');
      db.execute('PRAGMA synchronous = FULL;');
      db.execute('PRAGMA temp_store = MEMORY;');
      db.execute('PRAGMA foreign_keys = ON;');
      db.execute('PRAGMA secure_delete = ON;');
      db.execute('PRAGMA cache_size = -81920;');
      db.execute('PRAGMA wal_autocheckpoint = 4000;');
      db.execute('PRAGMA busy_timeout = 5000;');
      db.execute('PRAGMA mmap_size = 268435456;');
    });
  });
}


Future<bool> _tableExiste(AppDatabase db, String table) async {
  final row = await db.customSelect(
    "SELECT COUNT(*) AS n FROM sqlite_master WHERE type='table' AND name = ?",
    variables: [Variable<String>(table)],
  ).getSingle();
  return row.read<int>('n') > 0;
}

Future<void> _creerTableRetoursClientsV24(AppDatabase db) async {
  await db.customStatement('''
    CREATE TABLE IF NOT EXISTS retours_clients (
      id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
      facture_id INTEGER NOT NULL REFERENCES factures(id),
      ligne_facture_id INTEGER NOT NULL REFERENCES lignes_facture(id),
      produit_id INTEGER NOT NULL REFERENCES produits(id),
      produit_nom TEXT NOT NULL,
      quantite_kg REAL NOT NULL,
      lot_origine_id INTEGER NULL REFERENCES lots_stock(id),
      lot_destination_id INTEGER NULL REFERENCES lots_stock(id),
      conforme INTEGER NOT NULL CHECK (conforme IN (0, 1)),
      montant_rembourse REAL NOT NULL DEFAULT 0,
      cout_repris REAL NOT NULL DEFAULT 0,
      motif TEXT NOT NULL DEFAULT 'retour_client',
      note TEXT NULL,
      date INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)),
      statut TEXT NOT NULL DEFAULT 'actif'
    )
  ''');
}

Future<Set<String>> _colonnesTable(AppDatabase db, String table) async {
  if (!await _tableExiste(db, table)) return <String>{};
  final rows = await db.customSelect('PRAGMA table_info("$table")').get();
  return rows.map((row) => row.data['name'] as String).toSet();
}

Future<void> _copierRetoursLegacy(
  AppDatabase db,
  String sourceTable,
) async {
  final colonnes = await _colonnesTable(db, sourceTable);
  if (!colonnes.containsAll({'facture_id', 'produit_id', 'quantite_kg'})) {
    return;
  }

  String c(String name, String fallback) =>
      colonnes.contains(name) ? 'r."$name"' : fallback;
  final montant = colonnes.contains('montant_rembourse')
      ? 'COALESCE(r.montant_rembourse, 0)'
      : colonnes.contains('montant')
          ? 'COALESCE(r.montant, 0)'
          : '0';
  final conforme = colonnes.contains('conforme')
      ? 'CASE WHEN COALESCE(r.conforme, 1) = 0 THEN 0 ELSE 1 END'
      : '1';
  final date = colonnes.contains('date')
      ? "COALESCE(r.date, CAST(strftime('%s','now') AS INTEGER))"
      : colonnes.contains('created_at')
          ? "COALESCE(r.created_at, CAST(strftime('%s','now') AS INTEGER))"
          : "CAST(strftime('%s','now') AS INTEGER)";
  final ligneExpr = colonnes.contains('ligne_facture_id')
      ? 'r.ligne_facture_id'
      : '''(
          SELECT MIN(l2.id) FROM lignes_facture l2
          WHERE l2.facture_id = r.facture_id
            AND l2.produit_id = r.produit_id
        )''';
  final produitNom = colonnes.contains('produit_nom')
      ? "COALESCE(r.produit_nom, p.nom, l.produit_nom, 'Produit')"
      : "COALESCE(p.nom, l.produit_nom, 'Produit')";
  final cout = colonnes.contains('cout_repris')
      ? 'COALESCE(r.cout_repris, 0)'
      : '''CASE WHEN COALESCE(l.quantite_stock_kg, 0) > 0
          THEN r.quantite_kg * COALESCE(l.cout_total_sortie, 0)
               / l.quantite_stock_kg
          ELSE 0 END''';

  // La combinaison facture/ligne/produit/quantité/date rend la reprise
  // idempotente après un arrêt brutal d'une ancienne migration.
  await db.customStatement('''
    INSERT INTO retours_clients(
      facture_id, ligne_facture_id, produit_id, produit_nom, quantite_kg,
      lot_origine_id, lot_destination_id, conforme, montant_rembourse,
      cout_repris, motif, note, date, statut)
    SELECT r.facture_id, $ligneExpr, r.produit_id, $produitNom,
      r.quantite_kg,
      ${c('lot_origine_id', 'l.lot_id')},
      ${c('lot_destination_id', c('lot_origine_id', 'l.lot_id'))},
      $conforme, $montant, $cout,
      COALESCE(${c('motif', "'migration_legacy'")}, 'migration_legacy'),
      COALESCE(${c('note', 'NULL')},
        'Migré automatiquement depuis le schéma antérieur'),
      $date, COALESCE(${c('statut', "'actif'")}, 'actif')
    FROM "$sourceTable" r
    JOIN lignes_facture l ON l.id = $ligneExpr
    LEFT JOIN produits p ON p.id = r.produit_id
    WHERE r.facture_id IS NOT NULL
      AND r.produit_id IS NOT NULL
      AND COALESCE(r.quantite_kg, 0) > 0
      AND NOT EXISTS (
        SELECT 1 FROM retours_clients n
        WHERE n.facture_id = r.facture_id
          AND n.ligne_facture_id = l.id
          AND n.produit_id = r.produit_id
          AND ABS(n.quantite_kg - r.quantite_kg) < 0.000001
          AND n.date = $date
      )
  ''');
}

/// Assainit l'ancienne table SQL brute `retours_clients` et garantit le
/// schéma typé attendu par Drift. La routine est idempotente et reprend aussi
/// une migration interrompue après le renommage de l'ancienne table.
Future<void> _assurerSchemaRetoursClientsV24(AppDatabase db) async {
  const requises = <String>{
    'facture_id',
    'ligne_facture_id',
    'produit_id',
    'produit_nom',
    'quantite_kg',
    'lot_origine_id',
    'lot_destination_id',
    'conforme',
    'montant_rembourse',
    'cout_repris',
    'motif',
    'note',
    'date',
    'statut',
  };

  final tableExiste = await _tableExiste(db, 'retours_clients');
  final colonnes = tableExiste
      ? await _colonnesTable(db, 'retours_clients')
      : <String>{};
  final schemaValide = requises.every(colonnes.contains);

  if (!schemaValide) {
    if (tableExiste) {
      // Une migration ancienne peut s'être arrêtée après le renommage. On
      // choisit toujours un nom libre afin de ne jamais écraser une source
      // de récupération déjà présente.
      var suffixe = 0;
      var cible = 'retours_clients_legacy_v23';
      while (await _tableExiste(db, cible)) {
        suffixe++;
        cible = 'retours_clients_legacy_v23_recovery_$suffixe';
      }
      await db.customStatement(
        'ALTER TABLE retours_clients RENAME TO "$cible"',
      );
    }
    await _creerTableRetoursClientsV24(db);
  }

  final sources = await db.customSelect(
    "SELECT name FROM sqlite_master WHERE type='table' "
    "AND name LIKE 'retours_clients_legacy_v23%' ORDER BY name",
  ).get();
  for (final row in sources) {
    final source = row.read<String>('name');
    await _copierRetoursLegacy(db, source);
    await db.customStatement('DROP TABLE "$source"');
  }
}

/// Migration v25 : répartit la remise et la TVA sur chaque ligne. Le champ
/// `total` devient le TTC réellement facturé, tandis que la marge est
/// calculée sur le net HT.
Future<void> _migrerMontantsLignesV25(AppDatabase db) async {
  await db.customStatement('''
    UPDATE lignes_facture
    SET total_brut = CASE WHEN COALESCE(total_brut, 0) = 0 THEN COALESCE(total, 0) ELSE total_brut END
  ''');
  await db.customStatement('''
    UPDATE lignes_facture
    SET remise_montant = total_brut * COALESCE((SELECT remise FROM factures f WHERE f.id = lignes_facture.facture_id), 0) / 100.0,
        total_net_ht = total_brut * (1 - COALESCE((SELECT remise FROM factures f WHERE f.id = lignes_facture.facture_id), 0) / 100.0)
  ''');
  await db.customStatement('''
    UPDATE lignes_facture
    SET tva_montant = total_net_ht * COALESCE((SELECT tva FROM factures f WHERE f.id = lignes_facture.facture_id), 0) / 100.0,
        total = total_net_ht * (1 + COALESCE((SELECT tva FROM factures f WHERE f.id = lignes_facture.facture_id), 0) / 100.0),
        marge_brute = total_net_ht - COALESCE(cout_total_sortie, 0)
  ''');
}

Future<void> _normaliserTimestampsDriftEnSecondes(AppDatabase db) async {
  const tables = <String, List<String>>{
    'produits': ['date_peremption', 'created_at'],
    'factures': ['date'],
    'bons_achat': ['date'],
    'lots_stock': ['date_peremption', 'date_entree'],
    'pertes': ['date'],
    'mouvements_stock': ['date'],
    'depenses': ['date'],
    'stats_journalieres': ['updated_at'],
    'stats_hebdomadaires': ['updated_at'],
    'stats_mensuelles': ['updated_at'],
    'stats_annuelles': ['updated_at'],
    'journal_actions': ['date'],
    'corbeille': ['supprime_le', 'purge_apres'],
    'taches_archivage': ['avant_le', 'cree_le', 'termine_le'],
    'stock_movements': ['date', 'created_at'],
    'stock_formats': ['updated_at'],
    'transferts_detail': ['date'],
    'consommations_lots': ['date'],
    'audit_log': ['date'],
    'inventaires': ['date'],
    'clotures_mensuelles': ['date_cloture'],
    'diagnostics_erp': ['date'],
    'retours_clients': ['date'],
    'client_payments': ['created_at'],
    'supplier_payments': ['created_at'],
    'invoice_versions': ['created_at'],
    'invoice_audit_events': ['created_at'],
    'credit_notes': ['created_at'],
  };
  for (final entry in tables.entries) {
    final columns = await db.customSelect('PRAGMA table_info(${entry.key})').get();
    final existing = columns.map((row) => row.data['name'] as String).toSet();
    for (final column in entry.value) {
      if (!existing.contains(column)) continue;
      await db.customStatement(
        'UPDATE ${entry.key} SET $column = CAST($column / 1000 AS INTEGER) '
        'WHERE $column IS NOT NULL AND $column > 100000000000',
      );
    }
  }
}

Future<void> _reconstruireStatsSiIncoherentes(AppDatabase db) async {
  final row = await db.customSelect(r"""
    SELECT
      (SELECT COUNT(*) FROM factures WHERE statut IN ('payee','credit')) factures_actives,
      (SELECT COALESCE(SUM(total), 0.0) FROM factures WHERE statut IN ('payee','credit')) ca_source,
      (SELECT COALESCE(SUM(chiffre_affaires), 0.0) FROM stats_journalieres) ca_stats,
      (SELECT COALESCE(SUM(factures_count), 0) FROM stats_journalieres) count_stats,
      (SELECT COUNT(*) FROM stats_journalieres WHERE periode LIKE '1970-%') stats_1970
  """).getSingle();
  final caDelta = (row.read<double>('ca_source') - row.read<double>('ca_stats')).abs();
  if (row.read<int>('stats_1970') > 0 || caDelta > .01 || row.read<int>('factures_actives') != row.read<int>('count_stats')) {
    await _reconstruireStatsDepuisSources(db);
  }
}

Future<void> _supprimerAncienModulePersonnel(AppDatabase db) async {
  await db.customStatement('PRAGMA foreign_keys = OFF');
  const tables = ['salaires', 'avances', 'presences', 'employes'];
  for (final table in tables) {
    await db.customStatement('DROP TABLE IF EXISTS $table');
  }
  await db.customStatement('PRAGMA foreign_keys = ON');
}

Future<void> _installerTablesCommercialesV15(AppDatabase db) async {
  const statements = <String>[
    """CREATE TABLE IF NOT EXISTS client_payments (id INTEGER PRIMARY KEY AUTOINCREMENT, facture_id INTEGER NOT NULL, client_id INTEGER, montant REAL NOT NULL, mode_paiement TEXT, note TEXT, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), sync_version INTEGER NOT NULL DEFAULT 1, FOREIGN KEY(facture_id) REFERENCES factures(id), FOREIGN KEY(client_id) REFERENCES clients(id))""",
    """CREATE TABLE IF NOT EXISTS supplier_payments (id INTEGER PRIMARY KEY AUTOINCREMENT, bon_achat_id INTEGER NOT NULL, fournisseur_id INTEGER, montant REAL NOT NULL, mode_paiement TEXT, note TEXT, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), sync_version INTEGER NOT NULL DEFAULT 1, FOREIGN KEY(bon_achat_id) REFERENCES bons_achat(id), FOREIGN KEY(fournisseur_id) REFERENCES fournisseurs(id))""",
    """CREATE TABLE IF NOT EXISTS invoice_versions (id INTEGER PRIMARY KEY AUTOINCREMENT, facture_id INTEGER NOT NULL, version INTEGER NOT NULL, raison TEXT NOT NULL, snapshot_json TEXT NOT NULL, utilisateur TEXT, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), FOREIGN KEY(facture_id) REFERENCES factures(id))""",
    """CREATE TABLE IF NOT EXISTS invoice_audit_events (id INTEGER PRIMARY KEY AUTOINCREMENT, facture_id INTEGER NOT NULL, action TEXT NOT NULL, raison TEXT NOT NULL, payload_json TEXT, utilisateur TEXT, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), sync_version INTEGER NOT NULL DEFAULT 1, FOREIGN KEY(facture_id) REFERENCES factures(id))""",
    """CREATE TABLE IF NOT EXISTS credit_notes (id INTEGER PRIMARY KEY AUTOINCREMENT, facture_id INTEGER NOT NULL, numero TEXT NOT NULL UNIQUE, montant REAL NOT NULL, raison TEXT NOT NULL, statut TEXT NOT NULL DEFAULT 'ouvert', created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), FOREIGN KEY(facture_id) REFERENCES factures(id))""",
    """CREATE INDEX IF NOT EXISTS idx_client_payments_facture ON client_payments(facture_id, created_at DESC)""",
    """CREATE INDEX IF NOT EXISTS idx_supplier_payments_bon ON supplier_payments(bon_achat_id, created_at DESC)""",
    """CREATE INDEX IF NOT EXISTS idx_invoice_versions_facture ON invoice_versions(facture_id, version DESC)""",
  ];
  for (final statement in statements) {
    await db.customStatement(statement);
  }
}

Future<void> _configurerSqlite(AppDatabase db) async {
  const pragmas = <String>[
    'PRAGMA journal_mode = WAL;',
    'PRAGMA synchronous = FULL;',
    'PRAGMA temp_store = MEMORY;',
    'PRAGMA foreign_keys = ON;',
    'PRAGMA secure_delete = ON;',
    'PRAGMA cache_size = -81920;',
    'PRAGMA wal_autocheckpoint = 4000;',
    'PRAGMA busy_timeout = 5000;',
    'PRAGMA mmap_size = 268435456;',
  ];
  for (final pragma in pragmas) {
    await db.customStatement(pragma);
  }
}


Future<void> _installerTablesErpPro(AppDatabase db) async {
  const statements = <String>[
    """CREATE TABLE IF NOT EXISTS unites (code TEXT PRIMARY KEY, libelle TEXT NOT NULL, type TEXT NOT NULL DEFAULT 'stock', facteur_kg REAL NOT NULL DEFAULT 1, actif INTEGER NOT NULL DEFAULT 1)""",
    """INSERT OR IGNORE INTO unites(code, libelle, type, facteur_kg) VALUES ('kg','Kilogramme','stock',1), ('carton','Carton','stock',15), ('demi_carton','Demi-carton','stock',7.5), ('sachet','Sachet','stock',1), ('piece','Pièce','stock',1)""",
    """CREATE TABLE IF NOT EXISTS accounting_entries (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', journal TEXT NOT NULL, account_code TEXT NOT NULL, debit REAL NOT NULL DEFAULT 0, credit REAL NOT NULL DEFAULT 0, source_type TEXT NOT NULL, source_id TEXT NOT NULL, description TEXT, entry_date INTEGER NOT NULL, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), CHECK (debit >= 0 AND credit >= 0 AND debit <> credit))""",
    """CREATE TABLE IF NOT EXISTS financial_accounts (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', code TEXT NOT NULL, nom TEXT NOT NULL, type TEXT NOT NULL, solde REAL NOT NULL DEFAULT 0, actif INTEGER NOT NULL DEFAULT 1, UNIQUE(tenant_id, code))""",
    """CREATE TABLE IF NOT EXISTS cash_registers (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', nom TEXT NOT NULL, solde_ouverture REAL NOT NULL DEFAULT 0, solde_courant REAL NOT NULL DEFAULT 0, ouverte INTEGER NOT NULL DEFAULT 0, opened_at INTEGER, closed_at INTEGER)""",
    """CREATE TABLE IF NOT EXISTS cost_centers (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', code TEXT NOT NULL, nom TEXT NOT NULL, actif INTEGER NOT NULL DEFAULT 1, UNIQUE(tenant_id, code))""",
    """CREATE TABLE IF NOT EXISTS budgets (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', cost_center_id INTEGER, annee INTEGER NOT NULL, mois INTEGER, montant_prevu REAL NOT NULL DEFAULT 0, montant_realise REAL NOT NULL DEFAULT 0, FOREIGN KEY(cost_center_id) REFERENCES cost_centers(id))""",
    """CREATE TABLE IF NOT EXISTS retours_fournisseurs (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', fournisseur_id INTEGER, lot_id INTEGER, quantite_kg REAL NOT NULL, montant REAL NOT NULL DEFAULT 0, motif TEXT, statut TEXT NOT NULL DEFAULT 'brouillon', created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))""",
    """CREATE TABLE IF NOT EXISTS avoirs_fournisseurs (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', fournisseur_id INTEGER, montant REAL NOT NULL, motif TEXT, statut TEXT NOT NULL DEFAULT 'ouvert', created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))""",
    """CREATE TABLE IF NOT EXISTS equipments (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', code TEXT NOT NULL, nom TEXT NOT NULL, categorie TEXT NOT NULL, date_acquisition INTEGER, valeur_acquisition REAL NOT NULL DEFAULT 0, duree_amortissement_mois INTEGER NOT NULL DEFAULT 60, actif INTEGER NOT NULL DEFAULT 1, UNIQUE(tenant_id, code))""",
    """CREATE TABLE IF NOT EXISTS maintenance_interventions (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', equipment_id INTEGER NOT NULL, type TEXT NOT NULL, statut TEXT NOT NULL DEFAULT 'planifiee', cout REAL NOT NULL DEFAULT 0, date_prevue INTEGER NOT NULL, date_realisation INTEGER, notes TEXT, FOREIGN KEY(equipment_id) REFERENCES equipments(id))""",
    """CREATE TABLE IF NOT EXISTS crm_prospects (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', societe TEXT NOT NULL, contact TEXT, telephone TEXT, email TEXT, statut TEXT NOT NULL DEFAULT 'nouveau', created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))""",
    """CREATE TABLE IF NOT EXISTS crm_opportunites (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', prospect_id INTEGER, titre TEXT NOT NULL, etape TEXT NOT NULL DEFAULT 'qualification', probabilite REAL NOT NULL DEFAULT 0, montant REAL NOT NULL DEFAULT 0, FOREIGN KEY(prospect_id) REFERENCES crm_prospects(id))""",
    """CREATE TABLE IF NOT EXISTS documents_archive (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', type_document TEXT NOT NULL, entite TEXT, entite_id TEXT, chemin_local TEXT, storage_path TEXT, sha256 TEXT, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))""",
    """CREATE TABLE IF NOT EXISTS roles_permissions (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', role TEXT NOT NULL, module TEXT NOT NULL, can_read INTEGER NOT NULL DEFAULT 1, can_write INTEGER NOT NULL DEFAULT 0, can_validate INTEGER NOT NULL DEFAULT 0, can_delete INTEGER NOT NULL DEFAULT 0, UNIQUE(tenant_id, role, module))""",
    """CREATE TABLE IF NOT EXISTS approval_requests (id INTEGER PRIMARY KEY AUTOINCREMENT, tenant_id TEXT NOT NULL DEFAULT 'local', module TEXT NOT NULL, action TEXT NOT NULL, entity_id TEXT NOT NULL, requested_by TEXT, status TEXT NOT NULL DEFAULT 'pending', required_role TEXT NOT NULL, payload_json TEXT, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))""",
  ];
  for (final statement in statements) {
    await db.customStatement(statement);
  }
}

Future<void> _assurerColonnesLotsV13(AppDatabase db) async {
  final colonnes = await db.customSelect('PRAGMA table_info(lots_stock)').get();
  final noms = colonnes.map((r) => r.data['name'] as String).toSet();
  Future<void> add(String name, String ddl) async {
    if (!noms.contains(name)) await db.customStatement(ddl);
  }
  await add('prix_achat_carton', 'ALTER TABLE lots_stock ADD COLUMN prix_achat_carton REAL NULL');
  await add('date_peremption', 'ALTER TABLE lots_stock ADD COLUMN date_peremption INTEGER NULL');
  await add('cle_lot', 'ALTER TABLE lots_stock ADD COLUMN cle_lot TEXT NULL');
}

Future<void> _creerIndexEnterprise(AppDatabase db) async {
  const indexes = <String>[
    'CREATE INDEX IF NOT EXISTS idx_produits_code ON produits(code)',
    'CREATE INDEX IF NOT EXISTS idx_produits_nom ON produits(nom COLLATE NOCASE)',
    'CREATE INDEX IF NOT EXISTS idx_produits_categorie_nom ON produits(categorie, nom)',
    'CREATE INDEX IF NOT EXISTS idx_produits_categorie ON produits(categorie)',
    'CREATE INDEX IF NOT EXISTS idx_factures_date ON factures(date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_factures_client_date ON factures(client_id, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_factures_statut_date ON factures(statut, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_lignes_facture_produit ON lignes_facture(produit_id)',
    'CREATE INDEX IF NOT EXISTS idx_lignes_facture_facture ON lignes_facture(facture_id)',
    'CREATE INDEX IF NOT EXISTS idx_mouvements_produit_date ON mouvements_stock(produit_id, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_mouvements_type_date ON mouvements_stock(type, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_achats_fournisseur_date ON bons_achat(fournisseur_id, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_achats_date ON bons_achat(date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_lignes_achat_bon ON lignes_achat(bon_id)',
    'CREATE INDEX IF NOT EXISTS idx_lignes_achat_produit ON lignes_achat(produit_id)',
    'CREATE INDEX IF NOT EXISTS idx_pertes_produit_date ON pertes(produit_id, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_pertes_date ON pertes(date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_depenses_date_categorie ON depenses(date DESC, categorie)',
    'CREATE INDEX IF NOT EXISTS idx_depenses_lot ON depenses(lot_id) WHERE lot_id IS NOT NULL',
    'CREATE INDEX IF NOT EXISTS idx_depenses_categorie_date ON depenses(categorie, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_lots_produit_entree ON lots_stock(produit_id, date_entree, id)',
    'CREATE INDEX IF NOT EXISTS idx_lots_restant ON lots_stock(produit_id, quantite_restante) WHERE quantite_restante > 0',
    'CREATE INDEX IF NOT EXISTS idx_lots_cartons_restants ON lots_stock(produit_id, nb_cartons_restant) WHERE nb_cartons_restant > 0',
    'CREATE INDEX IF NOT EXISTS idx_lots_vrac_restant ON lots_stock(produit_id, kg_vrac_restant) WHERE kg_vrac_restant > 0',
    'CREATE INDEX IF NOT EXISTS idx_lots_fefo ON lots_stock(produit_id, date_peremption, date_entree, id)',
    'CREATE INDEX IF NOT EXISTS idx_lots_cle ON lots_stock(cle_lot)',
    "CREATE INDEX IF NOT EXISTS idx_lots_produit_statut ON lots_stock(produit_id, statut)",
    "CREATE INDEX IF NOT EXISTS idx_lots_format_actif ON lots_stock(produit_id, format_pack_kg, date_peremption, date_entree) WHERE statut = 'actif' AND nb_cartons_restant > 0",
    'CREATE INDEX IF NOT EXISTS idx_journal_date ON journal_actions(date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_corbeille_table_date ON corbeille(table_nom, supprime_le DESC)',
    'CREATE INDEX IF NOT EXISTS idx_stock_movements_produit_date ON stock_movements(produit_id, date, id)',
    'CREATE INDEX IF NOT EXISTS idx_stock_movements_type_date ON stock_movements(type_mouvement, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_stock_formats_produit_format ON stock_formats(produit_id, format_kg)',
    'CREATE INDEX IF NOT EXISTS idx_consommations_lots_vente ON consommations_lots(vente_id)',
    'CREATE INDEX IF NOT EXISTS idx_consommations_lots_lot ON consommations_lots(lot_id)',
    'CREATE INDEX IF NOT EXISTS idx_audit_log_date ON audit_log(date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_diagnostics_date ON diagnostics_erp(date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_accounting_entries_source ON accounting_entries(tenant_id, source_type, source_id)',
    'CREATE INDEX IF NOT EXISTS idx_accounting_entries_date ON accounting_entries(tenant_id, entry_date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_retours_fournisseurs_lot ON retours_fournisseurs(tenant_id, lot_id)',
    'CREATE INDEX IF NOT EXISTS idx_retours_clients_facture ON retours_clients(facture_id, date DESC)',
    'CREATE INDEX IF NOT EXISTS idx_retours_clients_ligne ON retours_clients(ligne_facture_id, statut)',
    'CREATE INDEX IF NOT EXISTS idx_maintenance_equipment ON maintenance_interventions(tenant_id, equipment_id, date_prevue)',
  ];
  for (final statement in indexes) {
    await db.customStatement(statement);
  }
}


Future<void> _installerContraintesSecuriteV26(AppDatabase db) async {
  // L'ancienne file de synchronisation distante n'est plus utilisée.
  await db.customStatement('DROP TABLE IF EXISTS sync_outbox');

  // Recrée les contraintes à chaque ouverture pour que les installations
  // ayant déjà ouvert le schéma 26 reçoivent aussi les corrections durcies.
  const triggerNames = <String>[
    'trg_produits_identite_insert',
    'trg_produits_identite_update',
    'trg_produits_valeurs_insert',
    'trg_produits_valeurs_update',
    'trg_lots_valeurs_insert',
    'trg_lots_valeurs_update',
    'trg_factures_valeurs_insert',
    'trg_factures_valeurs_update',
    'trg_lignes_facture_valeurs_insert',
    'trg_lignes_facture_valeurs_update',
    'trg_pertes_valeurs_insert',
    'trg_pertes_valeurs_update',
    'trg_depenses_valeurs_insert',
    'trg_depenses_valeurs_update',
    'trg_achats_valeurs_insert',
    'trg_achats_valeurs_update',
  ];
  for (final trigger in triggerNames) {
    await db.customStatement('DROP TRIGGER IF EXISTS $trigger');
  }

  const statements = <String>[
    '''CREATE TRIGGER trg_produits_identite_insert
       BEFORE INSERT ON produits
       WHEN TRIM(NEW.code) = '' OR TRIM(NEW.nom) = ''
       BEGIN SELECT RAISE(ABORT, 'Code et nom du produit obligatoires'); END''',
    '''CREATE TRIGGER trg_produits_identite_update
       BEFORE UPDATE ON produits
       WHEN TRIM(NEW.code) = '' OR TRIM(NEW.nom) = ''
       BEGIN SELECT RAISE(ABORT, 'Code et nom du produit obligatoires'); END''',
    '''CREATE TRIGGER trg_produits_valeurs_insert
       BEFORE INSERT ON produits
       WHEN NEW.prix_achat < 0 OR NEW.prix_vente < 0 OR NEW.stock < 0
         OR NEW.stock_kg < 0 OR NEW.stock_cartons < 0
         OR NEW.stock_total_kg < 0 OR NEW.cump_unitaire < 0
         OR NEW.seuil_alerte < 0 OR NEW.poids_par_carton < 0
       BEGIN SELECT RAISE(ABORT, 'Valeurs produit négatives interdites'); END''',
    '''CREATE TRIGGER trg_produits_valeurs_update
       BEFORE UPDATE ON produits
       WHEN NEW.prix_achat < 0 OR NEW.prix_vente < 0 OR NEW.stock < 0
         OR NEW.stock_kg < 0 OR NEW.stock_cartons < 0
         OR NEW.stock_total_kg < 0 OR NEW.cump_unitaire < 0
         OR NEW.seuil_alerte < 0 OR NEW.poids_par_carton < 0
       BEGIN SELECT RAISE(ABORT, 'Valeurs produit négatives interdites'); END''',
    '''CREATE TRIGGER trg_lots_valeurs_insert
       BEFORE INSERT ON lots_stock
       WHEN NEW.quantite_initiale < 0 OR NEW.quantite_restante < 0
         OR NEW.quantite_vendue < 0 OR NEW.quantite_perdue < 0
         OR NEW.prix_unitaire < 0 OR COALESCE(NEW.nb_cartons_initial, 0) < 0
         OR COALESCE(NEW.nb_cartons_restant, 0) < 0
         OR COALESCE(NEW.kg_vrac_restant, 0) < 0
       BEGIN SELECT RAISE(ABORT, 'Quantité ou coût de lot invalide'); END''',
    '''CREATE TRIGGER trg_lots_valeurs_update
       BEFORE UPDATE ON lots_stock
       WHEN NEW.quantite_initiale < 0 OR NEW.quantite_restante < -0.000001
         OR NEW.quantite_vendue < 0 OR NEW.quantite_perdue < 0
         OR NEW.prix_unitaire < 0 OR COALESCE(NEW.nb_cartons_initial, 0) < 0
         OR COALESCE(NEW.nb_cartons_restant, 0) < -0.000001
         OR COALESCE(NEW.kg_vrac_restant, 0) < -0.000001
       BEGIN SELECT RAISE(ABORT, 'Quantité ou coût de lot invalide'); END''',
    '''CREATE TRIGGER trg_factures_valeurs_insert
       BEFORE INSERT ON factures
       WHEN NEW.total < 0 OR NEW.paye < 0 OR NEW.paye > NEW.total + 0.01
         OR NEW.remise < 0 OR NEW.tva < 0
       BEGIN SELECT RAISE(ABORT, 'Montant de facture invalide'); END''',
    '''CREATE TRIGGER trg_factures_valeurs_update
       BEFORE UPDATE ON factures
       WHEN NEW.total < 0 OR NEW.paye < 0 OR NEW.paye > NEW.total + 0.01
         OR NEW.remise < 0 OR NEW.tva < 0
       BEGIN SELECT RAISE(ABORT, 'Montant de facture invalide'); END''',
    '''CREATE TRIGGER trg_lignes_facture_valeurs_insert
       BEFORE INSERT ON lignes_facture
       WHEN NEW.quantite <= 0 OR NEW.prix_unitaire < 0 OR NEW.total < 0
         OR NEW.quantite_stock_kg < 0 OR NEW.cout_total_sortie < 0
       BEGIN SELECT RAISE(ABORT, 'Ligne de facture invalide'); END''',
    '''CREATE TRIGGER trg_lignes_facture_valeurs_update
       BEFORE UPDATE ON lignes_facture
       WHEN NEW.quantite < 0 OR NEW.prix_unitaire < 0 OR NEW.total < 0
         OR NEW.quantite_stock_kg < 0 OR NEW.cout_total_sortie < 0
       BEGIN SELECT RAISE(ABORT, 'Ligne de facture invalide'); END''',
    '''CREATE TRIGGER trg_pertes_valeurs_insert
       BEFORE INSERT ON pertes
       WHEN NEW.quantite <= 0 OR NEW.valeur < 0
       BEGIN SELECT RAISE(ABORT, 'Perte invalide'); END''',
    '''CREATE TRIGGER trg_pertes_valeurs_update
       BEFORE UPDATE ON pertes
       WHEN NEW.quantite <= 0 OR NEW.valeur < 0
       BEGIN SELECT RAISE(ABORT, 'Perte invalide'); END''',
    '''CREATE TRIGGER trg_depenses_valeurs_insert
       BEFORE INSERT ON depenses
       WHEN NEW.montant <= 0 OR TRIM(NEW.libelle) = ''
       BEGIN SELECT RAISE(ABORT, 'Dépense invalide'); END''',
    '''CREATE TRIGGER trg_depenses_valeurs_update
       BEFORE UPDATE ON depenses
       WHEN NEW.montant <= 0 OR TRIM(NEW.libelle) = ''
       BEGIN SELECT RAISE(ABORT, 'Dépense invalide'); END''',
    '''CREATE TRIGGER trg_achats_valeurs_insert
       BEFORE INSERT ON lignes_achat
       WHEN NEW.quantite <= 0 OR NEW.prix_unitaire < 0 OR NEW.total < 0
       BEGIN SELECT RAISE(ABORT, 'Ligne d’achat invalide'); END''',
    '''CREATE TRIGGER trg_achats_valeurs_update
       BEFORE UPDATE ON lignes_achat
       WHEN NEW.quantite <= 0 OR NEW.prix_unitaire < 0 OR NEW.total < 0
       BEGIN SELECT RAISE(ABORT, 'Ligne d’achat invalide'); END''',
  ];
  for (final statement in statements) {
    await db.customStatement(statement);
  }
}

Future<void> _dropTriggersStatistiques(AppDatabase db) async {
  const triggers = [
    'trg_facture_stats_insert', 'trg_facture_stats_total_update', 'trg_ligne_facture_stats_insert',
    'trg_facture_encaissee', 'trg_facture_annulee_stats', 'trg_achat_stats_insert',
    'trg_perte_stats_insert', 'trg_depense_stats_insert',
    'trg_ligne_facture_stats_update', 'trg_achat_annule_stats',
    'trg_perte_annulee_stats', 'trg_depense_annulee_stats',
    'trg_depense_montant_update',
  ];
  for (final trigger in triggers) {
    await db.customStatement('DROP TRIGGER IF EXISTS $trigger');
  }
}

Future<void> _reconstruireStatsDepuisSources(AppDatabase db) async {
  // Pendant une migration en chaîne (ex: v14 -> v18 en une seule ouverture),
  // cette fonction peut être invoquée AVANT que la colonne `marge_brute`
  // n'existe encore. On détecte sa présence pour rester rétro-compatible.
  final colonnes = await db.customSelect("PRAGMA table_info(lignes_facture)").get();
  final aMargeBrute = colonnes.any((row) => row.data['name'] == 'marge_brute');
  final expressionMarge = aMargeBrute ? 'l.marge_brute' : '(CASE WHEN l.prix_achat > 0 THEN (l.prix_unitaire-l.prix_achat)*l.quantite ELSE 0 END)';
  await db.customStatement('DELETE FROM stats_journalieres');
  await db.customStatement('DELETE FROM stats_hebdomadaires');
  await db.customStatement('DELETE FROM stats_mensuelles');
  await db.customStatement('DELETE FROM stats_annuelles');
  await db.customStatement('''
    INSERT INTO stats_journalieres(periode, chiffre_affaires, benefice_facture, benefice_encaisse, achats, pertes, depenses, factures_count, updated_at)
    SELECT jours.periode, COALESCE(v.ca,0), COALESCE(v.bf,0), COALESCE(v.be,0), COALESCE(a.total,0), COALESCE(p.total,0), COALESCE(d.total,0), COALESCE(v.nombre,0), CAST(strftime('%s','now') AS INTEGER)
    FROM (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode FROM factures UNION SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM bons_achat UNION SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM pertes UNION SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM depenses) jours
    LEFT JOIN (SELECT vf.periode, vf.ca, vf.nombre, COALESCE(m.bf,0) bf, COALESCE(m.be,0) be FROM (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode, SUM(total) ca, COUNT(*) nombre FROM factures WHERE statut IN ('payee','credit') GROUP BY periode) vf LEFT JOIN (SELECT strftime('%Y-%m-%d', f.date, 'unixepoch', 'localtime') periode, SUM($expressionMarge) bf, SUM(CASE WHEN f.statut='payee' THEN $expressionMarge ELSE 0 END) be FROM factures f JOIN lignes_facture l ON l.facture_id=f.id WHERE f.statut IN ('payee','credit') GROUP BY periode) m ON m.periode=vf.periode) v ON v.periode=jours.periode
    LEFT JOIN (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode, SUM(total) total FROM bons_achat WHERE statut != 'annule' GROUP BY periode) a ON a.periode=jours.periode
    LEFT JOIN (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode, SUM(valeur) total FROM pertes WHERE statut != 'annulee' GROUP BY periode) p ON p.periode=jours.periode
    LEFT JOIN (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') periode, SUM(montant) total FROM depenses WHERE statut != 'annulee' GROUP BY periode) d ON d.periode=jours.periode
  ''');
  const rollups = {'stats_hebdomadaires': "strftime('%Y-W%W', periode)", 'stats_mensuelles': "substr(periode, 1, 7)", 'stats_annuelles': "substr(periode, 1, 4)"};
  for (final e in rollups.entries) {
    await db.customStatement('''INSERT INTO ${e.key}(periode, chiffre_affaires, benefice_facture, benefice_encaisse, achats, pertes, depenses, factures_count, updated_at) SELECT ${e.value}, SUM(chiffre_affaires), SUM(benefice_facture), SUM(benefice_encaisse), SUM(achats), SUM(pertes), SUM(depenses), SUM(factures_count), MAX(updated_at) FROM stats_journalieres GROUP BY ${e.value}''');
  }
}

/// Migration v17 : assainit les lots existants et reconstruit le CUMP
/// officiel de chaque produit depuis ses lots actifs (section 4.2 / 18 / 21).
///
/// Idempotente : peut être rejouée sans effet de bord supplémentaire.
/// Migration v18 : recalcule pour chaque ligne de vente déjà existante sa
/// quantité réelle en kg, son coût de sortie et sa marge, en respectant la
/// distinction quantité commerciale (carton) / quantité de stock (kg).
/// Idempotente.
Future<void> _migrerValorisationLignesFacture(AppDatabase db) async {
  await db.customStatement('''
    UPDATE lignes_facture
    SET quantite_stock_kg = CASE
          WHEN type_vente = 'gros' THEN quantite * COALESCE(format_pack, 0)
          ELSE quantite
        END
  ''');
  await db.customStatement('''
    UPDATE lignes_facture
    SET cout_total_sortie = quantite_stock_kg * COALESCE(prix_achat, 0)
  ''');
  await db.customStatement('''
    UPDATE lignes_facture
    SET marge_brute = COALESCE(total, 0) - cout_total_sortie
  ''');
}

/// Migration v22 : renseigne le stock total réel (vrac + cartons fermés
/// convertis en kg) pour que les alertes de rupture ne se basent plus
/// jamais sur le seul stock vrac (section 18).
/// Migration v23 : une ligne de vente historique dont `prix_achat` valait
/// 0/NULL (donnée antérieure au suivi des coûts) ne peut PAS voir son coût
/// de sortie reconstruit avec certitude. On ne lui attribue jamais
/// silencieusement une marge de 100% : `coutFiable=0` la marque comme
/// approximative, à afficher explicitement comme « coût inconnu » (section
/// 21). Idempotente.
Future<void> _marquerCoutsHistoriquesIrrecuperables(AppDatabase db) async {
  await db.customStatement('''
    UPDATE lignes_facture
    SET cout_fiable = 0
    WHERE COALESCE(prix_achat, 0) <= 0 AND COALESCE(quantite_stock_kg, 0) > 0
  ''');
}

Future<void> _renseignerStockTotalKg(AppDatabase db) async {
  await db.customStatement('''
    UPDATE produits
    SET stock_total_kg = COALESCE((
      SELECT SUM(COALESCE(kg_vrac_restant, 0) + COALESCE(nb_cartons_restant, 0) * COALESCE(format_pack_kg, 0))
      FROM lots_stock
      WHERE lots_stock.produit_id = produits.id AND lots_stock.statut = 'actif'
    ), stock_kg)
  ''');
}

Future<void> _migrerCumpEtStatutLots(AppDatabase db) async {
  // 1. Les lots déjà épuisés (quantite_restante = 0) ne doivent conserver
  //    aucun compartiment résiduel : sinon ils fausseraient tout calcul basé
  //    sur kg_vrac_restant + nb_cartons_restant * format_pack_kg.
  await db.customStatement('''
    UPDATE lots_stock
    SET kg_vrac_restant = 0, nb_cartons_restant = 0
    WHERE quantite_restante <= 0.0001
  ''');

  // 2. Statut initial déduit de la quantité restante. Les annulations
  //    explicites postérieures utiliseront désormais 'annule'/'retourne'.
  await db.customStatement('''
    UPDATE lots_stock
    SET statut = CASE WHEN quantite_restante > 0.0001 THEN 'actif' ELSE 'epuise' END
  ''');

  // 3. CUMP par produit = valeur totale des lots actifs / quantité totale
  //    réelle (kg vrac + cartons restants * format), jamais stockKg +
  //    stockCartons * poidsParCarton seul.
  await db.customStatement('''
    UPDATE produits
    SET cump_unitaire = COALESCE((
      SELECT SUM(
               (COALESCE(kg_vrac_restant, 0) + COALESCE(nb_cartons_restant, 0) * COALESCE(format_pack_kg, 0))
               * COALESCE(cout_reel_unitaire, prix_unitaire)
             )
             / NULLIF(SUM(COALESCE(kg_vrac_restant, 0) + COALESCE(nb_cartons_restant, 0) * COALESCE(format_pack_kg, 0)), 0)
      FROM lots_stock
      WHERE lots_stock.produit_id = produits.id AND lots_stock.statut = 'actif'
    ), prix_achat, 0)
  ''');
}

Future<void> _installerSeoaisTables(AppDatabase db) async {
  const statements = [
    '''CREATE TABLE IF NOT EXISTS ai_agent_profiles (agent_id TEXT PRIMARY KEY, weight REAL NOT NULL DEFAULT 1, confidence REAL NOT NULL DEFAULT .5, updated_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))''',
    '''CREATE TABLE IF NOT EXISTS ai_decision_memory (id INTEGER PRIMARY KEY AUTOINCREMENT, decision_id TEXT NOT NULL UNIQUE, agent_id TEXT, summary TEXT NOT NULL, prediction REAL NOT NULL DEFAULT 0, actual REAL, success_score REAL, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)), resolved_at INTEGER)''',
    '''CREATE TABLE IF NOT EXISTS ai_adaptive_rules (id INTEGER PRIMARY KEY AUTOINCREMENT, rule_key TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1, condition_text TEXT NOT NULL, action_text TEXT NOT NULL, performance_score REAL NOT NULL DEFAULT .5, active INTEGER NOT NULL DEFAULT 1, parent_id INTEGER, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))''',
    '''CREATE TABLE IF NOT EXISTS ai_learning_audit (id INTEGER PRIMARY KEY AUTOINCREMENT, target_type TEXT NOT NULL, target_id TEXT NOT NULL, before_value TEXT NOT NULL, after_value TEXT NOT NULL, reason TEXT NOT NULL, created_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))''',
    '''CREATE TABLE IF NOT EXISTS ai_model_performance (model_id TEXT PRIMARY KEY, enabled INTEGER NOT NULL DEFAULT 1, error_score REAL NOT NULL DEFAULT 1, compute_cost REAL NOT NULL DEFAULT 1, updated_at INTEGER NOT NULL DEFAULT (CAST(strftime('%s','now') AS INTEGER)))''',
  ];
  for (final statement in statements) { await db.customStatement(statement); }
}

Future<void> _installerTriggersStatistiques(AppDatabase db) async {
  const statements = <String>[
    '''CREATE TRIGGER trg_facture_stats_insert AFTER INSERT ON factures WHEN NEW.statut IN ('payee', 'credit') BEGIN
      INSERT INTO stats_journalieres(periode, chiffre_affaires, benefice_facture, benefice_encaisse, achats, pertes, depenses, factures_count, updated_at)
      VALUES(strftime('%Y-%m-%d', NEW.date, 'unixepoch', 'localtime'), NEW.total, 0, 0, 0, 0, 0, 1, CAST(strftime('%s','now') AS INTEGER))
      ON CONFLICT(periode) DO UPDATE SET chiffre_affaires = chiffre_affaires + NEW.total, factures_count = factures_count + 1, updated_at = CAST(strftime('%s','now') AS INTEGER);
    END''',
    '''CREATE TRIGGER trg_facture_stats_total_update AFTER UPDATE OF total ON factures WHEN NEW.statut IN ('payee', 'credit') BEGIN
      INSERT INTO stats_journalieres(periode, chiffre_affaires, benefice_facture, benefice_encaisse, achats, pertes, depenses, factures_count, updated_at)
      VALUES(strftime('%Y-%m-%d', NEW.date, 'unixepoch', 'localtime'), NEW.total - OLD.total, 0, 0, 0, 0, 0, 0, CAST(strftime('%s','now') AS INTEGER))
      ON CONFLICT(periode) DO UPDATE SET chiffre_affaires = chiffre_affaires + (NEW.total - OLD.total), updated_at = CAST(strftime('%s','now') AS INTEGER);
    END''',
    '''CREATE TRIGGER trg_ligne_facture_stats_insert AFTER INSERT ON lignes_facture WHEN EXISTS(SELECT 1 FROM factures WHERE id = NEW.facture_id AND statut IN ('payee', 'credit')) BEGIN
      UPDATE stats_journalieres
      SET benefice_facture = benefice_facture + NEW.marge_brute,
          benefice_encaisse = benefice_encaisse + CASE WHEN (SELECT statut FROM factures WHERE id = NEW.facture_id) = 'payee' THEN NEW.marge_brute ELSE 0 END,
          updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM factures WHERE id = NEW.facture_id);
    END''',
    '''CREATE TRIGGER trg_ligne_facture_stats_update AFTER UPDATE OF marge_brute ON lignes_facture WHEN EXISTS(SELECT 1 FROM factures WHERE id = NEW.facture_id AND statut IN ('payee', 'credit')) BEGIN
      UPDATE stats_journalieres
      SET benefice_facture = benefice_facture + (NEW.marge_brute - OLD.marge_brute),
          benefice_encaisse = benefice_encaisse + CASE WHEN (SELECT statut FROM factures WHERE id = NEW.facture_id) = 'payee' THEN (NEW.marge_brute - OLD.marge_brute) ELSE 0 END,
          updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = (SELECT strftime('%Y-%m-%d', date, 'unixepoch', 'localtime') FROM factures WHERE id = NEW.facture_id);
    END''',
    '''CREATE TRIGGER trg_facture_encaissee AFTER UPDATE OF statut ON factures WHEN OLD.statut = 'credit' AND NEW.statut = 'payee' BEGIN
      UPDATE stats_journalieres SET benefice_encaisse = benefice_encaisse + COALESCE((SELECT SUM(marge_brute) FROM lignes_facture WHERE facture_id = NEW.id), 0), updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = strftime('%Y-%m-%d', NEW.date, 'unixepoch', 'localtime');
    END''',
    '''CREATE TRIGGER trg_facture_annulee_stats AFTER UPDATE OF statut ON factures WHEN OLD.statut IN ('payee','credit') AND NEW.statut = 'annulee' BEGIN
      UPDATE stats_journalieres
      SET chiffre_affaires = chiffre_affaires - OLD.total,
          factures_count = MAX(0, factures_count - 1),
          benefice_facture = benefice_facture - COALESCE((SELECT SUM(marge_brute) FROM lignes_facture WHERE facture_id = OLD.id), 0),
          benefice_encaisse = benefice_encaisse - CASE WHEN OLD.statut = 'payee' THEN COALESCE((SELECT SUM(marge_brute) FROM lignes_facture WHERE facture_id = OLD.id), 0) ELSE 0 END,
          updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = strftime('%Y-%m-%d', OLD.date, 'unixepoch', 'localtime');
    END''',
    '''CREATE TRIGGER trg_achat_stats_insert AFTER INSERT ON bons_achat WHEN NEW.statut != 'annule' BEGIN
      INSERT INTO stats_journalieres(periode, chiffre_affaires, benefice_facture, benefice_encaisse, achats, pertes, depenses, factures_count, updated_at)
      VALUES(strftime('%Y-%m-%d', NEW.date, 'unixepoch', 'localtime'), 0, 0, 0, NEW.total, 0, 0, 0, CAST(strftime('%s','now') AS INTEGER))
      ON CONFLICT(periode) DO UPDATE SET achats = achats + NEW.total, updated_at = CAST(strftime('%s','now') AS INTEGER);
    END''',
    '''CREATE TRIGGER trg_achat_annule_stats AFTER UPDATE OF statut ON bons_achat WHEN OLD.statut != 'annule' AND NEW.statut = 'annule' BEGIN
      UPDATE stats_journalieres SET achats = achats - OLD.total, updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = strftime('%Y-%m-%d', OLD.date, 'unixepoch', 'localtime');
    END''',
    '''CREATE TRIGGER trg_perte_stats_insert AFTER INSERT ON pertes WHEN NEW.statut != 'annulee' BEGIN
      INSERT INTO stats_journalieres(periode, chiffre_affaires, benefice_facture, benefice_encaisse, achats, pertes, depenses, factures_count, updated_at)
      VALUES(strftime('%Y-%m-%d', NEW.date, 'unixepoch', 'localtime'), 0, 0, 0, 0, NEW.valeur, 0, 0, CAST(strftime('%s','now') AS INTEGER))
      ON CONFLICT(periode) DO UPDATE SET pertes = pertes + NEW.valeur, updated_at = CAST(strftime('%s','now') AS INTEGER);
    END''',
    '''CREATE TRIGGER trg_perte_annulee_stats AFTER UPDATE OF statut ON pertes WHEN OLD.statut != 'annulee' AND NEW.statut = 'annulee' BEGIN
      UPDATE stats_journalieres SET pertes = pertes - OLD.valeur, updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = strftime('%Y-%m-%d', OLD.date, 'unixepoch', 'localtime');
    END''',
    '''CREATE TRIGGER trg_depense_stats_insert AFTER INSERT ON depenses WHEN NEW.statut != 'annulee' BEGIN
      INSERT INTO stats_journalieres(periode, chiffre_affaires, benefice_facture, benefice_encaisse, achats, pertes, depenses, factures_count, updated_at)
      VALUES(strftime('%Y-%m-%d', NEW.date, 'unixepoch', 'localtime'), 0, 0, 0, 0, 0, NEW.montant, 0, CAST(strftime('%s','now') AS INTEGER))
      ON CONFLICT(periode) DO UPDATE SET depenses = depenses + NEW.montant, updated_at = CAST(strftime('%s','now') AS INTEGER);
    END''',
    '''CREATE TRIGGER trg_depense_montant_update AFTER UPDATE OF montant ON depenses WHEN NEW.statut != 'annulee' BEGIN
      UPDATE stats_journalieres SET depenses = depenses + (NEW.montant - OLD.montant), updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = strftime('%Y-%m-%d', NEW.date, 'unixepoch', 'localtime');
    END''',
    '''CREATE TRIGGER trg_depense_annulee_stats AFTER UPDATE OF statut ON depenses WHEN OLD.statut != 'annulee' AND NEW.statut = 'annulee' BEGIN
      UPDATE stats_journalieres SET depenses = depenses - OLD.montant, updated_at = CAST(strftime('%s','now') AS INTEGER)
      WHERE periode = strftime('%Y-%m-%d', OLD.date, 'unixepoch', 'localtime');
    END''',
  ];
  for (final statement in statements) {
    await db.customStatement(statement);
  }
}
