import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Parametres.
class ParametresState {
  final bool refreshing;

  const ParametresState({this.refreshing = false});
}

/// Notifier du module Parametres; centralise les rafraîchissements UI.
class ParametresNotifier extends StateNotifier<ParametresState> {
  ParametresNotifier() : super(const ParametresState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const ParametresState(refreshing: true);
    state = const ParametresState();
  }
}

final parametresNotifierProvider = StateNotifierProvider<ParametresNotifier, ParametresState>(
  (ref) => ParametresNotifier(),
);
