import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/exceptions/app_exception.dart';
import '../../../data/database/database.dart';
import '../../../data/repositories/facture_repository.dart';
import '../../../data/repositories/lot_repository.dart';

enum ModeVente { kg, demiCarton, carton }

extension ModeVenteX on ModeVente {
  String get palier => switch (this) {
        ModeVente.carton => palierGros,
        ModeVente.demiCarton => palierDemiPack,
        ModeVente.kg => palierDetail,
      };

  String get label => switch (this) {
        ModeVente.carton => 'Au carton (Gros)',
        ModeVente.demiCarton => 'Demi-carton',
        ModeVente.kg => 'Au kg (Coupe)',
      };
}

class LignePanier {
  final int produitId;
  final String nom;
  final double quantite;
  final double prixUnitaire;
  final double prixAchat;
  final ModeVente modeVente;
  final double poidsParCarton;
  final double? formatPackKg;

  const LignePanier({
    required this.produitId,
    required this.nom,
    required this.quantite,
    required this.prixUnitaire,
    this.prixAchat = 0,
    this.modeVente = ModeVente.kg,
    this.poidsParCarton = 1,
    this.formatPackKg,
  });

  String get palier => modeVente.palier;
  double get total => quantite * prixUnitaire;
  double get formatEffectif => formatPackKg ?? poidsParCarton;

  /// Quantité physique réellement sortie du stock.
  double get quantiteStockKg => switch (modeVente) {
        ModeVente.carton => quantite * formatEffectif,
        ModeVente.demiCarton => quantite * (formatEffectif / 2),
        ModeVente.kg => quantite,
      };

  double get benefice => total - (quantiteStockKg * prixAchat);

  LignePanier copyWith({
    double? quantite,
    double? prixUnitaire,
    double? prixAchat,
    ModeVente? modeVente,
  }) =>
      LignePanier(
        produitId: produitId,
        nom: nom,
        quantite: quantite ?? this.quantite,
        prixUnitaire: prixUnitaire ?? this.prixUnitaire,
        prixAchat: prixAchat ?? this.prixAchat,
        modeVente: modeVente ?? this.modeVente,
        poidsParCarton: poidsParCarton,
        formatPackKg: formatPackKg,
      );
}

class VentesState {
  final Map<String, LignePanier> panier;
  final int? clientId;
  final String client;
  final bool credit;
  final String modePaiement;
  final double remise;
  final double tva;
  final String numeroProvisoire;

  const VentesState({
    required this.panier,
    required this.clientId,
    required this.client,
    required this.credit,
    required this.modePaiement,
    required this.remise,
    required this.tva,
    required this.numeroProvisoire,
  });

  factory VentesState.empty() => VentesState(
        panier: const {},
        clientId: null,
        client: 'Client comptoir',
        credit: false,
        modePaiement: 'especes',
        remise: 0,
        tva: 0,
        numeroProvisoire: _nouveauNumeroProvisoire(),
      );

  double get sousTotal => panier.values.fold(0, (s, l) => s + l.total);
  double get remiseMontant => sousTotal * remise / 100;
  double get baseTaxable => sousTotal - remiseMontant;
  double get tvaMontant => baseTaxable * tva / 100;
  double get total => baseTaxable + tvaMontant;
  int get articlesCount => panier.length;

  VentesState copyWith({
    Map<String, LignePanier>? panier,
    Object? clientId = _sentinel,
    String? client,
    bool? credit,
    String? modePaiement,
    double? remise,
    double? tva,
    String? numeroProvisoire,
  }) =>
      VentesState(
        panier: panier ?? this.panier,
        clientId: identical(clientId, _sentinel) ? this.clientId : clientId as int?,
        client: client ?? this.client,
        credit: credit ?? this.credit,
        modePaiement: modePaiement ?? this.modePaiement,
        remise: remise ?? this.remise,
        tva: tva ?? this.tva,
        numeroProvisoire: numeroProvisoire ?? this.numeroProvisoire,
      );
}

const Object _sentinel = Object();

String _nouveauNumeroProvisoire() {
  final n = DateTime.now();
  final s = n.millisecondsSinceEpoch.toString();
  return 'INV-${n.year}-${s.substring(s.length - 5)}';
}

class VentesNotifier extends StateNotifier<VentesState> {
  final FactureRepository _repo;
  final LotRepository _lots;

  VentesNotifier(this._repo, this._lots) : super(VentesState.empty());

  String _cle(int id, ModeVente mode, double? format) =>
      '$id:${mode.name}:${format ?? ''}';

  Future<double> prixReferenceReel(Produit p, ModeVente mode) =>
      _lots.prixReferencePourPalier(p, mode.palier);

  Future<List<FormatCartonDisponible>> formatsDisponibles(int produitId) =>
      _lots.formatsDisponibles(produitId);

  Future<List<FormatDemiCartonDisponible>> formatsDemiDisponibles(
    int produitId,
  ) =>
      _lots.formatsDemiCartonDisponibles(produitId);

  Future<DevisLots> simuler(
    Produit p,
    ModeVente mode,
    double qte, {
    double? formatPackKg,
  }) =>
      _lots.simulerVente(
        produitId: p.id,
        quantite: qte,
        palier: mode.palier,
        formatPackKg: formatPackKg,
      );

  void ajouterAuPanier(
    Produit produit, {
    double quantite = 1,
    ModeVente modeVente = ModeVente.kg,
    double? prixUnitaire,
    double? formatPackKg,
  }) {
    if (quantite <= 0) return;
    if (modeVente != ModeVente.kg &&
        (formatPackKg == null || formatPackKg <= 0)) {
      throw const AppException(
        'vente.format_requis',
        'Sélectionnez un format de carton.',
      );
    }
    final key = _cle(
      produit.id,
      modeVente,
      modeVente == ModeVente.kg ? null : formatPackKg,
    );
    final next = Map<String, LignePanier>.from(state.panier);
    final current = next[key];
    final prix = prixUnitaire ?? produit.prixVente;
    next[key] = current == null
        ? LignePanier(
            produitId: produit.id,
            nom: produit.nom,
            quantite: quantite,
            prixUnitaire: prix,
            prixAchat: produit.prixAchat,
            modeVente: modeVente,
            poidsParCarton: produit.poidsParCarton,
            formatPackKg:
                modeVente == ModeVente.kg ? null : formatPackKg,
          )
        : current.copyWith(quantite: current.quantite + quantite);
    state = state.copyWith(panier: next);
  }

  void retirerDuPanier(String cle) {
    final next = Map<String, LignePanier>.from(state.panier)..remove(cle);
    state = state.copyWith(panier: next);
  }

  void viderPanier() {
    state = VentesState.empty().copyWith(
      clientId: state.clientId,
      client: state.client,
      credit: false,
      modePaiement: state.modePaiement,
    );
  }

  void setClient(int? id, String nom) {
    state = state.copyWith(
      clientId: id,
      client: id == null || nom.trim().isEmpty ? 'Client comptoir' : nom.trim(),
    );
    if (id == null && state.credit) {
      state = state.copyWith(credit: false);
    }
  }

  void setCredit(bool credit) {
    if (credit && state.clientId == null) {
      throw const AppException(
        'vente.client_requis',
        'Sélectionnez d’abord un client enregistré.',
      );
    }
    state = state.copyWith(credit: credit);
  }

  void setModePaiement(String mode) =>
      state = state.copyWith(modePaiement: mode);

  Future<AsyncValue<String>> validerVente({
    bool? credit,
    String? modePaiement,
    double? remise,
    double? tva,
  }) async {
    try {
      final snap = state;
      if (snap.panier.isEmpty) {
        throw const AppException('vente.panier_vide', 'Le panier est vide.');
      }
      final estCredit = credit ?? snap.credit;
      if (estCredit && snap.clientId == null) {
        throw const AppException(
          'vente.client_requis',
          'Un client enregistré est obligatoire pour une vente à crédit.',
        );
      }
      final numero = await _repo.creerFacture(
        clientId: snap.clientId,
        clientNom: snap.client,
        credit: estCredit,
        modePaiement: modePaiement ?? snap.modePaiement,
        remise: remise ?? snap.remise,
        tva: tva ?? snap.tva,
        lignes: snap.panier.values
            .map(
              (l) => LigneFactureInput(
                produitId: l.produitId,
                produitNom: l.nom,
                quantite: l.quantite,
                prixUnitaire: l.prixUnitaire,
                prixAchat: l.prixAchat,
                palier: l.palier,
                formatPackKg: l.formatPackKg,
              ),
            )
            .toList(),
      );
      viderPanier();
      return AsyncData(numero);
    } catch (e, st) {
      return AsyncError(e, st);
    }
  }
}

final ventesNotifierProvider =
    StateNotifierProvider<VentesNotifier, VentesState>(
  (ref) => VentesNotifier(
    ref.watch(factureRepositoryProvider),
    ref.watch(lotRepositoryProvider),
  ),
);
