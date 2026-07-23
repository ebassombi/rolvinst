import 'package:coldroom_erp_pro/core/exceptions/app_exception.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late AchatRepository achats;
  late ProduitRepository produits;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    achats = AchatRepository(db, produits);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
  });

  tearDown(() => db.close());

  test('premier achat en vrac fixe le CUMP au coût réel de l\'entrée', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 100, prixUnitaire: 1000),
    ]);

    final p = await produits.findById(produitId);
    expect(p!.cumpUnitaire, 1000);
    expect(p.prixAchat, 1000);
  });

  test('100kg à 1000F/kg puis 50kg à 1200F/kg => CUMP = 1066.666...', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 100, prixUnitaire: 1000),
    ]);
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 50, prixUnitaire: 1200),
    ]);

    final p = await produits.findById(produitId);
    expect(p!.cumpUnitaire, closeTo(1066.6667, 0.001));
  });

  test('rejette une quantité nulle ou négative', () async {
    expect(
      () => achats.validerBon(lignes: [
        LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 0, prixUnitaire: 1000),
      ]),
      throwsA(isA<AppException>()),
    );
    expect(
      () => achats.validerBon(lignes: [
        LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: -5, prixUnitaire: 1000),
      ]),
      throwsA(isA<AppException>()),
    );
  });

  test('rejette un prix nul ou négatif', () async {
    expect(
      () => achats.validerBon(lignes: [
        LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 10, prixUnitaire: 0),
      ]),
      throwsA(isA<AppException>()),
    );
  });

  test('achat entièrement en vrac (sans cartons) fonctionne et ne double pas la quantité', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 30, prixUnitaire: 900),
    ]);
    final lots = await (db.select(db.lotsStock)..where((l) => l.produitId.equals(produitId))).get();
    expect(lots.length, 1);
    expect(lots.first.kgVracRestant, 30);
    expect(lots.first.nbCartonsRestant, 0);
  });

  test('achat en cartons crée le format réel (10kg ou 15kg) sans le mélanger avec un autre format', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 100, prixUnitaire: 100, formatPackKg: 10, nbCartons: 10),
    ]);
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 60, prixUnitaire: 100, formatPackKg: 15, nbCartons: 4),
    ]);
    final lots = await (db.select(db.lotsStock)..where((l) => l.produitId.equals(produitId))).get();
    expect(lots.length, 2);
    expect(lots.map((l) => l.formatPackKg).toSet(), {10.0, 15.0});
  });

  test('annulation d\'un bon vide intégralement les compartiments et recalcule le CUMP', () async {
    final numero1 = await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 100, prixUnitaire: 1000),
    ]);
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 50, prixUnitaire: 1200),
    ]);

    final bon1 = await (db.select(db.bonsAchat)..where((b) => b.numero.equals(numero1))).getSingle();
    await achats.annulerBon(bon1.id);

    final p = await produits.findById(produitId);
    // Seul le second achat (50kg à 1200F) doit rester actif.
    expect(p!.cumpUnitaire, closeTo(1200, 0.001));

    final lotsAnnules = await (db.select(db.lotsStock)
          ..where((l) => l.bonAchatId.equals(bon1.id)))
        .get();
    for (final lot in lotsAnnules) {
      expect(lot.kgVracRestant, 0);
      expect(lot.nbCartonsRestant, 0);
      expect(lot.statut, 'annule');
    }
  });

  test('un lot partiellement vendu ne peut pas être annulé naïvement', () async {
    final numero = await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    final bon = await (db.select(db.bonsAchat)..where((b) => b.numero.equals(numero))).getSingle();
    final lot = await (db.select(db.lotsStock)..where((l) => l.bonAchatId.equals(bon.id))).getSingle();

    // Simule une vente partielle sur ce lot.
    await (db.update(db.lotsStock)..where((l) => l.id.equals(lot.id))).write(
      const LotsStockCompanion(quantiteVendue: Value(5)),
    );

    expect(() => achats.annulerBon(bon.id), throwsA(isA<AppException>()));
  });
}
