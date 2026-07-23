import 'package:coldroom_erp_pro/core/utils/formatters.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('money contains FCFA', () {
    expect(Fmt.m(1200), contains('FCFA'));
  });

  test('date formats year', () {
    expect(Fmt.d(DateTime(2026, 1, 2)), contains('2026'));
  });
}
