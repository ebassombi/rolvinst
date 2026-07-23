import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Rapports.
class RapportsState {
  final bool refreshing;

  const RapportsState({this.refreshing = false});
}

/// Notifier du module Rapports; centralise les rafraîchissements UI.
class RapportsNotifier extends StateNotifier<RapportsState> {
  RapportsNotifier() : super(const RapportsState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const RapportsState(refreshing: true);
    state = const RapportsState();
  }
}

final rapportsNotifierProvider = StateNotifierProvider<RapportsNotifier, RapportsState>(
  (ref) => RapportsNotifier(),
);
