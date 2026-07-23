import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/app_exception.dart';
import '../../core/utils/formatters.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'analytique_repository.dart';
import 'stats_repository.dart';
import 'financial_accounts_repository.dart';

/// Une ligne du journal de caisse quotidien (section 14).
class JournalCaisseLigne {
  final DateTime dateHeure;
  final String numeroFacture;
  final String client;
  final String produitNom;
  final String typeVente;
  final double quantiteCommerciale;
  final String unite;
  final double quantiteKg;
  final double prixUnitaire;
  final double remiseLigne;
  final double totalHt;
  final double montantEncaisse;
  final double resteDu;
  final String modePaiement;
  final String statut;

  const JournalCaisseLigne({
    required this.dateHeure,
    required this.numeroFacture,
    required this.client,
    required this.produitNom,
    required this.typeVente,
    required this.quantiteCommerciale,
    required this.unite,
    required this.quantiteKg,
    required this.prixUnitaire,
    required this.remiseLigne,
    required this.totalHt,
    required this.montantEncaisse,
    required this.resteDu,
    required this.modePaiement,
    required this.statut,
  });
}

/// Pied de page du journal de caisse (section 14).
class JournalCaissePiedDePage {
  final double totalFacture;
  final double totalEncaisse;
  final double ventesCredit;
  final double creancesCreees;
  final int nombreTransactions;
  const JournalCaissePiedDePage({
    required this.totalFacture,
    required this.totalEncaisse,
    required this.ventesCredit,
    required this.creancesCreees,
    required this.nombreTransactions,
  });
}

/// Une ligne du rapport stock/pertes journalier (section 14).
class StockJourLigne {
  final int produitId;
  final String produitNom;
  final double stockOuverture;
  final double entrees;
  final double ventesKg;
  final double pertesKg;
  final double valeurPertes;
  final double stockTheoriqueFinal;
  final double stockReel;
  final double ecartInventaire;
  final double valeurStockFinal;
  const StockJourLigne({
    required this.produitId,
    required this.produitNom,
    required this.stockOuverture,
    required this.entrees,
    required this.ventesKg,
    required this.pertesKg,
    required this.valeurPertes,
    required this.stockTheoriqueFinal,
    required this.stockReel,
    required this.ecartInventaire,
    required this.valeurStockFinal,
  });
}


/// Compte de résultat mensuel (section 15).
class CompteResultatMensuel {
  final int annee;
  final int mois;
  final double caBrut, remises, caHtNet, tva, caTtc;
  final double crmv, margeBrute, pertesValorisees, depensesExploitation, resultatNet;
  final double achatsPeriode, valeurStockFinal, creancesClients, dettesFournisseurs;
  final double totalEncaisse, totalDecaisse;
  /// CA HT dont le coût de revient n'a pas pu être reconstruit avec
  /// certitude (données historiques antérieures au suivi des coûts). La
  /// marge affichée sous-estime la réalité sur ce montant plutôt que de la
  /// présenter comme fiable à 100% (section 21).
  final double caCoutInconnuHt;
  const CompteResultatMensuel({
    required this.annee, required this.mois,
    required this.caBrut, required this.remises, required this.caHtNet, required this.tva, required this.caTtc,
    required this.crmv, required this.margeBrute, required this.pertesValorisees, required this.depensesExploitation, required this.resultatNet,
    required this.achatsPeriode, required this.valeurStockFinal, required this.creancesClients, required this.dettesFournisseurs,
    required this.totalEncaisse, required this.totalDecaisse, this.caCoutInconnuHt = 0,
  });
}

/// Fiche de stock mensuelle par produit (section 15).
class FicheStockMensuelle {
  final int produitId;
  final String produitNom;
  final double stockInitialKg, quantiteAchetee, quantiteVendue, quantitePerdue, ajustements;
  final double stockFinalTheorique, stockFinalReel, ecart;
  final double cumpOuverture, cumpCloture, valeurStockFinal;
  const FicheStockMensuelle({
    required this.produitId, required this.produitNom,
    required this.stockInitialKg, required this.quantiteAchetee, required this.quantiteVendue, required this.quantitePerdue, required this.ajustements,
    required this.stockFinalTheorique, required this.stockFinalReel, required this.ecart,
    required this.cumpOuverture, required this.cumpCloture, required this.valeurStockFinal,
  });
  double get tauxPertePct {
    final flux = quantiteVendue + quantitePerdue;
    return flux <= 0 ? 0 : quantitePerdue / flux * 100;
  }
}

/// Une ligne du bilan (actif ou passif), section 16.
class LigneBilan {
  final String libelle;
  final double montant;
  const LigneBilan(this.libelle, this.montant);
}

/// Bilan annuel simplifié (section 16). N'équilibre jamais artificiellement:
/// `ecart` doit être affiché tel quel si actif != passif+capitaux propres.
class BilanAnnuel {
  final int annee;
  final List<LigneBilan> actif;
  final List<LigneBilan> passif;
  const BilanAnnuel({required this.annee, required this.actif, required this.passif});
  double get totalActif => actif.fold(0, (s, l) => s + l.montant);
  double get totalPassif => passif.fold(0, (s, l) => s + l.montant);
  double get ecart => totalActif - totalPassif;
  bool get equilibre => ecart.abs() < 1;
}

/// Une ligne du tableau annuel de rentabilité (section 16).
class RentabiliteMois {
  final int mois;
  final double ca, crmv, margeBrute, pertes, depenses, resultatNet;
  final double? croissanceMensuellePct;
  final double tauxMargePct, tauxPertePct;
  final double valeurStock, creances, dettes;
  const RentabiliteMois({
    required this.mois, required this.ca, required this.crmv, required this.margeBrute,
    required this.pertes, required this.depenses, required this.resultatNet,
    required this.croissanceMensuellePct, required this.tauxMargePct, required this.tauxPertePct,
    required this.valeurStock, required this.creances, required this.dettes,
  });
}

class VenteJour {
  final DateTime date;
  final double total;
  const VenteJour(this.date, this.total);
}

class SyntheseMensuelle {
  final double ventes;
  final double achats;
  final double pertes;
  const SyntheseMensuelle({required this.ventes, required this.achats, required this.pertes});
}

class PerteMotif {
  final String motif;
  final double valeur;
  const PerteMotif(this.motif, this.valeur);
}

class BeneficeProduit {
  final int produitId;
  final String produitNom;
  final double quantite;
  final double chiffreAffaires;
  final double coutAchat;
  final double benefice;

  const BeneficeProduit({
    required this.produitId,
    required this.produitNom,
    required this.quantite,
    required this.chiffreAffaires,
    required this.coutAchat,
    required this.benefice,
  });

  double get margePct => chiffreAffaires == 0 ? 0 : benefice / chiffreAffaires * 100;
}

/// Agrégations financières exécutées par SQLite et par les tables statistiques.
class RapportRepository {
  final AppDatabase _db;
  final FinancialAccountsRepository _comptes;
  RapportRepository(this._db, [FinancialAccountsRepository? comptes]) : _comptes = comptes ?? FinancialAccountsRepository(_db);

  Future<T> _guard<T>(String code, Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      throw AppException(code, 'Erreur rapport', error);
    }
  }

  /// Journal de caisse du jour, une ligne par article vendu, calculé EN
  /// DIRECT (Drift `watch()`) depuis les factures et lignes de facture —
  /// réactif sans bouton Actualiser (section 13/14).
  ///
  /// Le montant encaissé/reste dû est réparti au prorata du montant déjà
  /// payé sur la facture (`factures.paye`), faute d'une table de paiements
  /// détaillée par ligne.
  Stream<List<JournalCaisseLigne>> watchJournalCaisse(DateTime jour) {
    final debut = DateTime(jour.year, jour.month, jour.day);
    final fin = debut.add(const Duration(days: 1));
    final query = _db.select(_db.lignesFacture).join([
      innerJoin(_db.factures, _db.factures.id.equalsExp(_db.lignesFacture.factureId)),
    ])
      ..where(_db.factures.date.isBetweenValues(debut, fin) & _db.factures.statut.equals('annulee').not())
      ..orderBy([OrderingTerm.asc(_db.factures.date)]);
    return query.watch().map((rows) => rows.map((row) {
          final l = row.readTable(_db.lignesFacture);
          final f = row.readTable(_db.factures);
          final proportion = f.total <= 0 ? 0.0 : l.total / f.total;
          final encaisseLigne = f.paye * proportion;
          return JournalCaisseLigne(
            dateHeure: f.date,
            numeroFacture: f.numero,
            client: f.clientNom ?? 'Client comptoir',
            produitNom: l.produitNom,
            typeVente: l.typeVente ?? 'detail',
            quantiteCommerciale: l.quantite,
            unite: l.unite ?? 'kg',
            quantiteKg: l.quantiteStockKg,
            prixUnitaire: l.prixUnitaire,
            remiseLigne: 0,
            totalHt: l.total,
            montantEncaisse: encaisseLigne,
            resteDu: l.total - encaisseLigne,
            modePaiement: f.modePaiement ?? (f.statut == 'credit' ? 'credit' : 'especes'),
            statut: f.statut,
          );
        }).toList());
  }

  /// Pied de page du journal de caisse (section 14).
  JournalCaissePiedDePage piedDePageJournal(List<JournalCaisseLigne> lignes) {
    final numeros = lignes.map((l) => l.numeroFacture).toSet();
    final totalFacture = lignes.fold<double>(0, (s, l) => s + l.totalHt);
    final totalEncaisse = lignes.fold<double>(0, (s, l) => s + l.montantEncaisse);
    final ventesCredit = lignes.where((l) => l.statut == 'credit').fold<double>(0, (s, l) => s + l.totalHt);
    final creances = lignes.where((l) => l.statut == 'credit').fold<double>(0, (s, l) => s + l.resteDu);
    return JournalCaissePiedDePage(
      totalFacture: totalFacture,
      totalEncaisse: totalEncaisse,
      ventesCredit: ventesCredit,
      creancesCreees: creances,
      nombreTransactions: numeros.length,
    );
  }

  /// Rapport stock et pertes du jour, produit par produit (section 14).
  ///
  /// Le stock d'ouverture est RECONSTRUIT depuis les mouvements réels
  /// (achats validés, ventes, pertes actives) survenus entre la fin de la
  /// journée demandée et maintenant — jamais recopié du stock affiché
  /// aujourd'hui, qui ne correspondrait qu'au jour courant.
  Future<List<StockJourLigne>> rapportStockPertesJour(DateTime jour) => _guard('rapport.stock_jour', () async {
        final debut = DateTime(jour.year, jour.month, jour.day);
        final fin = debut.add(const Duration(days: 1));
        final maintenant = DateTime.now();
        final produits = await _db.select(_db.produits).get();
        final resultat = <StockJourLigne>[];
        for (final p in produits) {
          // Mouvements entre la fin de la journée demandée et maintenant :
          // pour remonter du stock actuel au stock de clôture du jour `jour`.
          final entreesApres = await _sommeEntrees(p.id, fin, maintenant);
          final sortiesApres = await _sommeSorties(p.id, fin, maintenant);
          final stockCloture = p.stockKg - entreesApres + sortiesApres;

          final entreesJour = await _sommeEntrees(p.id, debut, fin);
          final ventesJour = await _sommeVentesKg(p.id, debut, fin);
          final pertesJour = await _sommePertesKg(p.id, debut, fin);
          final valeurPertesJour = await _sommePertesValeur(p.id, debut, fin);
          final stockOuverture = stockCloture - entreesJour + ventesJour + pertesJour;
          final stockTheoriqueFinal = stockOuverture + entreesJour - ventesJour - pertesJour;

          // Aucune fonctionnalité de comptage physique n'existe encore dans
          // l'application : en l'absence d'inventaire daté, le stock réel du
          // jour ne peut être que le stock théorique (écart nul par défaut).
          final stockReel = jour.year == DateTime.now().year && jour.month == DateTime.now().month && jour.day == DateTime.now().day ? p.stockKg : stockTheoriqueFinal;

          if (entreesJour == 0 && ventesJour == 0 && pertesJour == 0 && stockOuverture.abs() < .001 && stockTheoriqueFinal.abs() < .001) {
            continue;
          }
          resultat.add(StockJourLigne(
            produitId: p.id,
            produitNom: p.nom,
            stockOuverture: stockOuverture,
            entrees: entreesJour,
            ventesKg: ventesJour,
            pertesKg: pertesJour,
            valeurPertes: valeurPertesJour,
            stockTheoriqueFinal: stockTheoriqueFinal,
            stockReel: stockReel,
            ecartInventaire: stockReel - stockTheoriqueFinal,
            valeurStockFinal: stockTheoriqueFinal * (p.cumpUnitaire > 0 ? p.cumpUnitaire : p.prixAchat),
          ));
        }
        return resultat;
      });

  /// Compte de résultat mensuel (section 15). Le CA brut/remise/TVA sont
  /// reconstitués facture par facture (la remise est un taux au niveau de
  /// la facture, pas de la ligne) pour rester cohérents avec la façon dont
  /// `FactureRepository.creerFacture` calcule le total.
  ///
  /// LIMITE ASSUMÉE : `créances clients`/`totalEncaisse` utilisent le solde
  /// `paye` actuel des factures, faute d'un historique des paiements par
  /// date (aucune table de paiements détaillée n'existe encore — voir
  /// section 11). Pour le mois en cours, ces chiffres sont exacts ; pour un
  /// mois passé, un paiement reçu après coup sur une ancienne facture n'est
  /// pas isolé au bon mois.
  Future<CompteResultatMensuel> compteResultatMensuel(int annee, int mois) => _guard('rapport.mensuel', () async {
        final debut = DateTime(annee, mois);
        final fin = DateTime(annee, mois + 1);

        final facturesRow = await _db.customSelect(
          '''SELECT
            COALESCE(SUM(sous_total), 0.0) ca_brut,
            COALESCE(SUM(sous_total * remise / 100.0), 0.0) remises,
            COALESCE(SUM(sous_total * (1 - remise / 100.0)), 0.0) ca_ht_net,
            COALESCE(SUM(sous_total * (1 - remise / 100.0) * tva / 100.0), 0.0) tva_montant,
            COALESCE(SUM(total), 0.0) ca_ttc,
            COALESCE(SUM(paye), 0.0) total_encaisse
          FROM (
            SELECT f.id, f.total, f.remise, f.tva, f.paye,
              (SELECT COALESCE(SUM(total), 0) FROM lignes_facture WHERE facture_id = f.id) sous_total
            FROM factures f WHERE f.statut != 'annulee' AND f.date >= ? AND f.date < ?
          )''',
          variables: [Variable(_epochOf(debut)), Variable(_epochOf(fin))],
          readsFrom: {_db.factures, _db.lignesFacture},
        ).getSingle();

        final crmvRow = await _db.customSelect(
          '''SELECT COALESCE(SUM(l.cout_total_sortie), 0.0) total FROM lignes_facture l
             JOIN factures f ON f.id = l.facture_id
             WHERE f.statut != 'annulee' AND f.date >= ? AND f.date < ?''',
          variables: [Variable(_epochOf(debut)), Variable(_epochOf(fin))],
          readsFrom: {_db.lignesFacture, _db.factures},
        ).getSingle();

        final coutInconnuRow = await _db.customSelect(
          '''SELECT COALESCE(SUM(l.total), 0.0) total FROM lignes_facture l
             JOIN factures f ON f.id = l.facture_id
             WHERE f.statut != 'annulee' AND l.cout_fiable = 0 AND f.date >= ? AND f.date < ?''',
          variables: [Variable(_epochOf(debut)), Variable(_epochOf(fin))],
          readsFrom: {_db.lignesFacture, _db.factures},
        ).getSingle();

        final pertesMois = await _sommePertesValeur(-1, debut, fin, tousProduits: true);
        final depensesRow = await _db.customSelect(
          "SELECT COALESCE(SUM(montant), 0.0) total FROM depenses WHERE statut != 'annulee' AND date >= ? AND date < ?",
          variables: [Variable(_epochOf(debut)), Variable(_epochOf(fin))],
          readsFrom: {_db.depenses},
        ).getSingle();
        final achatsRow = await _db.customSelect(
          '''SELECT COALESCE(SUM(total), 0.0) total, COALESCE(SUM(paye), 0.0) paye
             FROM bons_achat WHERE statut != 'annule' AND date >= ? AND date < ?''',
          variables: [Variable(_epochOf(debut)), Variable(_epochOf(fin))],
          readsFrom: {_db.bonsAchat},
        ).getSingle();

        final creancesRow = await _db.customSelect(
          '''SELECT COALESCE(SUM(total - paye), 0.0) total FROM factures
             WHERE statut = 'credit' AND date < ?''',
          variables: [Variable(_epochOf(fin))],
          readsFrom: {_db.factures},
        ).getSingle();
        final dettesRow = await _db.customSelect(
          '''SELECT COALESCE(SUM(total - paye), 0.0) total FROM bons_achat
             WHERE statut != 'annule' AND date < ?''',
          variables: [Variable(_epochOf(fin))],
          readsFrom: {_db.bonsAchat},
        ).getSingle();

        final valeurStock = await _valeurStockA(fin);

        final caBrut = facturesRow.read<double>('ca_brut');
        final remises = facturesRow.read<double>('remises');
        final caHtNet = facturesRow.read<double>('ca_ht_net');
        final crmv = crmvRow.read<double>('total');
        final margeBrute = caHtNet - crmv;
        final depenses = depensesRow.read<double>('total');
        final resultatNet = margeBrute - pertesMois - depenses;

        return CompteResultatMensuel(
          annee: annee, mois: mois,
          caBrut: caBrut, remises: remises, caHtNet: caHtNet,
          tva: facturesRow.read<double>('tva_montant'), caTtc: facturesRow.read<double>('ca_ttc'),
          crmv: crmv, margeBrute: margeBrute, pertesValorisees: pertesMois,
          depensesExploitation: depenses, resultatNet: resultatNet,
          achatsPeriode: achatsRow.read<double>('total'),
          valeurStockFinal: valeurStock,
          creancesClients: creancesRow.read<double>('total'),
          dettesFournisseurs: dettesRow.read<double>('total'),
          totalEncaisse: facturesRow.read<double>('total_encaisse'),
          totalDecaisse: achatsRow.read<double>('paye') + depenses,
          caCoutInconnuHt: coutInconnuRow.read<double>('total'),
        );
      });

  /// Fiche de stock mensuelle par produit (section 15).
  ///
  /// LIMITE ASSUMÉE : le CUMP n'étant pas historisé, `cumpOuverture` est
  /// rétro-calculé à partir de la valeur du stock de clôture moins la
  /// valeur des achats du mois (approximation par moyenne pondérée
  /// inversée) — exact si le CUMP n'a pas varié pendant le mois, approché
  /// sinon. `cumpCloture` utilise le CUMP réellement stocké sur le produit.
  Future<List<FicheStockMensuelle>> ficheStockMensuelle(int annee, int mois) => _guard('rapport.stock_mensuel', () async {
        final debut = DateTime(annee, mois);
        final fin = DateTime(annee, mois + 1);
        final maintenant = DateTime.now();
        final produits = await _db.select(_db.produits).get();
        final resultat = <FicheStockMensuelle>[];
        for (final p in produits) {
          final entreesApres = await _sommeEntrees(p.id, fin, maintenant);
          final sortiesApres = await _sommeSorties(p.id, fin, maintenant);
          final stockCloture = p.stockKg - entreesApres + sortiesApres;

          final achats = await _sommeEntrees(p.id, debut, fin);
          final ventes = await _sommeVentesKg(p.id, debut, fin);
          final pertes = await _sommePertesKg(p.id, debut, fin);
          final stockInitial = stockCloture - achats + ventes + pertes;
          final stockFinalTheorique = stockInitial + achats - ventes - pertes;
          final estMoisCourant = annee == maintenant.year && mois == maintenant.month;
          final stockFinalReel = estMoisCourant ? p.stockKg : stockFinalTheorique;

          if (achats == 0 && ventes == 0 && pertes == 0 && stockInitial.abs() < .001 && stockFinalTheorique.abs() < .001) {
            continue;
          }

          final cumpCloture = p.cumpUnitaire > 0 ? p.cumpUnitaire : p.prixAchat;
          final valeurAchatsMois = await _valeurEntrees(p.id, debut, fin);
          final valeurStockFinal = stockFinalTheorique * cumpCloture;
          final valeurStockOuvertureApprox = valeurStockFinal - valeurAchatsMois + (ventes + pertes) * cumpCloture;
          final cumpOuverture = stockInitial > .001 ? (valeurStockOuvertureApprox / stockInitial).clamp(0, double.infinity) : cumpCloture;

          resultat.add(FicheStockMensuelle(
            produitId: p.id, produitNom: p.nom,
            stockInitialKg: stockInitial, quantiteAchetee: achats, quantiteVendue: ventes, quantitePerdue: pertes,
            ajustements: 0, // Aucune fonctionnalité d'ajustement manuel de stock distincte n'existe encore.
            stockFinalTheorique: stockFinalTheorique, stockFinalReel: stockFinalReel, ecart: stockFinalReel - stockFinalTheorique,
            cumpOuverture: cumpOuverture.toDouble(), cumpCloture: cumpCloture, valeurStockFinal: valeurStockFinal,
          ));
        }
        return resultat;
      });

  Future<double> _valeurEntrees(int produitId, DateTime debut, DateTime fin) async {
    final row = await _db.customSelect(
      '''SELECT COALESCE(SUM(la.quantite * la.prix_unitaire), 0.0) total FROM lignes_achat la
         JOIN bons_achat ba ON ba.id = la.bon_id
         WHERE la.produit_id = ? AND ba.statut != 'annule' AND ba.date >= ? AND ba.date < ?''',
      variables: [Variable(produitId), Variable(_epochOf(debut)), Variable(_epochOf(fin))],
      readsFrom: {_db.lignesAchat, _db.bonsAchat},
    ).getSingle();
    return row.read<double>('total');
  }

  /// Valeur totale du stock à une date donnée (toutes lignes confondues),
  /// reconstruite produit par produit comme `rapportStockPertesJour`.
  Future<double> _valeurStockA(DateTime instant) async {
    final produits = await _db.select(_db.produits).get();
    final maintenant = DateTime.now();
    var total = 0.0;
    for (final p in produits) {
      final entreesApres = await _sommeEntrees(p.id, instant, maintenant);
      final sortiesApres = await _sommeSorties(p.id, instant, maintenant);
      final stockAInstant = p.stockKg - entreesApres + sortiesApres;
      final cump = p.cumpUnitaire > 0 ? p.cumpUnitaire : p.prixAchat;
      total += stockAInstant * cump;
    }
    return total;
  }


  Future<double> _sommeEntrees(int produitId, DateTime debut, DateTime fin) async {
    final row = await _db.customSelect(
      '''SELECT COALESCE(SUM(la.quantite), 0.0) total FROM lignes_achat la
         JOIN bons_achat ba ON ba.id = la.bon_id
         WHERE la.produit_id = ? AND ba.statut != 'annule' AND ba.date >= ? AND ba.date < ?''',
      variables: [Variable(produitId), Variable(_epochOf(debut)), Variable(_epochOf(fin))],
      readsFrom: {_db.lignesAchat, _db.bonsAchat},
    ).getSingle();
    return row.read<double>('total');
  }

  Future<double> _sommeVentesKg(int produitId, DateTime debut, DateTime fin) async {
    final row = await _db.customSelect(
      '''SELECT COALESCE(SUM(lf.quantite_stock_kg), 0.0) total FROM lignes_facture lf
         JOIN factures f ON f.id = lf.facture_id
         WHERE lf.produit_id = ? AND f.statut != 'annulee' AND f.date >= ? AND f.date < ?''',
      variables: [Variable(produitId), Variable(_epochOf(debut)), Variable(_epochOf(fin))],
      readsFrom: {_db.lignesFacture, _db.factures},
    ).getSingle();
    return row.read<double>('total');
  }

  Future<double> _sommeSorties(int produitId, DateTime debut, DateTime fin) async {
    final ventes = await _sommeVentesKg(produitId, debut, fin);
    final pertes = await _sommePertesKg(produitId, debut, fin);
    return ventes + pertes;
  }

  Future<double> _sommePertesKg(int produitId, DateTime debut, DateTime fin) async {
    final row = await _db.customSelect(
      '''SELECT COALESCE(SUM(quantite), 0.0) total FROM pertes
         WHERE produit_id = ? AND statut != 'annulee' AND date >= ? AND date < ?''',
      variables: [Variable(produitId), Variable(_epochOf(debut)), Variable(_epochOf(fin))],
      readsFrom: {_db.pertes},
    ).getSingle();
    return row.read<double>('total');
  }

  Future<double> _sommePertesValeur(int produitId, DateTime debut, DateTime fin, {bool tousProduits = false}) async {
    final row = await _db.customSelect(
      tousProduits
          ? '''SELECT COALESCE(SUM(valeur), 0.0) total FROM pertes
               WHERE statut != 'annulee' AND date >= ? AND date < ?'''
          : '''SELECT COALESCE(SUM(valeur), 0.0) total FROM pertes
               WHERE produit_id = ? AND statut != 'annulee' AND date >= ? AND date < ?''',
      variables: tousProduits
          ? [Variable(_epochOf(debut)), Variable(_epochOf(fin))]
          : [Variable(produitId), Variable(_epochOf(debut)), Variable(_epochOf(fin))],
      readsFrom: {_db.pertes},
    ).getSingle();
    return row.read<double>('total');
  }

  int _epochOf(DateTime value) => value.millisecondsSinceEpoch ~/ 1000;

  Future<Map<String, dynamic>> snapshotFinancier({DateTime? from, DateTime? to}) =>
      _guard('rapport.snapshot', () async {
        final start = from ?? DateTime.now().subtract(const Duration(days: 30));
        final end = to ?? DateTime.now();
        final kpis = await StatsRepository(_db).kpis(from: start, to: end);
        final limitePeremption = DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch ~/ 1000;
        final stock = await _db.customSelect(
          '''SELECT
            COALESCE((SELECT SUM(quantite_restante * COALESCE(cout_reel_unitaire, prix_unitaire))
                      FROM lots_stock WHERE statut = 'actif' AND quantite_restante > 0), 0.0) valeur,
            COALESCE((SELECT COUNT(*) FROM produits p
                      WHERE p.stock_total_kg <= p.seuil_alerte
                        AND p.nom NOT LIKE '[ARCHIVÉ]%'
                        AND EXISTS (SELECT 1 FROM lots_stock l WHERE l.produit_id = p.id)), 0) alertes,
            COALESCE((SELECT COUNT(DISTINCT l.produit_id) FROM lots_stock l
                      JOIN produits p ON p.id = l.produit_id
                      WHERE l.statut = 'actif' AND l.quantite_restante > 0
                        AND l.date_peremption IS NOT NULL AND l.date_peremption <= ?
                        AND p.nom NOT LIKE '[ARCHIVÉ]%'), 0) perimes''',
          variables: [Variable(limitePeremption)],
          readsFrom: {_db.produits, _db.lotsStock},
        ).getSingle();
        final beneficeNet = kpis.beneficeFacture - kpis.depenses - kpis.pertes;
        return {
          'periode': '${Fmt.d(start)} → ${Fmt.d(end)}',
          'ventes': kpis.chiffreAffaires,
          'achats': kpis.achats,
          'pertes': kpis.pertes,
          'depenses': kpis.depenses,
          'benefice_brut': kpis.beneficeFacture,
          'benefice_facture': kpis.beneficeFacture,
          'benefice_encaisse': kpis.beneficeEncaisse,
          'benefice_net': beneficeNet,
          'benefice': beneficeNet,
          'marge_pct': kpis.chiffreAffaires > 0 ? beneficeNet / kpis.chiffreAffaires * 100 : 0.0,
          'valeur_stock': stock.read<double>('valeur'),
          'nb_factures': kpis.factures,
          'panier_moyen': kpis.factures == 0 ? 0.0 : kpis.chiffreAffaires / kpis.factures,
          'produits_alerte_stock': stock.read<int>('alertes'),
          'produits_perimes': stock.read<int>('perimes'),
        };
      });

  Future<List<BeneficeProduit>> beneficeParProduit({DateTime? from, DateTime? to}) =>
      _guard('rapport.benefice_produit', () async {
        final produits = await AnalytiqueRepository(_db).ventesParProduit(from: from, to: to);
        return produits
            .where((produit) => produit.coutDisponible)
            .map((produit) => BeneficeProduit(
                  produitId: produit.produitId,
                  produitNom: produit.nom,
                  quantite: produit.quantite,
                  chiffreAffaires: produit.chiffreAffaires,
                  coutAchat: produit.chiffreAffaires - produit.benefice,
                  benefice: produit.benefice,
                ))
            .toList(growable: false);
      });

  Future<List<VenteJour>> ventes30Jours({int revision = 0}) => _guard('rapport.ventes30', () async {
        final start = DateTime.now().subtract(const Duration(days: 29));
        String key(DateTime date) =>
            '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
        final rows = await (_db.select(_db.statsJournalieres)
              ..where((row) => row.periode.isBiggerOrEqualValue(key(start))))
            .get();
        final values = {for (final row in rows) row.periode: row.chiffreAffaires};
        return List.generate(30, (index) {
          final date = DateTime(start.year, start.month, start.day + index);
          return VenteJour(date, values[key(date)] ?? 0);
        });
      });

  Future<List<VenteJour>> ventes7Jours({int revision = 0}) => _guard('rapport.ventes7', () async {
        final start = DateTime.now().subtract(const Duration(days: 6));
        String key(DateTime date) =>
            '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
        final rows = await (_db.select(_db.statsJournalieres)
              ..where((row) => row.periode.isBiggerOrEqualValue(key(start))))
            .get();
        final values = {for (final row in rows) row.periode: row.chiffreAffaires};
        return List.generate(7, (index) {
          final date = DateTime(start.year, start.month, start.day + index);
          return VenteJour(date, values[key(date)] ?? 0);
        });
      });

  Future<SyntheseMensuelle> syntheseMois({int revision = 0}) => _guard('rapport.mois', () async {
        final now = DateTime.now();
        final kpis = await StatsRepository(_db).kpis(from: DateTime(now.year, now.month), to: now);
        return SyntheseMensuelle(
          ventes: kpis.chiffreAffaires,
          achats: kpis.achats,
          pertes: kpis.pertes,
        );
      });

  Future<List<PerteMotif>> pertesParMotif() => _guard('rapport.pertes_motif', () async {
        final rows = await _db.customSelect(
          "SELECT motif, SUM(valeur) total FROM pertes WHERE statut != 'annulee' GROUP BY motif ORDER BY total DESC LIMIT 50",
          readsFrom: {_db.pertes},
        ).get();
        return rows
            .map((row) => PerteMotif(row.read<String>('motif'), row.read<double>('total')))
            .toList(growable: false);
      });

  /// Bilan annuel simplifié (section 16). N'invente jamais de ligne
  /// d'équilibrage : `BilanAnnuel.ecart` est laissé tel quel pour affichage.
  ///
  /// Caisse/banque/Mobile Money/capital/apports/emprunts/résultats
  /// antérieurs proviennent des comptes saisis manuellement
  /// (`FinancialAccountsRepository`), aucune table transactionnelle
  /// existante ne permettant de les déduire (achats et dépenses n'ont pas
  /// de mode de paiement enregistré — limite déjà documentée section 11).
  /// Créances, dettes, valeur du stock et résultat de l'année sont calculés
  /// directement depuis les sources.
  Future<BilanAnnuel> bilanAnnuel(int annee) => _guard('rapport.bilan', () async {
        await _comptes.assurerComptesParDefaut();
        final finAnnee = DateTime(annee + 1);

        final caisse = await _comptes.soldeParType('caisse');
        final banque = await _comptes.soldeParType('banque');
        final momo = await _comptes.soldeParType('mobile_money');
        final autresActifs = await _comptes.soldeParType('autre_actif');
        final capital = await _comptes.soldeParType('capital');
        final apports = await _comptes.soldeParType('apport');
        final emprunts = await _comptes.soldeParType('emprunt');
        final resultatsAnterieurs = await _comptes.soldeParType('resultats_anterieurs');

        final creancesRow = await _db.customSelect(
          "SELECT COALESCE(SUM(total - paye), 0.0) total FROM factures WHERE statut = 'credit' AND date < ?",
          variables: [Variable(_epochOf(finAnnee))],
          readsFrom: {_db.factures},
        ).getSingle();
        final dettesRow = await _db.customSelect(
          "SELECT COALESCE(SUM(total - paye), 0.0) total FROM bons_achat WHERE statut != 'annule' AND date < ?",
          variables: [Variable(_epochOf(finAnnee))],
          readsFrom: {_db.bonsAchat},
        ).getSingle();
        final valeurStock = await _valeurStockA(finAnnee);

        var resultatAnnee = 0.0;
        for (var m = 1; m <= 12; m++) {
          if (DateTime(annee, m).isAfter(DateTime.now())) break;
          final cr = await compteResultatMensuel(annee, m);
          resultatAnnee += cr.resultatNet;
        }

        return BilanAnnuel(
          annee: annee,
          actif: [
            LigneBilan('Caisse', caisse),
            LigneBilan('Banque', banque),
            LigneBilan('Mobile Money', momo),
            LigneBilan('Créances clients', creancesRow.read<double>('total')),
            LigneBilan('Valeur du stock', valeurStock),
            LigneBilan('Autres actifs', autresActifs),
          ],
          passif: [
            LigneBilan('Dettes fournisseurs', dettesRow.read<double>('total')),
            LigneBilan('Emprunts', emprunts),
            LigneBilan('Capital initial', capital),
            LigneBilan('Apports complémentaires', apports),
            LigneBilan('Résultat de l\'année', resultatAnnee),
            LigneBilan('Résultats antérieurs', resultatsAnterieurs),
          ],
        );
      });

  /// Tableau annuel de rentabilité, mois par mois (section 16).
  Future<List<RentabiliteMois>> tableauRentabiliteAnnuel(int annee) => _guard('rapport.rentabilite_annuelle', () async {
        final resultat = <RentabiliteMois>[];
        double? caPrecedent;
        for (var m = 1; m <= 12; m++) {
          if (DateTime(annee, m).isAfter(DateTime.now())) break;
          final cr = await compteResultatMensuel(annee, m);
          final croissance = caPrecedent == null || caPrecedent == 0 ? null : (cr.caHtNet - caPrecedent) / caPrecedent * 100;
          resultat.add(RentabiliteMois(
            mois: m,
            ca: cr.caHtNet,
            crmv: cr.crmv,
            margeBrute: cr.margeBrute,
            pertes: cr.pertesValorisees,
            depenses: cr.depensesExploitation,
            resultatNet: cr.resultatNet,
            croissanceMensuellePct: croissance,
            tauxMargePct: cr.caHtNet <= 0 ? 0 : cr.margeBrute / cr.caHtNet * 100,
            tauxPertePct: cr.caHtNet <= 0 ? 0 : cr.pertesValorisees / cr.caHtNet * 100,
            valeurStock: cr.valeurStockFinal,
            creances: cr.creancesClients,
            dettes: cr.dettesFournisseurs,
          ));
          caPrecedent = cr.caHtNet;
        }
        return resultat;
      });
}

final rapportRepositoryProvider = Provider<RapportRepository>(
  (ref) => RapportRepository(ref.watch(databaseProvider)),
);
