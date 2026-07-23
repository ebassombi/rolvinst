import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/ai_agent_service.dart';
import '../../../data/repositories/analytique_repository.dart';

/// État complet du module analytique.
class AnalytiqueState {
  final bool chargement;
  final bool predictionEnCours;
  final String? erreur;
  final List<ProduitAnalytique> produits;
  final List<VenteHoraire> horaires;
  final List<VenteJourSemaine> jours;
  final ClassementAnalytique classements;
  final ContextePredictif? contexte;
  final PrevisionOllama? prediction;

  const AnalytiqueState({
    this.chargement = true,
    this.predictionEnCours = false,
    this.erreur,
    this.produits = const [],
    this.horaires = const [],
    this.jours = const [],
    this.classements = const ClassementAnalytique.empty(),
    this.contexte,
    this.prediction,
  });

  AnalytiqueState copyWith({
    bool? chargement,
    bool? predictionEnCours,
    String? erreur,
    bool effacerErreur = false,
    List<ProduitAnalytique>? produits,
    List<VenteHoraire>? horaires,
    List<VenteJourSemaine>? jours,
    ClassementAnalytique? classements,
    ContextePredictif? contexte,
    PrevisionOllama? prediction,
  }) =>
      AnalytiqueState(
        chargement: chargement ?? this.chargement,
        predictionEnCours: predictionEnCours ?? this.predictionEnCours,
        erreur: effacerErreur ? null : erreur ?? this.erreur,
        produits: produits ?? this.produits,
        horaires: horaires ?? this.horaires,
        jours: jours ?? this.jours,
        classements: classements ?? this.classements,
        contexte: contexte ?? this.contexte,
        prediction: prediction ?? this.prediction,
      );
}

/// Charge les agrégats et orchestre l'analyse prédictive.
class AnalytiqueNotifier extends StateNotifier<AnalytiqueState> {
  final AnalytiqueRepository _repository;
  final AiAgentService _ai;

  AnalytiqueNotifier(this._repository, this._ai) : super(const AnalytiqueState());

  Future<void> charger() async {
    state = state.copyWith(chargement: true, effacerErreur: true);
    try {
      final resultats = await Future.wait([
        _repository.ventesParProduit(),
        _repository.ventesParHeure(),
        _repository.ventesParJour(),
        _repository.classements(),
        _repository.contextePredictif(),
      ]);
      state = state.copyWith(
        chargement: false,
        produits: resultats[0] as List<ProduitAnalytique>,
        horaires: resultats[1] as List<VenteHoraire>,
        jours: resultats[2] as List<VenteJourSemaine>,
        classements: resultats[3] as ClassementAnalytique,
        contexte: resultats[4] as ContextePredictif,
        effacerErreur: true,
      );
    } catch (error) {
      state = state.copyWith(chargement: false, erreur: '$error');
    }
  }

  Future<void> genererPrediction() async {
    var contexte = state.contexte;
    if (contexte == null) {
      try {
        contexte = await _repository.contextePredictif();
      } catch (error) {
        state = state.copyWith(erreur: '$error');
        return;
      }
    }
    state = state.copyWith(predictionEnCours: true, effacerErreur: true);
    final prediction = await _ai.analysePredictive(contexte);
    state = state.copyWith(
      predictionEnCours: false,
      contexte: contexte,
      prediction: prediction,
    );
  }
}

final analytiqueNotifierProvider =
    StateNotifierProvider<AnalytiqueNotifier, AnalytiqueState>(
  (ref) => AnalytiqueNotifier(
    ref.watch(analytiqueRepositoryProvider),
    ref.watch(aiAgentProvider),
  ),
);
