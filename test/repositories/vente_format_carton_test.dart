import 'package:coldroom_erp_pro/core/exceptions/app_exception.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/lot_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late AchatRepository achats;
  late FactureRepository factures;
  late LotRepository lots;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    achats = AchatRepository(db, produits);
    factures = FactureRepository(db, produits);
    lots = LotRepository(db);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('CUISSE'), nom: Value('Cuisse'), prixVente: Value(1500)),
        );
  });

  tearDown(() => db.close());

  test('deux formats de carton (10kg et 15kg) restent séparés et sont tous les deux proposés', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 100, prixUnitaire: 100, formatPackKg: 10, nbCartons: 10, prixGrosPack: 13000),
    ]);
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 60, prixUnitaire: 120, formatPackKg: 15, nbCartons: 4, prixGrosPack: 19000),
    ]);

    final formats = await lots.formatsDisponibles(produitId);
    expect(formats.length, 2);
    final f10 = formats.firstWhere((f) => f.formatKg == 10);
    final f15 = formats.firstWhere((f) => f.formatKg == 15);
    expect(f10.cartonsDisponibles, 10);
    expect(f10.prixVenteCarton, 13000);
    expect(f15.cartonsDisponibles, 4);
    expect(f15.prixVenteCarton, 19000);
  });

  test('une vente au carton exige le format et ne consomme que ce format précis', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 100, prixUnitaire: 100, formatPackKg: 10, nbCartons: 10, prixGrosPack: 13000),
    ]);
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 60, prixUnitaire: 120, formatPackKg: 15, nbCartons: 4, prixGrosPack: 19000),
    ]);

    // Vente de 2 cartons de 15kg explicitement.
    await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Cuisse', quantite: 2, prixUnitaire: 19000, palier: 'gros', formatPackKg: 15),
    ]);

    final formats = await lots.formatsDisponibles(produitId);
    final f10 = formats.firstWhere((f) => f.formatKg == 10);
    final f15 = formats.firstWhere((f) => f.formatKg == 15);
    // Le format 10kg n'a pas été touché par une vente de cartons 15kg.
    expect(f10.cartonsDisponibles, 10);
    expect(f15.cartonsDisponibles, 2);
  });

  test('une vente au carton sans format explicite est rejetée (jamais de mélange silencieux)', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 100, prixUnitaire: 100, formatPackKg: 10, nbCartons: 10, prixGrosPack: 13000),
    ]);

    expect(
      () => factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
        LigneFactureInput(produitId: produitId, produitNom: 'Cuisse', quantite: 1, prixUnitaire: 13000, palier: 'gros'),
      ]),
      throwsA(isA<AppException>()),
    );
  });

  test('un format demandé mais épuisé échoue explicitement, sans piocher dans un autre format', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Cuisse', quantite: 20, prixUnitaire: 100, formatPackKg: 10, nbCartons: 2, prixGrosPack: 13000),
    ]);

    expect(
      () => factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
        LigneFactureInput(produitId: produitId, produitNom: 'Cuisse', quantite: 1, prixUnitaire: 19000, palier: 'gros', formatPackKg: 15),
      ]),
      throwsA(isA<AppException>()),
    );
  });
}
