import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/exceptions/app_exception.dart';
import '../../../data/database/database.dart';
import '../../../data/repositories/lot_repository.dart';

class CartonsNotifier {
  final LotRepository _lots;
  CartonsNotifier(this._lots);

  Future<void> confirmerTransfert(Produit produit, int nbCartons) async {
    if (nbCartons <= 0) {
      throw const AppException('lot.quantite', 'Le nombre de cartons doit être positif');
    }
    await _lots.ouvrirCartonsProduit(
      produitId: produit.id,
      nbCartons: nbCartons.toDouble(),
    );
  }
}

final cartonsNotifierProvider = Provider<CartonsNotifier>(
  (ref) => CartonsNotifier(ref.watch(lotRepositoryProvider)),
);
