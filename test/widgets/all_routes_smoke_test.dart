import 'package:coldroom_erp_pro/core/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('le registre de routes est complet et sans doublon', () {
    expect(appRoutePaths.toSet(), hasLength(appRoutePaths.length));
    expect(
      appRoutePaths,
      containsAll(<String>[
        '/',
        '/dashboard',
        '/aide',
        '/ventes',
        '/achats',
        '/stock',
        '/comptabilite',
        '/rapports',
        '/retours',
        '/parametres',
      ]),
    );
  });
}
