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

  setUp(() {
    db = createTestDb();
    produits = ProduitRepository(db);
    factures = FactureRepository(db, produits);
  });

  tearDown(() => db.close());

  Future<int> creerProduitAvecLot({
    required String code,
    required String nom,
    required double stock,
    required double prixAchat,
    required double prixVente,
  }) async {
    final pid = await produits.create(
      ProduitsCompanion(
        code: Value(code),
        nom: Value(nom),
        prixAchat: Value(prixAchat),
        prixVente: Value(prixVente),
      ),
    );
    await db.into(db.lotsStock).insert(LotsStockCompanion(
      produitId: Value(pid),
      reference: Value('LOT-$code'),
      quantiteInitiale: Value(stock),
      quantiteRestante: Value(stock),
      prixUnitaire: Value(prixAchat),
      coutReelUnitaire: Value(prixAchat),
      formatPackKg: const Value(10),
      nbCartonsInitial: const Value(0),
      nbCartonsRestant: const Value(0),
      kgVracRestant: Value(stock),
      prixGrosPack: const Value(25000),
      prixDetailKg: Value(prixVente),
    ));
    return pid;
  }

  test('crée facture et décrémente stock', () async {
    final pid = await creerProduitAvecLot(
      code: 'P1',
      nom: 'Poisson',
      stock: 10,
      prixAchat: 500,
      prixVente: 1000,
    );

    final numero = await factures.creerFacture(
      clientNom: 'Client',
      credit: false,
      lignes: [
        LigneFactureInput(
          produitId: pid,
          produitNom: 'Poisson',
          quantite: 2,
          prixUnitaire: 1000,
          prixAchat: 500,
        ),
      ],
    );

    expect(numero, isNotEmpty);
    expect((await produits.findById(pid))?.stock, 8);
  });

  test('vente crédit augmente solde client', () async {
    final cid = await db.into(db.clients).insert(
          const ClientsCompanion(nom: Value('C')),
        );
    final pid = await creerProduitAvecLot(
      code: 'P2',
      nom: 'P',
      stock: 5,
      prixAchat: 200,
      prixVente: 500,
    );

    await factures.creerFacture(
      clientId: cid,
      clientNom: 'C',
      credit: true,
      lignes: [
        LigneFactureInput(
          produitId: pid,
          produitNom: 'P',
          quantite: 1,
          prixUnitaire: 500,
          prixAchat: 200,
        ),
      ],
    );

    final client = await (db.select(db.clients)..where((t) => t.id.equals(cid)))
        .getSingle();
    expect(client.solde, 500);
  });

  test('encaissement partiel puis total met à jour facture et client', () async {
    final clientId = await db.into(db.clients).insert(
          const ClientsCompanion(nom: Value('Client crédit'), solde: Value(1000)),
        );
    final factureId = await db.into(db.factures).insert(
          FacturesCompanion(
            numero: const Value('FCREDIT'),
            clientId: Value(clientId),
            clientNom: const Value('Client crédit'),
            total: const Value(1000),
            statut: const Value('credit'),
          ),
        );

    await factures.encaisserCredit(factureId, 400, 'mobile_money');
    var facture = await factures.findById(factureId);
    var client = await (db.select(db.clients)
          ..where((row) => row.id.equals(clientId)))
        .getSingle();
    expect(facture?.paye, 400);
    expect(facture?.statut, 'credit');
    expect(client.solde, 600);

    await factures.encaisserCredit(factureId, 600, 'especes');
    facture = await factures.findById(factureId);
    client = await (db.select(db.clients)
          ..where((row) => row.id.equals(clientId)))
        .getSingle();
    expect(facture?.paye, 1000);
    expect(facture?.statut, 'payee');
    expect(client.solde, 0);
  });

  test('vente au kg utilise le prix du lot et consomme uniquement le vrac', () async {
    final pid = await creerProduitAvecLot(code: 'KG1', nom: 'Cuisse', stock: 20, prixAchat: 1800, prixVente: 2500);

    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: pid, produitNom: 'Cuisse', quantite: 5, prixUnitaire: 0, prixAchat: 1800),
    ]);
    final facture = await factures.findByNumero(numero);
    final lignes = await factures.lignesFacture(facture!.id);
    final lot = await (db.select(db.lotsStock)..where((l) => l.produitId.equals(pid))).getSingle();

    expect(lot.kgVracRestant, 15);
    expect(lignes.single.prixUnitaire, 2500);
    expect(lignes.single.total, 12500);
  });

  test('vente au carton utilise le prix carton du lot sans calcul kg', () async {
    final pid = await produits.create(const ProduitsCompanion(code: Value('CTN'), nom: Value('Carton')));
    await db.into(db.lotsStock).insert(LotsStockCompanion(
      produitId: Value(pid), reference: const Value('LOT-B'), quantiteInitiale: const Value(50), quantiteRestante: const Value(50), prixUnitaire: const Value(1800),
      coutReelUnitaire: Value(1800), formatPackKg: Value(10), nbCartonsInitial: Value(5), nbCartonsRestant: Value(5), kgVracRestant: Value(0), prixGrosPack: Value(25000), prixDetailKg: const Value(3000),
    ));

    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: pid, produitNom: 'Carton', quantite: 2, prixUnitaire: 0, palier: 'gros'),
    ]);
    final facture = await factures.findByNumero(numero);
    final lignes = await factures.lignesFacture(facture!.id);
    final lot = await (db.select(db.lotsStock)..where((l) => l.produitId.equals(pid))).getSingle();

    expect(lot.nbCartonsRestant, 3);
    expect(lignes.single.prixUnitaire, 25000);
    expect(lignes.single.total, 50000);
    expect(lignes.single.formatPack, 10);
    expect(lignes.single.codeLot, 'LOT-B');
  });

  test('marge brute d\'une vente en carton = CA - (kg réels x coût/kg), jamais (prixCarton - coût/kg) x nbCartons', () async {
    final pid = await produits.create(const ProduitsCompanion(code: Value('CTN2'), nom: Value('Carton2')));
    await db.into(db.lotsStock).insert(LotsStockCompanion(
      produitId: Value(pid), reference: const Value('LOT-C'), quantiteInitiale: const Value(20), quantiteRestante: const Value(20),
      prixUnitaire: const Value(1000), coutReelUnitaire: const Value(1000), formatPackKg: const Value(10),
      nbCartonsInitial: const Value(2), nbCartonsRestant: const Value(2), kgVracRestant: const Value(0),
      prixGrosPack: const Value(13000), prixDetailKg: const Value(1500),
    ));

    final numero = await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: pid, produitNom: 'Carton2', quantite: 1, prixUnitaire: 0, palier: 'gros'),
    ]);
    final facture = await factures.findByNumero(numero);
    final ligne = (await factures.lignesFacture(facture!.id)).single;

    // 1 carton de 10kg vendu 13000F, coût 1000F/kg => coût de sortie 10000F, marge 3000F.
    expect(ligne.quantiteStockKg, 10);
    expect(ligne.coutTotalSortie, 10000);
    expect(ligne.margeBrute, 3000);

    // La formule interdite donnerait (13000 - 1000) * 1 = 12000.
    expect(ligne.margeBrute, isNot((13000 - 1000) * 1));
  });

  test('le catalogue seul ne crée pas de stock vendable', () async {
    final pid = await produits.create(
      const ProduitsCompanion(
        code: Value('CAT'),
        nom: Value('Produit catalogue'),
        stockKg: Value(20),
        stock: Value(20),
        stockTotalKg: Value(20),
        prixAchat: Value(60),
        prixVente: Value(100),
      ),
    );

    final lotsProduit = await (db.select(db.lotsStock)
          ..where((lot) => lot.produitId.equals(pid)))
        .get();
    expect(lotsProduit, isEmpty);
    expect((await produits.findById(pid))?.stockTotalKg, 0);

    expect(
      () => factures.creerFacture(
        clientNom: 'Client',
        credit: false,
        lignes: [
          LigneFactureInput(
            produitId: pid,
            produitNom: 'Produit catalogue',
            quantite: 1,
            prixUnitaire: 100,
          ),
        ],
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('stock insuffisant lève AppException', () async {
    final pid = await creerProduitAvecLot(
      code: 'P3',
      nom: 'Congele',
      stock: 1,
      prixAchat: 300,
      prixVente: 600,
    );

    expect(
      () => factures.creerFacture(
        clientNom: 'Test',
        credit: false,
        lignes: [
          LigneFactureInput(
            produitId: pid,
            produitNom: 'Congele',
            quantite: 5,
            prixUnitaire: 600,
            prixAchat: 300,
          ),
        ],
      ),
      throwsA(anything),
    );
  });
}
