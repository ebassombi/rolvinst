import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late FactureRepository factures;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    factures = FactureRepository(db, produits);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
  });

  tearDown(() => db.close());

  Future<void> ajouterLot({required double quantite, required double prix, required DateTime entree, DateTime? peremption, String? ref}) =>
      db.into(db.lotsStock).insert(LotsStockCompanion(
            produitId: Value(produitId),
            reference: Value(ref ?? 'LOT-${entree.millisecondsSinceEpoch}'),
            quantiteInitiale: Value(quantite),
            quantiteRestante: Value(quantite),
            prixUnitaire: Value(prix),
            coutReelUnitaire: Value(prix),
            kgVracRestant: Value(quantite),
            nbCartonsRestant: const Value(0),
            formatPackKg: const Value(1),
            dateEntree: Value(entree),
            datePeremption: peremption == null ? const Value.absent() : Value(peremption),
          ));

  test('FEFO : un lot entré après mais qui périme avant est consommé en premier', () async {
    // Lot A : entré le premier (1er janvier) mais périme tard (décembre).
    await ajouterLot(quantite: 10, prix: 1000, entree: DateTime(2026, 1, 1), peremption: DateTime(2026, 12, 31), ref: 'A-PERIME-TARD');
    // Lot B : entré plus tard (1er février) mais périme bientôt (mars).
    await ajouterLot(quantite: 10, prix: 1200, entree: DateTime(2026, 2, 1), peremption: DateTime(2026, 3, 1), ref: 'B-PERIME-TOT');

    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;

    // C'est le lot B (périme le plus tôt) qui doit être entamé en premier,
    // pas le lot A pourtant entré avant.
    expect(ligne.codeLot, 'B-PERIME-TOT');
  });

  test('annulation de vente : restaure intégralement le stock du lot', () async {
    await ajouterLot(quantite: 20, prix: 1000, entree: DateTime(2026, 1, 1));
    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);
    var p = await produits.findById(produitId);
    expect(p!.stockKg, 15);

    final facture = await factures.findByNumero(numero);
    await factures.annulerFacture(facture!.id);

    p = await produits.findById(produitId);
    expect(p!.stockKg, 20);
    final factureApres = await factures.findByNumero(numero);
    expect(factureApres!.statut, 'annulee');
  });

  test('paiement partiel puis total sur une vente à crédit', () async {
    await ajouterLot(quantite: 20, prix: 1000, entree: DateTime(2026, 1, 1));
    final clientId = await db.into(db.clients).insert(
      const ClientsCompanion(nom: Value('Client crédit')),
    );
    final numero = await factures.creerFacture(
      clientId: clientId,
      clientNom: 'Client crédit',
      credit: true,
      lignes: [
        LigneFactureInput(
          produitId: produitId,
          produitNom: 'Poisson',
          quantite: 5,
          prixUnitaire: 1500,
          palier: 'detail',
        ),
      ],
    );
    var facture = await factures.findByNumero(numero);
    expect(facture!.paye, 0);
    expect(facture.total, 7500);

    // Paiement partiel.
    await factures.encaisserCredit(facture.id, 3000, 'especes');
    facture = await factures.findByNumero(numero);
    expect(facture!.paye, 3000);
    expect(facture.statut, 'credit'); // toujours en crédit : reste dû > 0

    // Paiement du solde.
    await factures.encaisserCredit(facture.id, 4500, 'especes');
    facture = await factures.findByNumero(numero);
    expect(facture!.paye, 7500);
    expect(facture.statut, 'payee'); // soldée : bascule en payée
  });
}
