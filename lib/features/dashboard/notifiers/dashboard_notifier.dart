import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Dashboard.
class DashboardState {
  final bool refreshing;

  const DashboardState({this.refreshing = false});
}

/// Notifier du module Dashboard; centralise les rafraîchissements UI.
class DashboardNotifier extends StateNotifier<DashboardState> {
  DashboardNotifier() : super(const DashboardState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const DashboardState(refreshing: true);
    state = const DashboardState();
  }
}

final dashboardNotifierProvider = StateNotifierProvider<DashboardNotifier, DashboardState>(
  (ref) => DashboardNotifier(),
);
