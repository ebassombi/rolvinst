import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'diagnostic_erp_repository.dart';

const String palierGros = 'gros';
const String palierDemiPack = 'demi_pack';
const String palierDetail = 'detail';
const Set<String> paliersVente = {palierGros, palierDemiPack, palierDetail};

double _r2(double value) => (value * 100).roundToDouble() / 100;
bool _estEntier(double value) => (value - value.roundToDouble()).abs() < .000001;
int _fcfa(double? value) => (value ?? 0).round();

/// Résultat d'une consommation FIFO de plusieurs lots.
class CoutFifo {
  final double quantite;
  final double coutTotal;
  final double coutMoyenReel;

  const CoutFifo({
    required this.quantite,
    required this.coutTotal,
    required this.coutMoyenReel,
  });
}

/// Un format de carton réellement vendable pour un produit, avec son prix
/// (celui du lot FEFO le plus ancien de ce format) et le nombre de cartons
/// disponibles dans ce format précis.
class FormatCartonDisponible {
  final double formatKg;
  final double prixVenteCarton;
  final double cartonsDisponibles;
  const FormatCartonDisponible({required this.formatKg, required this.prixVenteCarton, required this.cartonsDisponibles});
}

/// Format de demi-carton vendable, dérivé des lots actifs.
class FormatDemiCartonDisponible {
  final double formatKg;
  final double poidsDemiPackKg;
  final double prixVenteDemiPack;
  final double demiPacksDisponibles;

  const FormatDemiCartonDisponible({
    required this.formatKg,
    required this.poidsDemiPackKg,
    required this.prixVenteDemiPack,
    required this.demiPacksDisponibles,
  });
}

class LigneConsommationLot {
  final int lotId;
  final double quantiteKg;
  final double nbCartons;
  final double coutUnitaire;
  final double prixVenteUnitaire;
  final String palier;
  final String codeLot;
  final double? formatPackKg;

  const LigneConsommationLot({
    required this.lotId,
    required this.quantiteKg,
    required this.nbCartons,
    required this.coutUnitaire,
    required this.prixVenteUnitaire,
    required this.palier,
    required this.codeLot,
    this.formatPackKg,
  });
}

class EtatStockLots {
  final double nbCartonsTotal;
  final double kgVracTotal;
  final int lotsActifs;

  const EtatStockLots({
    required this.nbCartonsTotal,
    required this.kgVracTotal,
    required this.lotsActifs,
  });
}

class DevisLotLigne {
  final int lotId;
  final String codeLot;
  final double quantite;
  final double nbCartons;
  final double prixUnitaire;
  final String palier;
  final double? formatPackKg;
  const DevisLotLigne({required this.lotId, required this.codeLot, required this.quantite, required this.nbCartons, required this.prixUnitaire, required this.palier, this.formatPackKg});
  double get total => (palier == palierGros || palier == palierDemiPack ? nbCartons : quantite) * prixUnitaire;
}

class DevisLots {
  final List<DevisLotLigne> lignes;
  final double total;
  final double prixMoyen;
  final double cartonsAOuvrir;
  const DevisLots({required this.lignes, required this.total, required this.prixMoyen, required this.cartonsAOuvrir});
  bool get multiLots => lignes.length > 1;
}

String cleGroupeLot({required int produitId, required double? formatPackKg, required double prixAchatCarton, required double? prixVenteCarton, required double? prixVenteKg, DateTime? datePeremption}) {
  final exp = datePeremption == null ? 'sans-date' : DateTime(datePeremption.year, datePeremption.month, datePeremption.day).millisecondsSinceEpoch.toString();
  return [produitId, ((formatPackKg ?? 0) * 100).round(), _fcfa(prixAchatCarton), _fcfa(prixVenteCarton), _fcfa(prixVenteKg), exp].join('|');
}

/// Repository des lots de stock, consommés du plus ancien au plus récent.
class LotRepository {
  final AppDatabase _db;
  LotRepository(this._db);

  static List<OrderingTerm Function($LotsStockTable)> get fefoOrdering => [
        (lot) => OrderingTerm(expression: lot.datePeremption.isNull(), mode: OrderingMode.asc),
        (lot) => OrderingTerm.asc(lot.datePeremption),
        (lot) => OrderingTerm.asc(lot.dateEntree),
        (lot) => OrderingTerm.asc(lot.id),
      ];

  Future<void> synchroniserProduit(int produitId) => DiagnosticErpRepository(_db).synchroniserProduit(produitId);

  Future<int> creerReception({required int produitId, int? bonAchatId, int? fournisseurId, required String reference, required double nbCartons, required double formatPackKg, required double prixAchatCarton, required double prixVenteCarton, required double prixVenteKg, double kgVracInitial = 0, double fraisAnnexes = 0, double? prixDemiPack, DateTime? datePeremption}) async {
    if (nbCartons < 0 || kgVracInitial < 0 || formatPackKg <= 0) {
      throw const AppException('lot.quantite', 'Quantité ou format invalide.');
    }
    if (!_estEntier(nbCartons)) {
      throw const AppException(
        'lot.cartons_entiers',
        'Le nombre de cartons reçus doit être un nombre entier.',
      );
    }
    if (prixAchatCarton <= 0) {
      throw const AppException(
        'lot.prix_achat_absent',
        'Le prix d’achat du carton doit être positif.',
      );
    }
    if (nbCartons > 0 && prixVenteCarton <= 0) {
      throw const AppException(
        'lot.prix_carton_absent',
        'Prix de vente carton manquant dans le lot.',
      );
    }
    if (prixVenteKg <= 0) {
      throw const AppException(
        'lot.prix_detail_absent',
        'Prix de vente au kilogramme manquant dans le lot.',
      );
    }
    final quantite = _r2(nbCartons * formatPackKg + kgVracInitial);
    if (quantite <= 0) {
      throw const AppException(
        'lot.reception_vide',
        'La réception doit contenir au moins un carton ou du vrac.',
      );
    }
    final prixAchatKg = prixAchatCarton / formatPackKg;
    final coutAchatTotal = nbCartons * prixAchatCarton + kgVracInitial * prixAchatKg;
    final cle = cleGroupeLot(produitId: produitId, formatPackKg: formatPackKg, prixAchatCarton: prixAchatCarton, prixVenteCarton: prixVenteCarton, prixVenteKg: prixVenteKg, datePeremption: datePeremption);
    final id = await _db.into(_db.lotsStock).insert(LotsStockCompanion(
      produitId: Value(produitId), bonAchatId: Value(bonAchatId), fournisseurId: Value(fournisseurId), reference: Value(reference), quantiteInitiale: Value(quantite), quantiteRestante: Value(quantite), prixUnitaire: Value(prixAchatKg), prixAchatCarton: Value(prixAchatCarton), coutReelUnitaire: Value((coutAchatTotal + fraisAnnexes) / (quantite == 0 ? 1 : quantite)), formatPackKg: Value(formatPackKg), nbCartonsInitial: Value(nbCartons), nbCartonsRestant: Value(nbCartons), kgVracRestant: Value(kgVracInitial), fraisAnnexes: Value(fraisAnnexes), prixGrosPack: Value(prixVenteCarton), poidsDemiPackKg: Value(formatPackKg / 2), prixDemiPack: Value(prixDemiPack), prixDetailKg: Value(prixVenteKg), datePeremption: Value(datePeremption), cleLot: Value(cle),
    ));
    await synchroniserProduit(produitId);
    return id;
  }


  /// Observe tous les lots encore disponibles pour le tableau de bord stock.
  Stream<List<LotsStockData>> watchTousLotsActifs() =>
      (_db.select(_db.lotsStock)
            ..where((lot) => lot.quantiteRestante.isBiggerThanValue(0) & lot.statut.equals('actif'))
            ..orderBy(fefoOrdering))
          .watch();

  /// Observe les lots encore disponibles d'un produit.
  Stream<List<LotsStockData>> watchLotsActifs(int produitId) =>
      (_db.select(_db.lotsStock)
            ..where((lot) => lot.produitId.equals(produitId) & lot.quantiteRestante.isBiggerThanValue(0) & lot.statut.equals('actif'))
            ..orderBy(fefoOrdering))
          .watch();

  /// Quantité totale réelle disponible pour un produit, calculée depuis les
  /// compartiments de chaque lot ACTIF (kgVracRestant + nbCartonsRestant *
  /// formatPackKg). Source unique pour le calcul du CUMP (section 4.2/18):
  /// ne jamais utiliser `produit.stockKg + produit.stockCartons *
  /// produit.poidsParCarton` pour cet usage, plusieurs lots pouvant avoir
  /// des formats différents.
  Future<double> quantiteActiveKg(int produitId) async {
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) => lot.produitId.equals(produitId) & lot.statut.equals('actif')))
        .get();
    return lots.fold<double>(
      0,
      (s, lot) => s + (lot.kgVracRestant ?? 0) + (lot.nbCartonsRestant ?? 0) * (lot.formatPackKg ?? 0),
    );
  }

  Future<EtatStockLots> etatStock(int produitId) async {
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) => lot.produitId.equals(produitId) & lot.quantiteRestante.isBiggerThanValue(0) & lot.statut.equals('actif')))
        .get();
    return EtatStockLots(
      nbCartonsTotal: lots.fold(0, (s, lot) => s + (lot.nbCartonsRestant ?? 0)),
      kgVracTotal: lots.fold(0, (s, lot) => s + (lot.kgVracRestant ?? lot.quantiteRestante)),
      lotsActifs: lots.length,
    );
  }

  Future<double> prixReferencePourPalier(Produit produit, String palier) async {
    if (!paliersVente.contains(palier)) {
      throw AppException('lot.palier_invalide', 'Palier invalide: $palier');
    }
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) => lot.produitId.equals(produit.id) & lot.quantiteRestante.isBiggerThanValue(0) & lot.statut.equals('actif'))
          ..orderBy(fefoOrdering))
        .get();
    for (final lot in lots) {
      if (palier == palierGros && (lot.nbCartonsRestant ?? 0) > 0) {
        return lot.prixGrosPack ?? (throw const AppException('lot.prix_carton_absent', 'Prix de vente carton manquant dans le lot.'));
      }
      if (palier == palierDemiPack && ((lot.kgVracRestant ?? 0) > 0 || (lot.nbCartonsRestant ?? 0) > 0)) {
        final poidsDemi = lot.poidsDemiPackKg ?? ((lot.formatPackKg ?? 0) / 2);
        final prix = lot.prixDemiPack ?? ((lot.prixDetailKg ?? 0) * poidsDemi);
        if (prix > 0) return prix;
        throw const AppException('lot.prix_demi_absent', 'Prix de vente demi-carton manquant dans le lot.');
      }
      if (palier == palierDetail &&
          ((lot.kgVracRestant ?? 0) > 0 ||
              (lot.nbCartonsRestant ?? 0) > 0)) {
        return lot.prixDetailKg ??
            (throw const AppException(
              'lot.prix_detail_absent',
              'Prix de vente au kilogramme manquant dans le lot.',
            ));
      }
    }
    throw const AppException('lot.aucun_lot', 'Aucun lot disponible pour ce produit.');
  }

  Future<void> ouvrirCartons({
    required int lotId,
    required double nbCartons,
    double? poidsNetReelKg,
    String? utilisateur,
  }) async {
    if (nbCartons <= 0 || !_estEntier(nbCartons)) {
      throw const AppException(
        'lot.quantite',
        'Le nombre de cartons à ouvrir doit être un entier positif.',
      );
    }
    await _db.transaction(() async {
      final lot = await (_db.select(_db.lotsStock)..where((row) => row.id.equals(lotId))).getSingleOrNull();
      if (lot == null) throw const AppException('lot.absent', 'Lot introuvable');
      final format = lot.formatPackKg;
      if (format == null || format <= 0) {
        throw const AppException('lot.format_absent', 'Ce lot ne contient pas de cartons scellés');
      }
      final cartonsRestants = lot.nbCartonsRestant ?? 0;
      if (cartonsRestants + .000001 < nbCartons) {
        throw AppException('lot.cartons_insuffisants', 'Cartons insuffisants: demandé $nbCartons, disponible $cartonsRestants');
      }
      final poidsTheorique = nbCartons * format;
      final poidsNet = poidsNetReelKg ?? poidsTheorique;
      if (poidsNet <= 0 || poidsNet - poidsTheorique > .000001) {
        throw const AppException('lot.poids_net_invalide', 'Le poids net doit être positif et inférieur au poids théorique');
      }
      final perte = _r2(poidsTheorique - poidsNet);
      final cout = lot.coutReelUnitaire ?? lot.prixUnitaire;
      final nouvelleQuantite = _r2(lot.quantiteRestante - perte);
      if (nouvelleQuantite < -0.000001) {
        throw const AppException('lot.stock_negatif', 'Ouverture impossible: stock négatif');
      }
      await (_db.update(_db.lotsStock)..where((row) => row.id.equals(lot.id))).write(
        LotsStockCompanion(
          nbCartonsRestant: Value(_r2(cartonsRestants - nbCartons)),
          kgVracRestant: Value(_r2((lot.kgVracRestant ?? 0) + poidsNet)),
          quantiteRestante: Value(nouvelleQuantite < 0 ? 0 : nouvelleQuantite),
          quantitePerdue: Value(_r2(lot.quantitePerdue + perte)),
        ),
      );
      await _db.into(_db.transfertsDetail).insert(TransfertsDetailCompanion(
            lotId: Value(lot.id),
            produitId: Value(lot.produitId),
            formatSourceKg: Value(format),
            nbCartons: Value(nbCartons),
            quantiteDetailKg: Value(_r2(poidsNet)),
            pertesDecoupeKg: Value(perte),
            coutUnitaireHistorique: Value(cout),
            coutTotalHistorique: Value(_r2(cout * poidsNet)),
            referenceDocument: Value('OUV-LOT-${lot.id}'),
          ));
      if (perte > 0) {
        final produit = await (_db.select(_db.produits)..where((p) => p.id.equals(lot.produitId))).getSingleOrNull();
        await _db.into(_db.pertes).insert(PertesCompanion(
              produitId: Value(lot.produitId),
              produitNom: Value(produit?.nom ?? 'Produit #${lot.produitId}'),
              quantite: Value(perte),
              valeur: Value(_r2(perte * cout)),
              motif: const Value('decoupe_ouverture'),
              note: Value('Déperdition ouverture lot ${lot.id}'),
            ));
      }
      await _db.into(_db.journalActions).insert(JournalActionsCompanion(
            module: const Value('stock'),
            action: const Value('ouverture_carton'),
            entite: const Value('lots_stock'),
            entiteId: Value('${lot.id}'),
            detailsJson: Value('{"nbCartons":$nbCartons,"poidsNet":$poidsNet,"perte":$perte}'),
            utilisateur: Value(utilisateur),
          ));
    });
    final lotApres = await (_db.select(_db.lotsStock)..where((row) => row.id.equals(lotId))).getSingleOrNull();
    if (lotApres != null) await synchroniserProduit(lotApres.produitId);
  }

  Future<void> ouvrirCartonsProduit({required int produitId, required double nbCartons, String? utilisateur}) async {
    var restant = nbCartons;
    final lots = await (_db.select(_db.lotsStock)..where((lot) => lot.produitId.equals(produitId) & lot.nbCartonsRestant.isBiggerThanValue(0) & lot.statut.equals('actif'))..orderBy(fefoOrdering)).get();
    final disponible = lots.fold<double>(0, (s, l) => s + (l.nbCartonsRestant ?? 0));
    if (disponible + .000001 < nbCartons) throw AppException('lot.cartons_insuffisants', 'Cartons insuffisants: demandé $nbCartons, disponible $disponible');
    for (final lot in lots) {
      if (restant <= 0) break;
      final pris = restant < (lot.nbCartonsRestant ?? 0) ? restant : (lot.nbCartonsRestant ?? 0);
      await ouvrirCartons(lotId: lot.id, nbCartons: pris, utilisateur: utilisateur);
      restant -= pris;
    }
    await synchroniserProduit(produitId);
  }

  /// Formats de carton réellement disponibles à la vente pour un produit,
  /// reconstruits depuis les lots actifs (jamais depuis un unique champ
  /// `poidsParCarton` sur le produit). Chaque produit peut avoir reçu des
  /// approvisionnements en cartons de formats différents (ex: 10kg puis
  /// 15kg) : il ne faut jamais les mélanger dans une même vente (section
  /// « mécanisme carton »).
  Future<List<FormatCartonDisponible>> formatsDisponibles(int produitId) async {
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) => lot.produitId.equals(produitId) & lot.nbCartonsRestant.isBiggerThanValue(0) & lot.statut.equals('actif'))
          ..orderBy(fefoOrdering))
        .get();
    final parFormat = <double, List<LotsStockData>>{};
    for (final lot in lots) {
      final format = lot.formatPackKg;
      if (format == null || format <= 0) continue;
      parFormat.putIfAbsent(format, () => []).add(lot);
    }
    return parFormat.entries.map((e) {
      final lotsDuFormat = e.value;
      // Prix de vente carton = celui du lot le plus ancien de ce format
      // (FEFO) : c'est lui qui sera réellement consommé en premier.
      final prix = lotsDuFormat.first.prixGrosPack ?? 0;
      final cartonsDisponibles = lotsDuFormat.fold<double>(0, (s, l) => s + (l.nbCartonsRestant ?? 0));
      return FormatCartonDisponible(formatKg: e.key, prixVenteCarton: prix, cartonsDisponibles: cartonsDisponibles);
    }).toList()
      ..sort((a, b) => a.formatKg.compareTo(b.formatKg));
  }


  /// Formats de demi-carton disponibles. La quantité commerciale est un
  /// nombre de demi-cartons, jamais un nombre de kilogrammes.
  Future<List<FormatDemiCartonDisponible>> formatsDemiCartonDisponibles(int produitId) async {
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) => lot.produitId.equals(produitId) & lot.quantiteRestante.isBiggerThanValue(0) & lot.statut.equals('actif'))
          ..orderBy(fefoOrdering))
        .get();
    final parFormat = <double, List<LotsStockData>>{};
    for (final lot in lots) {
      final format = lot.formatPackKg;
      if (format == null || format <= 0) continue;
      parFormat.putIfAbsent(format, () => []).add(lot);
    }
    final resultats = <FormatDemiCartonDisponible>[];
    for (final entry in parFormat.entries) {
      final format = entry.key;
      final poidsDemi = format / 2;
      if (poidsDemi <= 0) continue;
      final lotsDuFormat = entry.value;
      final kgDisponibles = lotsDuFormat.fold<double>(
        0,
        (s, lot) => s + (lot.kgVracRestant ?? 0) + (lot.nbCartonsRestant ?? 0) * format,
      );
      final premier = lotsDuFormat.first;
      final prix = premier.prixDemiPack ?? ((premier.prixDetailKg ?? 0) * poidsDemi);
      if (prix <= 0 || kgDisponibles + .000001 < poidsDemi) continue;
      resultats.add(FormatDemiCartonDisponible(
        formatKg: format,
        poidsDemiPackKg: poidsDemi,
        prixVenteDemiPack: prix,
        demiPacksDisponibles: kgDisponibles / poidsDemi,
      ));
    }
    resultats.sort((a, b) => a.formatKg.compareTo(b.formatKg));
    return resultats;
  }

  /// Consomme des demi-cartons en unités commerciales. Le stock est toujours
  /// débité en kilogrammes selon le format choisi.
  Future<List<LigneConsommationLot>> consommerDemiPackFIFO({
    required int produitId,
    required double nbDemiPacks,
    required double formatPackKg,
    int? venteId,
  }) async {
    if (nbDemiPacks <= 0 ||
        !_estEntier(nbDemiPacks) ||
        formatPackKg <= 0) {
      throw const AppException(
        'lot.quantite',
        'Le nombre de demi-cartons doit être un entier positif.',
      );
    }
    final poidsDemi = formatPackKg / 2;
    final quantiteKgDemandee = nbDemiPacks * poidsDemi;
    var lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) &
              lot.quantiteRestante.isBiggerThanValue(0) &
              lot.statut.equals('actif') &
              lot.formatPackKg.equals(formatPackKg))
          ..orderBy(fefoOrdering))
        .get();
    final disponibleKg = lots.fold<double>(
      0,
      (s, lot) => s + (lot.kgVracRestant ?? 0) + (lot.nbCartonsRestant ?? 0) * formatPackKg,
    );
    if (disponibleKg + .000001 < quantiteKgDemandee) {
      throw AppException(
        'lot.demi_insuffisant',
        'Demi-cartons insuffisants: demandé ${nbDemiPacks.toStringAsFixed(0)}, disponible ${(disponibleKg / poidsDemi).floor()}',
      );
    }

    var restantKg = quantiteKgDemandee;
    final sorties = <LigneConsommationLot>[];
    for (final original in lots) {
      if (restantKg <= .000001) break;
      var lot = original;
      var vrac = lot.kgVracRestant ?? 0;
      if (vrac + .000001 < restantKg && (lot.nbCartonsRestant ?? 0) > 0) {
        final manque = restantKg - vrac;
        final aOuvrir = (manque / formatPackKg)
            .ceilToDouble()
            .clamp(0.0, lot.nbCartonsRestant ?? 0.0)
            .toDouble();
        if (aOuvrir > 0) {
          await ouvrirCartons(lotId: lot.id, nbCartons: aOuvrir);
          lot = await (_db.select(_db.lotsStock)..where((row) => row.id.equals(lot.id))).getSingle();
          vrac = lot.kgVracRestant ?? 0;
        }
      }
      if (vrac <= 0) continue;
      final prisKg = restantKg < vrac ? restantKg : vrac;
      final cout = lot.coutReelUnitaire ?? lot.prixUnitaire;
      final prix = lot.prixDemiPack ?? ((lot.prixDetailKg ?? 0) * poidsDemi);
      if (prix <= 0) {
        throw const AppException('lot.prix_demi_absent', 'Prix demi-carton manquant dans le lot.');
      }
      final nouvelleQte = _r2(lot.quantiteRestante - prisKg);
      await (_db.update(_db.lotsStock)..where((row) => row.id.equals(lot.id))).write(
        LotsStockCompanion(
          kgVracRestant: Value(_r2(vrac - prisKg)),
          quantiteRestante: Value(nouvelleQte < 0 ? 0 : nouvelleQte),
          quantiteVendue: Value(_r2(lot.quantiteVendue + prisKg)),
          statut: Value(nouvelleQte <= .000001 ? 'epuise' : lot.statut),
        ),
      );
      await _insertConsommation(lot.id, venteId, prisKg, cout, palierDemiPack, prix);
      sorties.add(LigneConsommationLot(
        lotId: lot.id,
        quantiteKg: _r2(prisKg),
        nbCartons: prisKg / poidsDemi,
        coutUnitaire: cout,
        prixVenteUnitaire: prix,
        palier: palierDemiPack,
        codeLot: lot.reference,
        formatPackKg: formatPackKg,
      ));
      restantKg -= prisKg;
    }
    await synchroniserProduit(produitId);
    return sorties;
  }

  Future<List<LigneConsommationLot>> consommerGrosFIFO({
    required int produitId,
    required double nbCartons,
    required double formatPackKg,
    int? venteId,
  }) async {
    if (nbCartons <= 0 || !_estEntier(nbCartons)) {
      throw const AppException(
        'lot.quantite',
        'Le nombre de cartons doit être un entier positif.',
      );
    }
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) &
              lot.nbCartonsRestant.isBiggerThanValue(0) &
              lot.statut.equals('actif') &
              lot.formatPackKg.equals(formatPackKg))
          ..orderBy(fefoOrdering))
        .get();
    final disponible = lots.fold<double>(0, (s, lot) => s + (lot.nbCartonsRestant ?? 0));
    if (disponible + .000001 < nbCartons) {
      throw AppException(
        'lot.gros_insuffisant',
        'Cartons de ${formatPackKg.toStringAsFixed(formatPackKg.truncateToDouble() == formatPackKg ? 0 : 1)}kg insuffisants: demandé $nbCartons, disponible $disponible',
      );
    }
    var restant = nbCartons;
    final sorties = <LigneConsommationLot>[];
    for (final lot in lots) {
      if (restant <= 0) break;
      final format = lot.formatPackKg;
      if (format == null || format <= 0) continue;
      final pris = restant < (lot.nbCartonsRestant ?? 0) ? restant : (lot.nbCartonsRestant ?? 0);
      final quantiteKg = _r2(pris * format);
      final cout = lot.coutReelUnitaire ?? lot.prixUnitaire;
      final prix = lot.prixGrosPack ?? (throw const AppException('lot.prix_carton_absent', 'Prix de vente carton manquant dans le lot.'));
      final nouvelleQte = _r2(lot.quantiteRestante - quantiteKg);
      if (nouvelleQte < -0.000001) throw const AppException('lot.stock_negatif', 'Stock négatif interdit');
      await (_db.update(_db.lotsStock)..where((row) => row.id.equals(lot.id))).write(LotsStockCompanion(
            nbCartonsRestant: Value(_r2((lot.nbCartonsRestant ?? 0) - pris)),
            quantiteRestante: Value(nouvelleQte < 0 ? 0 : nouvelleQte),
            quantiteVendue: Value(_r2(lot.quantiteVendue + quantiteKg)),
            statut: Value(nouvelleQte <= .000001 ? 'epuise' : lot.statut),
          ));
      await _insertConsommation(lot.id, venteId, quantiteKg, cout, palierGros, prix);
      sorties.add(LigneConsommationLot(lotId: lot.id, quantiteKg: quantiteKg, nbCartons: pris, coutUnitaire: cout, prixVenteUnitaire: prix, palier: palierGros, codeLot: lot.reference, formatPackKg: format));
      restant -= pris;
    }
    await synchroniserProduit(produitId);
    return sorties;
  }

  Future<List<LigneConsommationLot>> consommerDetailFIFO({
    required int produitId,
    required double quantiteKg,
    required String palier,
    int? venteId,
  }) async {
    if (palier != palierDetail) throw AppException('lot.palier_invalide', 'Palier invalide pour une vente au kg: $palier');
    if (quantiteKg <= 0) throw const AppException('lot.quantite', 'La quantité doit être positive');
    var lots = await (_db.select(_db.lotsStock)
          ..where((lot) => lot.produitId.equals(produitId) & lot.kgVracRestant.isBiggerThanValue(0) & lot.statut.equals('actif'))
          ..orderBy(fefoOrdering))
        .get();
    var vracDisponible = lots.fold<double>(0, (s, lot) => s + (lot.kgVracRestant ?? 0));
    if (vracDisponible + .000001 < quantiteKg) {
      final etat = await etatStock(produitId);
      if (etat.nbCartonsTotal > 0) {
        final manque = quantiteKg - vracDisponible;
        final lotsCartons = await (_db.select(_db.lotsStock)..where((lot) => lot.produitId.equals(produitId) & lot.nbCartonsRestant.isBiggerThanValue(0) & lot.statut.equals('actif'))..orderBy(fefoOrdering)).get();
        var resteManque = manque;
        for (final lot in lotsCartons) {
          if (resteManque <= 0) break;
          final format = lot.formatPackKg ?? 0.0;
          if (format <= 0) continue;
          final nb = (resteManque / format).ceilToDouble().clamp(0.0, lot.nbCartonsRestant ?? 0.0).toDouble();
          if (nb <= 0) continue;
          await ouvrirCartons(lotId: lot.id, nbCartons: nb);
          resteManque -= nb * format;
        }
        lots = await (_db.select(_db.lotsStock)..where((lot) => lot.produitId.equals(produitId) & lot.kgVracRestant.isBiggerThanValue(0) & lot.statut.equals('actif'))..orderBy(fefoOrdering)).get();
        vracDisponible = lots.fold<double>(0, (s, lot) => s + (lot.kgVracRestant ?? 0));
      }
      if (vracDisponible + .000001 < quantiteKg) {
        throw AppException('lot.stock_insuffisant', 'Stock détail insuffisant: demandé $quantiteKg, disponible $vracDisponible');
      }
    }
    var restant = quantiteKg;
    final sorties = <LigneConsommationLot>[];
    for (final lot in lots) {
      if (restant <= 0) break;
      final dispo = lot.kgVracRestant ?? 0;
      final pris = restant < dispo ? restant : dispo;
      final cout = lot.coutReelUnitaire ?? lot.prixUnitaire;
      final prix = lot.prixDetailKg ?? (throw const AppException('lot.prix_detail_absent', 'Prix de vente au kilogramme manquant dans le lot.'));
      final nouvelleQte = _r2(lot.quantiteRestante - pris);
      if (nouvelleQte < -0.000001) throw const AppException('lot.stock_negatif', 'Stock négatif interdit');
      await (_db.update(_db.lotsStock)..where((row) => row.id.equals(lot.id))).write(LotsStockCompanion(
            kgVracRestant: Value(_r2(dispo - pris)),
            quantiteRestante: Value(nouvelleQte < 0 ? 0 : nouvelleQte),
            quantiteVendue: Value(_r2(lot.quantiteVendue + pris)),
            statut: Value(nouvelleQte <= .000001 ? 'epuise' : lot.statut),
          ));
      await _insertConsommation(lot.id, venteId, pris, cout, palier, prix);
      sorties.add(LigneConsommationLot(lotId: lot.id, quantiteKg: _r2(pris), nbCartons: 0, coutUnitaire: cout, prixVenteUnitaire: prix, palier: palier, codeLot: lot.reference, formatPackKg: lot.formatPackKg));
      restant -= pris;
    }
    await synchroniserProduit(produitId);
    return sorties;
  }

  Future<DevisLots> simulerVente({required int produitId, required double quantite, required String palier, double? formatPackKg, bool autoOpenCartons = true}) async {
    if (quantite <= 0) throw const AppException('lot.quantite', 'La quantité doit être positive');
    final lignes = <DevisLotLigne>[];
    var restant = quantite;
    var cartonsAOuvrir = 0.0;
    final lots = await (_db.select(_db.lotsStock)..where((lot) => lot.produitId.equals(produitId) & lot.quantiteRestante.isBiggerThanValue(0) & lot.statut.equals('actif'))..orderBy(fefoOrdering)).get();
    if (palier == palierGros) {
      if (formatPackKg == null || formatPackKg <= 0) {
        throw const AppException(
          'lot.format_absent',
          'Format de carton requis pour la vente en gros.',
        );
      }
      for (final lot in lots.where(
        (lot) => ((lot.formatPackKg ?? 0) - formatPackKg).abs() < .000001,
      )) {
        if (restant <= 0) break;
        final dispo = lot.nbCartonsRestant ?? 0;
        if (dispo <= 0) continue;
        final pris = restant < dispo ? restant : dispo;
        final prix = lot.prixGrosPack ?? (throw const AppException('lot.prix_carton_absent', 'Prix de vente carton manquant dans le lot.'));
        lignes.add(DevisLotLigne(lotId: lot.id, codeLot: lot.reference, quantite: _r2(pris * (lot.formatPackKg ?? 0)), nbCartons: pris, prixUnitaire: prix, palier: palierGros, formatPackKg: lot.formatPackKg));
        restant -= pris;
      }
    } else if (palier == palierDemiPack) {
      if (formatPackKg == null || formatPackKg <= 0) {
        throw const AppException('lot.format_absent', 'Format de demi-carton requis.');
      }
      final poidsDemi = formatPackKg / 2;
      for (final lot in lots.where((l) => (l.formatPackKg ?? 0) == formatPackKg)) {
        if (restant <= 0) break;
        final disponibleKg = (lot.kgVracRestant ?? 0) + (autoOpenCartons ? (lot.nbCartonsRestant ?? 0) * formatPackKg : 0);
        final dispoUnites = disponibleKg / poidsDemi;
        if (dispoUnites <= 0) continue;
        final prises = restant < dispoUnites ? restant : dispoUnites;
        final prix = lot.prixDemiPack ?? ((lot.prixDetailKg ?? 0) * poidsDemi);
        if (prix <= 0) throw const AppException('lot.prix_demi_absent', 'Prix demi-carton manquant.');
        lignes.add(DevisLotLigne(lotId: lot.id, codeLot: lot.reference, quantite: _r2(prises * poidsDemi), nbCartons: prises, prixUnitaire: prix, palier: palierDemiPack, formatPackKg: formatPackKg));
        restant -= prises;
      }
    } else {
      for (final lot in lots) {
        if (restant <= 0) break;
        var dispo = lot.kgVracRestant ?? 0;
        var cartonsVirtuels = 0.0;
        final format = lot.formatPackKg ?? 0.0;
        if (dispo < restant && autoOpenCartons && format > 0 && (lot.nbCartonsRestant ?? 0) > 0) {
          final besoin = restant - dispo;
          cartonsVirtuels = (besoin / format).ceilToDouble().clamp(0.0, lot.nbCartonsRestant ?? 0.0).toDouble();
          dispo += cartonsVirtuels * format;
          cartonsAOuvrir += cartonsVirtuels;
        }
        if (dispo <= 0) continue;
        final pris = restant < dispo ? restant : dispo;
        final prix = lot.prixDetailKg ?? (throw const AppException('lot.prix_detail_absent', 'Prix de vente au kilogramme manquant dans le lot.'));
        lignes.add(DevisLotLigne(lotId: lot.id, codeLot: lot.reference, quantite: _r2(pris), nbCartons: 0, prixUnitaire: prix, palier: palier, formatPackKg: lot.formatPackKg));
        restant -= pris;
      }
    }
    if (restant > .000001) throw const AppException('lot.stock_insuffisant', 'Stock insuffisant.');
    final total = lignes.fold<double>(0, (s, l) => s + l.total);
    return DevisLots(lignes: lignes, total: total, prixMoyen: quantite == 0 ? 0 : total / quantite, cartonsAOuvrir: cartonsAOuvrir);
  }

  Future<void> _insertConsommation(int lotId, int? venteId, double quantite, double cout, String palier, double prix) async {
    if (venteId == null) return;
    await _db.into(_db.consommationsLots).insert(ConsommationsLotsCompanion(
          lotId: Value(lotId),
          venteId: Value(venteId),
          quantite: Value(_r2(quantite)),
          coutUnitaire: Value(cout),
          coutTotal: Value(_r2(quantite * cout)),
          palier: Value(palier),
          prixVenteUnitaire: Value(prix),
        ));
  }

  /// Compatibilité: consomme le compartiment détail FIFO historique.
  Future<CoutFifo> consommerLotsFIFO({
    required int produitId,
    required double quantite,
    required double coutEstime,
    int? venteId,
  }) async {
    final lignes = await consommerDetailFIFO(produitId: produitId, quantiteKg: quantite, palier: palierDetail, venteId: venteId);
    final coutTotal = lignes.fold<double>(0, (s, l) => s + l.quantiteKg * l.coutUnitaire);
    return CoutFifo(quantite: quantite, coutTotal: coutTotal, coutMoyenReel: quantite == 0 ? coutEstime : coutTotal / quantite);
  }

  /// Retire des cartons fermés d'un format précis, en respectant FEFO.
  /// Aucun autre format n'est ouvert ou mélangé pendant l'opération.
  Future<void> enregistrerPerteCartonsFIFO({
    required int produitId,
    required double nbCartons,
    required double formatCartonKg,
  }) async {
    if (!_estEntier(nbCartons) || nbCartons <= 0 || formatCartonKg <= 0) {
      throw const AppException(
        'lot.perte_carton_invalide',
        'Le nombre de cartons et le format doivent être valides.',
      );
    }

    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) &
              lot.statut.equals('actif') &
              lot.nbCartonsRestant.isBiggerThanValue(0) &
              lot.formatPackKg.equals(formatCartonKg))
          ..orderBy(fefoOrdering))
        .get();
    final disponible = lots.fold<double>(
      0,
      (s, lot) => s + (lot.nbCartonsRestant ?? 0),
    );
    if (disponible + .000001 < nbCartons) {
      throw AppException(
        'lot.perte_cartons_insuffisants',
        'Cartons insuffisants pour le format ${formatCartonKg.toStringAsFixed(1)} kg : demandé ${nbCartons.toStringAsFixed(0)}, disponible ${disponible.toStringAsFixed(0)}.',
      );
    }

    var restant = nbCartons;
    for (final lot in lots) {
      if (restant <= .000001) break;
      final cartonsLot = lot.nbCartonsRestant ?? 0;
      final pris = restant < cartonsLot ? restant : cartonsLot;
      final kgPerdus = _r2(pris * formatCartonKg);
      final cartonsApres = _r2(cartonsLot - pris);
      final quantiteApres = _r2(lot.quantiteRestante - kgPerdus);
      await (_db.update(_db.lotsStock)..where((row) => row.id.equals(lot.id)))
          .write(
        LotsStockCompanion(
          nbCartonsRestant: Value(cartonsApres),
          quantiteRestante: Value(quantiteApres < 0 ? 0 : quantiteApres),
          quantitePerdue: Value(_r2(lot.quantitePerdue + kgPerdus)),
          statut: Value(quantiteApres <= .000001 ? 'epuise' : lot.statut),
        ),
      );
      restant -= pris;
    }
    if (restant > .000001) {
      throw StateError('La consommation de cartons perdus est incomplète.');
    }
    await synchroniserProduit(produitId);
  }

  /// Impute une perte aux lots FEFO sans la confondre avec une vente.
  ///
  /// Une perte exprimée en kilogrammes peut consommer du vrac et, si
  /// nécessaire, ouvrir des cartons. La quantité disponible est contrôlée
  /// avant toute mutation afin d'éviter une perte partiellement enregistrée.
  Future<void> enregistrerPerteFIFO({
    required int produitId,
    required double quantite,
    bool depuisVrac = true,
  }) async {
    if (quantite <= 0) {
      throw const AppException(
        'lot.perte_quantite',
        'La quantité perdue doit être positive.',
      );
    }
    var lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) &
              lot.quantiteRestante.isBiggerThanValue(0) &
              lot.statut.equals('actif'))
          ..orderBy(fefoOrdering))
        .get();
    final disponible = lots.fold<double>(
      0,
      (s, lot) =>
          s +
          (lot.kgVracRestant ?? 0) +
          (lot.nbCartonsRestant ?? 0) * (lot.formatPackKg ?? 0),
    );
    if (disponible + .000001 < quantite) {
      throw AppException(
        'lot.perte_stock_insuffisant',
        'Stock insuffisant pour la perte: demandé $quantite kg, disponible $disponible kg.',
      );
    }

    var restant = quantite;
    for (final original in lots) {
      if (restant <= .000001) break;
      var lot = original;
      var vrac = lot.kgVracRestant ?? 0;

      if (vrac + .000001 < restant && (lot.nbCartonsRestant ?? 0) > 0) {
        final format = lot.formatPackKg ?? 0;
        if (format > 0) {
          final besoin = restant - vrac;
          final aOuvrir = (besoin / format)
              .ceilToDouble()
              .clamp(0.0, lot.nbCartonsRestant ?? 0.0)
              .toDouble();
          if (aOuvrir > 0) {
            await ouvrirCartons(lotId: lot.id, nbCartons: aOuvrir);
            lot = await (_db.select(_db.lotsStock)
                  ..where((row) => row.id.equals(lot.id)))
                .getSingle();
            vrac = lot.kgVracRestant ?? 0;
          }
        }
      }

      if (vrac <= 0) continue;
      final preleve = restant < vrac ? restant : vrac;
      final nouvelleQuantite = _r2(lot.quantiteRestante - preleve);
      await (_db.update(_db.lotsStock)..where((row) => row.id.equals(lot.id)))
          .write(
        LotsStockCompanion(
          kgVracRestant: Value(_r2(vrac - preleve)),
          quantiteRestante: Value(nouvelleQuantite < 0 ? 0 : nouvelleQuantite),
          quantitePerdue: Value(_r2(lot.quantitePerdue + preleve)),
          statut: Value(nouvelleQuantite <= .000001 ? 'epuise' : lot.statut),
        ),
      );
      restant -= preleve;
    }
    if (restant > .000001) {
      throw StateError('La consommation de perte est incomplète ($restant kg).');
    }
    await synchroniserProduit(produitId);
  }
}

final lotRepositoryProvider = Provider<LotRepository>(
  (ref) => LotRepository(ref.watch(databaseProvider)),
);
