import '../exceptions/app_exception.dart';

enum StockCostingMethod { fifo, fefo, cmp }

class PurchaseCostBreakdown {
  const PurchaseCostBreakdown({
    required this.montantAchat,
    required this.quantiteRecue,
    this.transport = 0,
    this.manutention = 0,
    this.chargement = 0,
    this.dechargement = 0,
    this.carburant = 0,
    this.douane = 0,
    this.fraisBancaires = 0,
    this.assurance = 0,
    this.fraisDivers = 0,
    this.remiseFournisseur = 0,
  });

  final double montantAchat;
  final double quantiteRecue;
  final double transport;
  final double manutention;
  final double chargement;
  final double dechargement;
  final double carburant;
  final double douane;
  final double fraisBancaires;
  final double assurance;
  final double fraisDivers;
  final double remiseFournisseur;

  double get totalFrais => transport + manutention + chargement + dechargement + carburant + douane + fraisBancaires + assurance + fraisDivers;
  double get coutReelTotal => montantAchat + totalFrais - remiseFournisseur;

  double get coutReelUnitaire {
    if (quantiteRecue <= 0) {
      throw const AppException('achat.quantite_invalide', 'La quantité reçue doit être strictement positive.');
    }
    return coutReelTotal / quantiteRecue;
  }
}

class UnitConversionService {
  const UnitConversionService();

  double cartonsToKg(double cartons, double poidsParCarton) {
    _requirePositive(poidsParCarton, 'unite.poids_carton_invalide');
    return cartons * poidsParCarton;
  }

  double demiCartonsToKg(double demiCartons, double poidsParCarton) => cartonsToKg(demiCartons / 2, poidsParCarton);

  double kgToCartons(double kg, double poidsParCarton) {
    _requirePositive(poidsParCarton, 'unite.poids_carton_invalide');
    return kg / poidsParCarton;
  }

  void assertStockSuffisant({required double stockKgDisponible, required double quantiteDemandeeKg}) {
    if (quantiteDemandeeKg > stockKgDisponible + 0.000001) {
      throw AppException('stock.insuffisant', 'Stock insuffisant : demandé ${quantiteDemandeeKg.toStringAsFixed(2)} kg, disponible ${stockKgDisponible.toStringAsFixed(2)} kg.');
    }
  }

  void _requirePositive(double value, String code) {
    if (value <= 0) throw AppException(code, 'La valeur doit être strictement positive.');
  }
}

class StockValuationService {
  const StockValuationService();

  double weightedAverageCost({required double stockActuelKg, required double coutActuelUnitaire, required double entreeKg, required double coutEntreeUnitaire}) {
    if (stockActuelKg < 0 || entreeKg <= 0) {
      throw const AppException('stock.cmp_quantite_invalide', 'Les quantités CMP sont invalides.');
    }
    final valeurActuelle = stockActuelKg * coutActuelUnitaire;
    final valeurEntree = entreeKg * coutEntreeUnitaire;
    return (valeurActuelle + valeurEntree) / (stockActuelKg + entreeKg);
  }

  DateTime sortKey({required StockCostingMethod method, required DateTime dateEntree, DateTime? datePeremption}) {
    if (method == StockCostingMethod.fefo) return datePeremption ?? dateEntree;
    return dateEntree;
  }
}
