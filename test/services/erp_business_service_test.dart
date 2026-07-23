import 'package:flutter_test/flutter_test.dart';
import 'package:coldroom_erp_pro/core/exceptions/app_exception.dart';
import 'package:coldroom_erp_pro/core/services/erp_business_service.dart';

void main() {
  group('PurchaseCostBreakdown', () {
    test('calcule le coût réel total et unitaire', () {
      const breakdown = PurchaseCostBreakdown(
        montantAchat: 1000,
        quantiteRecue: 100,
        transport: 50,
        manutention: 25,
        carburant: 10,
        remiseFournisseur: 35,
      );

      expect(breakdown.totalFrais, 85);
      expect(breakdown.coutReelTotal, 1050);
      expect(breakdown.coutReelUnitaire, 10.5);
    });

    test('rejette une quantité reçue nulle', () {
      const breakdown = PurchaseCostBreakdown(montantAchat: 1000, quantiteRecue: 0);

      expect(() => breakdown.coutReelUnitaire, throwsA(isA<AppException>()));
    });
  });

  group('UnitConversionService', () {
    const service = UnitConversionService();

    test('convertit cartons et demi-cartons en kg', () {
      expect(service.cartonsToKg(10, 15), 150);
      expect(service.demiCartonsToKg(3, 20), 30);
    });

    test('bloque une vente si le stock physique est insuffisant', () {
      expect(
        () => service.assertStockSuffisant(stockKgDisponible: 10, quantiteDemandeeKg: 12),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('StockValuationService', () {
    const service = StockValuationService();

    test('calcule le coût moyen pondéré', () {
      final cmp = service.weightedAverageCost(
        stockActuelKg: 100,
        coutActuelUnitaire: 10,
        entreeKg: 50,
        coutEntreeUnitaire: 16,
      );

      expect(cmp, closeTo(12, 0.0001));
    });
  });
}
