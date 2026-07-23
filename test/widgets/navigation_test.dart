import 'package:coldroom_erp_pro/shared/widgets/app_bottom_nav.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la navigation globale expose les cinq destinations actives', () {
    final routes = AppBottomNav.destinations.map((item) => item.route).toList();
    expect(routes, ['/', '/ventes', '/achats', '/stock', '/menu']);
  });
}
