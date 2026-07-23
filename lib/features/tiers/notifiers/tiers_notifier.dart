import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Tiers.
class TiersState {
  final bool refreshing;

  const TiersState({this.refreshing = false});
}

/// Notifier du module Tiers; centralise les rafraîchissements UI.
class TiersNotifier extends StateNotifier<TiersState> {
  TiersNotifier() : super(const TiersState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const TiersState(refreshing: true);
    state = const TiersState();
  }
}

final tiersNotifierProvider = StateNotifierProvider<TiersNotifier, TiersState>(
  (ref) => TiersNotifier(),
);
