import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Pertes.
class PertesState {
  final bool refreshing;

  const PertesState({this.refreshing = false});
}

/// Notifier du module Pertes; centralise les rafraîchissements UI.
class PertesNotifier extends StateNotifier<PertesState> {
  PertesNotifier() : super(const PertesState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const PertesState(refreshing: true);
    state = const PertesState();
  }
}

final pertesNotifierProvider = StateNotifierProvider<PertesNotifier, PertesState>(
  (ref) => PertesNotifier(),
);
