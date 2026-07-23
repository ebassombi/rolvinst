import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/diagnostic_erp_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late AchatRepository achats;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    achats = AchatRepository(db, produits);
    produitId = await db.into(db.produits).insert(
          ProduitsCompanion.insert(code: 'CUISSE', nom: 'Cuisse', prixVente: const Value(1500), seuilAlerte: const Value(20)),
        );
  });

  tearDown(() => db.close());

  test('10 cartons fermés (0 kg vrac) ne doivent jamais apparaître comme rupture de stock', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 100, prixUnitaire: 1000, formatPackKg: 10, nbCartons: 10, prixGrosPack: 13000),
    ]);

    final p = await produits.findById(produitId);
    // Stock "vrac" (kg ouverts) est bien nul...
    expect(p!.stockKg, 0);
    // ...mais le stock TOTAL réel (cartons fermés convertis) doit refléter
    // les 100 kg réellement en stock, et donc dépasser largement le seuil
    // d'alerte de 20 kg.
    expect(p.stockTotalKg, 100);
    expect(p.stockTotalKg > p.seuilAlerte, isTrue);
  });

  test('diagnostiquerStock ne remonte aucune anomalie sur un stock cohérent', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 100, prixUnitaire: 1000, formatPackKg: 10, nbCartons: 10, prixGrosPack: 13000),
    ]);

    final diag = DiagnosticErpRepository(db);
    final rapport = await diag.diagnostiquerStock();
    expect(rapport.ok, isTrue, reason: rapport.anomalies.join('; '));
  });
}
