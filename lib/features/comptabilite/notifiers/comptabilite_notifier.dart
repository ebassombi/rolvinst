import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Comptabilite.
class ComptabiliteState {
  final bool refreshing;

  const ComptabiliteState({this.refreshing = false});
}

/// Notifier du module Comptabilite; centralise les rafraîchissements UI.
class ComptabiliteNotifier extends StateNotifier<ComptabiliteState> {
  ComptabiliteNotifier() : super(const ComptabiliteState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const ComptabiliteState(refreshing: true);
    state = const ComptabiliteState();
  }
}

final comptabiliteNotifierProvider = StateNotifierProvider<ComptabiliteNotifier, ComptabiliteState>(
  (ref) => ComptabiliteNotifier(),
);
