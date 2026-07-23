import 'package:coldroom_erp_pro/core/utils/code_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('product code is stable prefix', () {
    expect(CodeGen.produit(1), contains('PR'));
  });

  test('facture code is stable prefix', () {
    expect(CodeGen.facture(1), contains('F'));
  });

  test('achat code is stable prefix', () {
    expect(CodeGen.achat(1), contains('A'));
  });
}
