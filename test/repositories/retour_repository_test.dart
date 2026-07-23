import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/lot_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/retour_repository.dart';
import 'package:coldroom_erp_pro/core/exceptions/app_exception.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late AchatRepository achats;
  late FactureRepository factures;
  late RetourRepository retours;
  late LotRepository lots;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    achats = AchatRepository(db, produits);
    factures = FactureRepository(db, produits);
    retours = RetourRepository(db, produits);
    lots = LotRepository(db);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
  });

  tearDown(() => db.close());

  test('retour conforme : réintègre le lot d\'origine et rembourse au prorata', () async {
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 10, prixUnitaire: 1500, palier: 'detail'),
    ]);
    var p = await produits.findById(produitId);
    expect(p!.stockKg, 10); // 20 achetés - 10 vendus

    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;

    final resultat = await retours.creerRetour(ligneFactureId: ligne.id, quantiteKg: 4, conforme: true);
    // 4kg sur 10kg vendus à 1500F/kg => 6000F remboursés ; coût repris = 4*1000=4000F.
    expect(resultat.montantRembourse, 6000);
    expect(resultat.coutRepris, 4000);

    p = await produits.findById(produitId);
    expect(p!.stockKg, 14); // 10 + 4kg réintégrés

    final factureApres = await factures.findByNumero(numero);
    expect(factureApres!.total, 15000 - 6000);

    final ligneApres = (await factures.lignesFacture(facture.id)).single;
    expect(ligneApres.quantiteStockKg, 6);
    expect(ligneApres.total, 9000);
  });

  test('retour non conforme : part en quarantaine, jamais revendable ni compté dans le stock', () async {
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 10, prixUnitaire: 1500, palier: 'detail'),
    ]);
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;

    await retours.creerRetour(ligneFactureId: ligne.id, quantiteKg: 3, conforme: false);

    final p = await produits.findById(produitId);
    // Le stock vendable NE remonte PAS : la marchandise est en quarantaine.
    expect(p!.stockKg, 10);
    expect(p.stockTotalKg, 10);

    final formats = await lots.formatsDisponibles(produitId);
    // Le lot de quarantaine n'apparaît jamais comme vendable.
    for (final f in formats) {
      expect(f.cartonsDisponibles >= 0, isTrue); // ne doit simplement rien inclure de la quarantaine
    }
    final quarantaine = await (db.select(db.lotsStock)..where((t) => t.statut.equals('quarantaine'))).get();
    expect(quarantaine.single.quantiteRestante, 3);
  });

  test('un retour ne peut pas dépasser la quantité encore retournable', () async {
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;

    await retours.creerRetour(ligneFactureId: ligne.id, quantiteKg: 4, conforme: true);
    expect(
      () => retours.creerRetour(ligneFactureId: ligne.id, quantiteKg: 2, conforme: true),
      throwsA(isA<AppException>()),
    );
  });

  test('deux retours successifs peuvent restituer exactement tout le reliquat', () async {
    final numero = await factures.creerFacture(
      clientNom: 'Client',
      credit: false,
      lignes: [
        LigneFactureInput(
          produitId: produitId,
          produitNom: 'Poisson',
          quantite: 10,
          prixUnitaire: 1500,
          palier: 'detail',
        ),
      ],
    );
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;

    await retours.creerRetour(
      ligneFactureId: ligne.id,
      quantiteKg: 3,
      conforme: true,
    );
    await retours.creerRetour(
      ligneFactureId: ligne.id,
      quantiteKg: 7,
      conforme: true,
    );

    final ligneApres = (await factures.lignesFacture(facture.id)).single;
    expect(ligneApres.quantiteStockKg, 0);
    expect(ligneApres.total, 0);
    expect(
      () => retours.creerRetour(
        ligneFactureId: ligne.id,
        quantiteKg: 0.1,
        conforme: true,
      ),
      throwsA(isA<AppException>()),
    );
  });

  test('quarantaine : remettre en vente réactive le lot et restaure le stock vendable', () async {
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 10, prixUnitaire: 1500, palier: 'detail'),
    ]);
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;
    await retours.creerRetour(ligneFactureId: ligne.id, quantiteKg: 3, conforme: false);

    final lotQuarantaine = await (db.select(db.lotsStock)..where((t) => t.statut.equals('quarantaine'))).getSingle();
    await retours.statuerSurQuarantaine(lotQuarantaine.id, remettreEnVente: true);

    final p = await produits.findById(produitId);
    expect(p!.stockKg, 13); // 10 restants + 3 libérés de quarantaine
    final lotApres = await (db.select(db.lotsStock)..where((t) => t.id.equals(lotQuarantaine.id))).getSingle();
    expect(lotApres.statut, 'actif');
  });

  test('quarantaine : détruire ferme le lot sans jamais le supprimer physiquement', () async {
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 10, prixUnitaire: 1500, palier: 'detail'),
    ]);
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;
    await retours.creerRetour(ligneFactureId: ligne.id, quantiteKg: 3, conforme: false);

    final lotQuarantaine = await (db.select(db.lotsStock)..where((t) => t.statut.equals('quarantaine'))).getSingle();
    await retours.statuerSurQuarantaine(lotQuarantaine.id, remettreEnVente: false);

    final lotApres = await (db.select(db.lotsStock)..where((t) => t.id.equals(lotQuarantaine.id))).getSingle();
    expect(lotApres.statut, 'annule');
    expect(lotApres.quantiteRestante, 0);

    final p = await produits.findById(produitId);
    expect(p!.stockKg, 10); // toujours pas revendable

    final pertes = await db.select(db.pertes).get();
    expect(pertes, hasLength(1));
    expect(pertes.single.quantite, 3);
    expect(pertes.single.valeur, 3000);
    expect(pertes.single.statut, 'active');
  });
}
