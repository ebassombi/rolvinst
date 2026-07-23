import 'package:coldroom_erp_pro/features/cartons/cartons_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test_helper.dart';

void main() {
  testWidgets('l’écran de transfert carton se construit', (tester) async {
    await pumpErpScreen(tester, const CartonsScreen());

    expect(find.text('Ouvrir un carton'), findsOneWidget);
    expect(find.text('Produit'), findsOneWidget);
  });
}
