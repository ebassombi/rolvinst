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
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
  });

  tearDown(() => db.close());

  test('annuler une vente qui avait épuisé un lot le rend à nouveau visible (statut réactivé)', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1000),
    ]);
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);
    final lotAvant = await db.select(db.lotsStock).getSingle();
    expect(lotAvant.quantiteRestante, 0);

    final facture = await factures.findByNumero(numero);
    await factures.annulerFacture(facture!.id);

    final lotApres = await db.select(db.lotsStock).getSingle();
    expect(lotApres.quantiteRestante, 5);
    expect(lotApres.statut, 'actif');

    // Le stock redevient réellement vendable, pas seulement en base.
    final p = await produits.findById(produitId);
    expect(p!.stockTotalKg, 5);
  });

  test('annuler une vente dont le lot d\'origine a depuis été annulé (achat annulé) est refusé, jamais silencieux', () async {
    final numero1 = await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1000),
    ]);
    final numeroVente = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 2, prixUnitaire: 1500, palier: 'detail'),
    ]);
    // On force artificiellement le lot d'origine à 'annule', comme s'il
    // avait été régularisé après coup (cas limite rare mais réel).
    final bon1 = await (db.select(db.bonsAchat)..where((b) => b.numero.equals(numero1))).getSingle();
    final lot = await (db.select(db.lotsStock)..where((l) => l.bonAchatId.equals(bon1.id))).getSingle();
    await (db.update(db.lotsStock)..where((l) => l.id.equals(lot.id))).write(const LotsStockCompanion(statut: Value('annule')));

    final facture = await factures.findByNumero(numeroVente);
    expect(
      () => factures.annulerFacture(facture!.id),
      throwsA(isA<AppException>()),
    );
  });

  test('la vente en demi-carton (palier existant côté moteur) est utilisable de bout en bout', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 100, prixUnitaire: 100, formatPackKg: 10, nbCartons: 10, prixGrosPack: 13000, prixDemiPack: 7000, prixDetailKg: 1500),
    ]);

    final prixDemi = await lots.prixReferencePourPalier(
      (await produits.findById(produitId))!,
      'demi_pack',
    );
    expect(prixDemi, 7000);

    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 1, prixUnitaire: 7000, palier: 'demi_pack'),
    ]);
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;
    expect(ligne.typeVente, 'demi_pack');
    expect(ligne.quantiteStockKg, 5);
    expect(ligne.total, 7000);
  });

  test('une vente au kg réussit même sans vrac ouvert, en ouvrant un carton automatiquement', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 100, prixUnitaire: 100, formatPackKg: 10, nbCartons: 10, prixGrosPack: 13000, prixDetailKg: 1500),
    ]);
    // Aucun vrac ouvert : uniquement des cartons fermés.
    final lotAvant = await db.select(db.lotsStock).getSingle();
    expect(lotAvant.kgVracRestant, 0);

    // La validation ne doit pas rejeter cette vente au prétexte qu'il n'y a
    // pas de vrac ouvert : consommerDetailFIFO peut ouvrir un carton.
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 3, prixUnitaire: 1500, palier: 'detail'),
    ]);
    expect(numero, isNotEmpty);
  });
}
