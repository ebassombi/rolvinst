import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:drift/drift.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/lot_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:coldroom_erp_pro/core/exceptions/app_exception.dart';
import 'package:coldroom_erp_pro/core/utils/snack_helper.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late LotRepository lots;
  late AchatRepository achats;
  late FactureRepository factures;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    produits = ProduitRepository(db);
    lots = LotRepository(db);
    achats = AchatRepository(db, produits);
    factures = FactureRepository(db, produits, lots);
  });

  tearDown(() => db.close());

  Future<int> produit({double format = 15, double? p10, double? p15}) => produits.create(ProduitsCompanion.insert(
        code: 'P${DateTime.now().microsecondsSinceEpoch}',
        nom: 'Poulet',
        prixAchat: const Value(11500),
        prixVente: const Value(1300),
        prix10kg: Value(p10),
        prix15kg: Value(p15),
        poidsParCarton: Value(format),
      ));

  test('une fiche catalogue ignore tout stock initial et ne crée aucun lot', () async {
    final id = await produits.create(const ProduitsCompanion(
      code: Value('CATALOGUE'),
      nom: Value('Ancien produit'),
      stockKg: Value(2),
      stockCartons: Value(3),
      stock: Value(47),
      stockTotalKg: Value(47),
      poidsParCarton: Value(15),
      prixAchat: Value(1000),
      prixVente: Value(1300),
      prix15kg: Value(18000),
    ));

    final produit = await produits.findById(id);
    final lotsProduit = await (db.select(db.lotsStock)
          ..where((lot) => lot.produitId.equals(id)))
        .get();

    expect(produit, isNotNull);
    expect(produit!.stockKg, 0);
    expect(produit.stockCartons, 0);
    expect(produit.stockTotalKg, 0);
    expect(produit.cumpUnitaire, 0);
    expect(lotsProduit, isEmpty);
  });

  test('clé de groupe indépendante de la quantité et sensible aux prix, format et péremption', () {
    final a = cleGroupeLot(produitId: 1, formatPackKg: 15, prixAchatCarton: 11500, prixVenteCarton: 18000, prixVenteKg: 1300, datePeremption: DateTime(2026, 8, 1));
    final b = cleGroupeLot(produitId: 1, formatPackKg: 15, prixAchatCarton: 11500, prixVenteCarton: 18000, prixVenteKg: 1300, datePeremption: DateTime(2026, 8, 1));
    expect(a, b);
    expect(cleGroupeLot(produitId: 1, formatPackKg: 15, prixAchatCarton: 12000, prixVenteCarton: 18000, prixVenteKg: 1300, datePeremption: DateTime(2026, 8, 1)), isNot(a));
    expect(cleGroupeLot(produitId: 1, formatPackKg: 10, prixAchatCarton: 11500, prixVenteCarton: 18000, prixVenteKg: 1300, datePeremption: DateTime(2026, 8, 1)), isNot(a));
    expect(cleGroupeLot(produitId: 1, formatPackKg: 15, prixAchatCarton: 11500, prixVenteCarton: 19000, prixVenteKg: 1300, datePeremption: DateTime(2026, 8, 1)), isNot(a));
    expect(cleGroupeLot(produitId: 1, formatPackKg: 15, prixAchatCarton: 11500, prixVenteCarton: 18000, prixVenteKg: 1300, datePeremption: DateTime(2026, 9, 1)), isNot(a));
  });

  test('format 10/15 utilise uniquement le prix carton actif et jamais le prix achat', () async {
    final p10 = await produit(format: 10, p10: 16000, p15: 99999);
    final p15 = await produit(format: 15, p10: 99999, p15: 18000);
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: p10, produitNom: 'P10', quantite: 20, prixUnitaire: 1000, formatPackKg: 10, nbCartons: 2, prixAchatCarton: 10000, prixGrosPack: 16000, prixDetailKg: 1300),
      LigneAchatInput(produitId: p15, produitNom: 'P15', quantite: 30, prixUnitaire: 766.66, formatPackKg: 15, nbCartons: 2, prixAchatCarton: 11500, prixGrosPack: 18000, prixDetailKg: 1300),
    ]);
    final data = await db.select(db.lotsStock).get();
    expect(data.map((l) => l.prixGrosPack), containsAll([16000, 18000]));
    expect(data.any((l) => l.prixGrosPack == l.prixAchatCarton), isFalse);
  });

  test('ouverture, vente kg auto-open, reliquat et synchronisation produit', () async {
    final id = await produit(p15: 18000);
    await lots.creerReception(produitId: id, reference: 'A', nbCartons: 1, formatPackKg: 15, prixAchatCarton: 11500, prixVenteCarton: 18000, prixVenteKg: 1300, kgVracInitial: 2);
    await factures.creerFacture(lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 8, prixUnitaire: 0)], credit: false);
    final lot = (await db.select(db.lotsStock).get()).single;
    expect(lot.nbCartonsRestant, 0);
    expect(lot.kgVracRestant, 9);
    final p = await produits.findById(id);
    expect(p!.stockKg, 9);
  });

  test('vente carton/prix lot, vente multi-lots, FEFO et annulation restaurent le lot', () async {
    final id = await produit(p15: 18000);
    final late = await lots.creerReception(produitId: id, reference: 'LATE', nbCartons: 1, formatPackKg: 15, prixAchatCarton: 11500, prixVenteCarton: 19000, prixVenteKg: 1400, datePeremption: DateTime(2026, 9, 1));
    final early = await lots.creerReception(produitId: id, reference: 'EARLY', nbCartons: 1, formatPackKg: 15, prixAchatCarton: 11500, prixVenteCarton: 18000, prixVenteKg: 1300, datePeremption: DateTime(2026, 8, 1));
    final numero = await factures.creerFacture(lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 2, prixUnitaire: 0, palier: palierGros)], credit: false);
    final f = await factures.findByNumero(numero);
    final lignes = await factures.lignesFacture(f!.id);
    expect(lignes.length, 2);
    expect(lignes.first.lotId, early);
    expect(lignes.map((l) => l.prixUnitaire), containsAll([18000, 19000]));
    await factures.annulerFacture(f.id);
    final restored = await (db.select(db.lotsStock)..where((l) => l.id.equals(late))).getSingle();
    expect(restored.nbCartonsRestant, 1);
  });

  test('message utilisateur sans code technique AppException et pas de stock négatif', () async {
    const e = AppException('facture.aucun_lot', 'Aucun lot disponible.');
    expect(userMessage(e), 'Aucun lot disponible.');
    expect(userMessage(e), isNot(contains('AppException')));
    final id = await produit(p15: 18000);
    expect(() => lots.consommerGrosFIFO(
          produitId: id,
          nbCartons: 1,
          formatPackKg: 15,
        ), throwsA(isA<AppException>()));
  });

  test('refuse les réceptions vides et les unités de pack fractionnaires', () async {
    final id = await produit(p15: 18000);
    expect(
      () => lots.creerReception(
        produitId: id,
        reference: 'VIDE',
        nbCartons: 0,
        formatPackKg: 15,
        prixAchatCarton: 11500,
        prixVenteCarton: 18000,
        prixVenteKg: 1300,
      ),
      throwsA(isA<AppException>()),
    );
    await lots.creerReception(
      produitId: id,
      reference: 'PACK',
      nbCartons: 2,
      formatPackKg: 15,
      prixAchatCarton: 11500,
      prixVenteCarton: 18000,
      prixVenteKg: 1300,
    );
    expect(
      () => lots.consommerGrosFIFO(
        produitId: id,
        nbCartons: 0.5,
        formatPackKg: 15,
      ),
      throwsA(isA<AppException>()),
    );
    expect(
      () => lots.consommerDemiPackFIFO(
        produitId: id,
        nbDemiPacks: 1.5,
        formatPackKg: 15,
      ),
      throwsA(isA<AppException>()),
    );
  });

}
