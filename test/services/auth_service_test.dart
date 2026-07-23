import 'package:coldroom_erp_pro/core/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('AuthNotifier peut être instancié', () {
    expect(AuthNotifier(), isA<AuthNotifier>());
  });

  test('logout est appelable', () {
    final auth = AuthNotifier();

    auth.logout();

    expect(auth, isA<AuthNotifier>());
  });
}
