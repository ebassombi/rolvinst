import 'package:coldroom_erp_pro/features/dashboard/dashboard_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test_helper.dart';

void main() {
  testWidgets('le tableau de bord se construit avec ses indicateurs', (tester) async {
    await pumpErpScreen(tester, const DashboardScreen());

    expect(find.text('Tableau de bord'), findsOneWidget);
    expect(find.text('Chiffre d’affaires du jour'), findsOneWidget);
    expect(find.text('Valeur actuelle du stock'), findsOneWidget);
  });
}
