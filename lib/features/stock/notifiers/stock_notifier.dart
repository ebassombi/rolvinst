import 'package:flutter_riverpod/flutter_riverpod.dart';

/// État léger du module Stock.
class StockState {
  final bool refreshing;

  const StockState({this.refreshing = false});
}

/// Notifier du module Stock; centralise les rafraîchissements UI.
class StockNotifier extends StateNotifier<StockState> {
  StockNotifier() : super(const StockState());

  /// Déclenche un rafraîchissement logique sans exposer Drift aux widgets.
  Future<void> refresh() async {
    state = const StockState(refreshing: true);
    state = const StockState();
  }
}

final stockNotifierProvider = StateNotifierProvider<StockNotifier, StockState>(
  (ref) => StockNotifier(),
);
