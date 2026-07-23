import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Achats.
class AchatsState {
  final bool refreshing;

  const AchatsState({this.refreshing = false});
}

/// Notifier du module Achats; centralise les rafraîchissements UI.
class AchatsNotifier extends StateNotifier<AchatsState> {
  AchatsNotifier() : super(const AchatsState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const AchatsState(refreshing: true);
    state = const AchatsState();
  }
}

final achatsNotifierProvider = StateNotifierProvider<AchatsNotifier, AchatsState>(
  (ref) => AchatsNotifier(),
);
