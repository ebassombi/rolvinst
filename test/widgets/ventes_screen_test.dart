import 'package:coldroom_erp_pro/features/ventes/ventes_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test_helper.dart';

void main() {
  testWidgets('le point de vente se construit avec ses contrôles', (tester) async {
    await pumpErpScreen(tester, const VentesScreen());

    expect(find.text('POS Vente'), findsOneWidget);
    expect(find.text('Rechercher un produit'), findsOneWidget);
    expect(find.text('Vente à crédit'), findsOneWidget);
  });
}
