import 'package:coldroom_erp_pro/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators', () {
    test('required rejects empty', () {
      expect(Validators.required(''), isNotNull);
    });

    test('required accepts text', () {
      expect(Validators.required('abc'), isNull);
    });

    test('positive rejects negative', () {
      expect(Validators.positiveNumber('-1'), isNotNull);
    });

    test('positive accepts zero', () {
      expect(Validators.positiveNumber('0'), isNull);
    });

    test('pin rejects letters', () {
      expect(Validators.pin('12ab'), isNotNull);
    });

    test('pin accepts 4 digits', () {
      expect(Validators.pin('1234'), isNull);
    });
  });
}
