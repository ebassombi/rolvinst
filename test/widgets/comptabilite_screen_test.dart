import 'package:coldroom_erp_pro/features/comptabilite/comptabilite_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'widget_test_helper.dart';

void main() {
  testWidgets('l’écran de comptabilité charge son résumé', (tester) async {
    await pumpErpScreen(tester, const ComptabiliteScreen());

    expect(find.text('Comptabilité'), findsOneWidget);
    expect(find.text('Dépense'), findsOneWidget);
  });
}
