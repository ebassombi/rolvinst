/// Moteur de calcul comptable central de l'ERP.
///
/// Ce service contient TOUTES les formules financières officielles de
/// l'application. Aucun écran, notifier ou repository ne doit recalculer
/// ces règles différemment : ils doivent appeler ces méthodes.
///
/// Références : sections 4.2, 5, 6, 7, 8, 9, 21 du cahier des charges
/// « ColdRoom ERP Pro - Correction Flutter ».
library cump_service;

/// Résultat d'une réévaluation de CUMP après un approvisionnement.
class CumpUpdateResult {
  /// Quantité totale disponible (kg) après l'entrée.
  final double quantiteApres;

  /// Valeur totale du stock (F) après l'entrée.
  final double valeurApres;

  /// Nouveau CUMP unitaire par kilogramme.
  final double nouveauCump;

  const CumpUpdateResult({
    required this.quantiteApres,
    required this.valeurApres,
    required this.nouveauCump,
  });
}

/// Détail du coût réel d'une ligne d'achat / réception.
class CoutReelEntree {
  final double prixAchat;
  final double transport;
  final double manutention;
  final double chargement;
  final double dechargement;
  final double fraisAnnexes;
  final double remiseFournisseur;

  const CoutReelEntree({
    required this.prixAchat,
    this.transport = 0,
    this.manutention = 0,
    this.chargement = 0,
    this.dechargement = 0,
    this.fraisAnnexes = 0,
    this.remiseFournisseur = 0,
  });

  /// Coût réel total de l'entrée, remise fournisseur déduite.
  double get coutTotal =>
      prixAchat + transport + manutention + chargement + dechargement + fraisAnnexes - remiseFournisseur;

  /// Coût réel unitaire par kilogramme réellement reçu.
  double coutUnitaire(double quantiteRecueKg) =>
      quantiteRecueKg <= 0 ? 0 : coutTotal / quantiteRecueKg;
}

/// Ligne de vente valorisée (voir section 5 : modèle des lignes de vente).
class LigneVenteValorisee {
  final double quantiteCommerciale;
  final String uniteCommerciale; // kg, carton, demi_carton, piece...
  final double formatPackKg; // 1.0 si l'unité commerciale est déjà en kg
  final double quantiteStockKg;
  final double prixVenteUnitaireCommercial;
  final double cumpUnitaireKg;
  final double remiseLigne;
  final double tauxTva;

  const LigneVenteValorisee({
    required this.quantiteCommerciale,
    required this.uniteCommerciale,
    required this.formatPackKg,
    required this.quantiteStockKg,
    required this.prixVenteUnitaireCommercial,
    required this.cumpUnitaireKg,
    this.remiseLigne = 0,
    this.tauxTva = 0,
  });

  /// CA brut de la ligne (avant remise), hors taxe.
  double get chiffreAffairesBrutHt => quantiteCommerciale * prixVenteUnitaireCommercial;

  /// CA net de remise, hors taxe. La remise ne modifie jamais le coût de sortie.
  double get chiffreAffairesNetHt => chiffreAffairesBrutHt - remiseLigne;

  /// Coût total de sortie = quantité RÉELLEMENT sortie du stock (kg) x CUMP au moment de la vente.
  /// Ne dépend jamais de la quantité commerciale ni du prix de vente.
  double get coutTotalSortie => quantiteStockKg * cumpUnitaireKg;

  /// Marge brute de la ligne = CA HT net de remise - coût total de sortie.
  /// Formule interdite : (prixCarton - coutParKg) * nbCartons.
  double get margeBrute => chiffreAffairesNetHt - coutTotalSortie;

  double get montantTva => chiffreAffairesNetHt * tauxTva;

  double get totalHt => chiffreAffairesNetHt;

  double get totalTtc => chiffreAffairesNetHt + montantTva;
}

/// Compte de résultat consolidé (section 7 : formules comptables uniques).
class ResultatPeriode {
  final double caHt;
  final double tvaCollectee;
  final double caTtc;
  final double crmv;
  final double pertesValorisees;
  final double depensesExploitation;

  const ResultatPeriode({
    required this.caHt,
    required this.tvaCollectee,
    required this.caTtc,
    required this.crmv,
    required this.pertesValorisees,
    required this.depensesExploitation,
  });

  double get margeBrute => caHt - crmv;

  double get resultatNet => margeBrute - pertesValorisees - depensesExploitation;
}

class CumpService {
  const CumpService._();

  /// Calcule le nouveau CUMP après un approvisionnement.
  ///
  ///     Valeur actuelle = quantiteAvantKg * cumpAvant
  ///     Valeur entrée   = quantiteEntreeKg * coutReelUnitaireEntree
  ///     Nouveau CUMP    = (valeur actuelle + valeur entrée)
  ///                       / (quantiteAvantKg + quantiteEntreeKg)
  ///
  /// [quantiteAvantKg] DOIT être calculée depuis la somme réelle des lots
  /// actifs (kgVracRestant + nbCartonsRestant * formatPackKg pour chaque
  /// lot), jamais depuis `stockKg + stockCartons * poidsParCarton` seul,
  /// car plusieurs lots peuvent avoir des formats différents.
  static CumpUpdateResult recalculerCump({
    required double quantiteAvantKg,
    required double cumpAvant,
    required double quantiteEntreeKg,
    required double coutReelUnitaireEntree,
  }) {
    if (quantiteEntreeKg < 0) {
      throw ArgumentError('La quantité entrée ne peut pas être négative');
    }
    final valeurActuelle = quantiteAvantKg * cumpAvant;
    final valeurEntree = quantiteEntreeKg * coutReelUnitaireEntree;
    final quantiteApres = quantiteAvantKg + quantiteEntreeKg;
    final nouveauCump = quantiteApres <= 0 ? 0.0 : (valeurActuelle + valeurEntree) / quantiteApres;
    return CumpUpdateResult(
      quantiteApres: quantiteApres,
      valeurApres: valeurActuelle + valeurEntree,
      nouveauCump: nouveauCump,
    );
  }

  /// Quantité totale réelle disponible pour un produit à partir de ses lots
  /// actifs. Ne jamais utiliser `stockKg + stockCartons * poidsParCarton`
  /// comme source unique (section 4.2 / 18).
  static double quantiteTotaleDepuisLots(Iterable<({double kgVracRestant, double nbCartonsRestant, double formatPackKg})> lots) {
    var total = 0.0;
    for (final lot in lots) {
      total += quantiteRestanteLot(
        kgVracRestant: lot.kgVracRestant,
        nbCartonsRestant: lot.nbCartonsRestant,
        formatPackKg: lot.formatPackKg,
      );
    }
    return total;
  }

  /// quantiteRestante = kgVracRestant + nbCartonsRestant * formatPackKg
  static double quantiteRestanteLot({
    required double kgVracRestant,
    required double nbCartonsRestant,
    required double formatPackKg,
  }) =>
      kgVracRestant + nbCartonsRestant * formatPackKg;

  /// Valeur d'une perte, figée au CUMP du moment (section 9).
  ///
  ///     valeurPerte = quantitePerdueKg * cumpAuMomentDeLaPerte
  static double valeurPerte({required double quantitePerdueKg, required double cumpMoment}) {
    if (quantitePerdueKg < 0) {
      throw ArgumentError('La quantité perdue ne peut pas être négative');
    }
    return quantitePerdueKg * cumpMoment;
  }

  /// Coût total de sortie d'une vente = quantité réellement sortie du
  /// stock (kg) x CUMP figé au moment de la vente. Ne dépend jamais du
  /// conditionnement commercial (carton, demi-carton...).
  static double coutTotalSortie({required double quantiteStockKg, required double cumpUnitaireVente}) =>
      quantiteStockKg * cumpUnitaireVente;

  /// Marge brute d'une ligne de vente (section 5, 8).
  ///
  ///     margeBrute = CA_HT_net_de_remise - coutTotalSortie
  static double margeBruteLigne({
    required double caHtNetRemise,
    required double coutTotalSortie,
  }) =>
      caHtNetRemise - coutTotalSortie;

  /// Résultat net de la période (section 7) :
  ///
  ///     Résultat net = margeBrute - pertesValorisees - dépensesExploitation
  /// où margeBrute = CA_HT - CRMV.
  ///
  /// Les achats de marchandises ne sont volontairement PAS soustraits ici :
  /// ils sont déjà capturés dans le CRMV au moment de la vente. Les achats
  /// de la période doivent être présentés séparément, à titre informatif.
  static ResultatPeriode resultatPeriode({
    required double caHt,
    required double tvaCollectee,
    required double caTtc,
    required double crmv,
    required double pertesValorisees,
    required double depensesExploitation,
  }) =>
      ResultatPeriode(
        caHt: caHt,
        tvaCollectee: tvaCollectee,
        caTtc: caTtc,
        crmv: crmv,
        pertesValorisees: pertesValorisees,
        depensesExploitation: depensesExploitation,
      );

  /// Valeur du stock restant, au CUMP courant (section 7).
  static double valeurStock({required double quantiteRestanteKg, required double cumpActuel}) =>
      quantiteRestanteKg * cumpActuel;
}
