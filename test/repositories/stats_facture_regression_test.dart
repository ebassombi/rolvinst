import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/stats_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late FactureRepository factures;
  late StatsRepository stats;

  setUp(() {
    db = createTestDb();
    produits = ProduitRepository(db);
    factures = FactureRepository(db, produits);
    stats = StatsRepository(db);
  });

  tearDown(() => db.close());

  Future<int> seed({String code = 'P', double stock = 100}) async {
    final id = await produits.create(ProduitsCompanion.insert(
      code: code,
      nom: 'Poulet $code',
      prixVente: const Value(2000),
      prixAchat: const Value(1000),
      poidsParCarton: const Value(10),
      prix10kg: const Value(20000),
    ));
    await db.into(db.lotsStock).insert(LotsStockCompanion.insert(
      produitId: id,
      reference: 'LOT-$code',
      quantiteInitiale: stock,
      quantiteRestante: stock,
      prixUnitaire: 1000,
      coutReelUnitaire: const Value(1000),
      formatPackKg: const Value(10),
      nbCartonsInitial: const Value(10),
      nbCartonsRestant: const Value(10),
      kgVracRestant: Value(stock),
      prixGrosPack: const Value(20000),
      prixDetailKg: const Value(2000),
    ));
    return id;
  }

  Future<EnterpriseKpis> allKpis() => stats.kpis(from: DateTime(2000), to: DateTime(2100));

  test('vente total initial zéro répercute le total final sans double comptage', () async {
    final id = await seed();
    final numero = await factures.creerFacture(credit: false, remise: 10, tva: 20, lignes: [
      LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 2, prixUnitaire: 0),
    ]);
    final facture = await factures.findByNumero(numero);
    expect(facture!.total, 4320); // 2 kg * prix lot 2000, remise 10%, TVA 20%.
    expect(facture.paye, 4320);
    final kpis = await allKpis();
    expect(kpis.chiffreAffaires, 4320);
    expect(kpis.factures, 1);
    expect(kpis.beneficeFacture, 1600);
    expect(kpis.beneficeEncaisse, 1600);
  });

  test('deux ventes successives cumulent CA et nombre exacts', () async {
    final id = await seed();
    await factures.creerFacture(credit: false, lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 1, prixUnitaire: 0)]);
    await factures.creerFacture(credit: false, lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 3, prixUnitaire: 0)]);
    final kpis = await allKpis();
    expect(kpis.chiffreAffaires, 8000);
    expect(kpis.factures, 2);
  });

  test('vente crédit puis encaissement ne duplique pas le CA', () async {
    final id = await seed();
    final clientId = await db.into(db.clients).insert(
      const ClientsCompanion(nom: Value('Client crédit')),
    );
    final numero = await factures.creerFacture(
      clientId: clientId,
      clientNom: 'Client crédit',
      credit: true,
      lignes: [
        LigneFactureInput(
          produitId: id,
          produitNom: 'Poulet',
          quantite: 1,
          prixUnitaire: 0,
        ),
      ],
    );
    var kpis = await allKpis();
    expect(kpis.chiffreAffaires, 2000);
    expect(kpis.beneficeFacture, 1000);
    expect(kpis.beneficeEncaisse, 0);
    await factures.encaisserCredit((await factures.findByNumero(numero))!.id, 2000, 'especes');
    kpis = await allKpis();
    expect(kpis.chiffreAffaires, 2000);
    expect(kpis.beneficeEncaisse, 1000);
  });

  test('annulation retire facture des KPI actifs', () async {
    final id = await seed();
    final numero = await factures.creerFacture(credit: false, lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 1, prixUnitaire: 0)]);
    await factures.annulerFacture((await factures.findByNumero(numero))!.id);
    final kpis = await allKpis();
    expect(kpis.chiffreAffaires, 0);
    expect(kpis.factures, 0);
    expect(kpis.beneficeFacture, 0);
  });

  test('assurerInitialisees reconstruit les historiques incohérents', () async {
    final id = await seed();
    await factures.creerFacture(credit: false, lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 2, prixUnitaire: 0)]);
    await db.customStatement('UPDATE stats_journalieres SET chiffre_affaires = 1, factures_count = 99');
    await stats.assurerInitialisees();
    final kpis = await allKpis();
    expect(kpis.chiffreAffaires, 4000);
    expect(kpis.factures, 1);
  });

  test('auto-réparation convertit une ancienne date facture en millisecondes', () async {
    final id = await seed();
    final numero = await factures.creerFacture(credit: false, lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 1, prixUnitaire: 0)]);
    final facture = await factures.findByNumero(numero);
    final seconds = facture!.date.millisecondsSinceEpoch ~/ 1000;
    await db.customStatement('UPDATE factures SET date = ? WHERE id = ?', [seconds * 1000, facture.id]);
    await db.customStatement('DELETE FROM stats_journalieres');
    await stats.reparerCoherence();
    final raw = await db.customSelect('SELECT date FROM factures WHERE id = ?', variables: [Variable(facture.id)]).getSingle();
    expect(raw.read<int>('date'), seconds);
    final kpis = await stats.kpis(from: DateTime(2000), to: DateTime(2100));
    expect(kpis.chiffreAffaires, 2000);
    expect(kpis.factures, 1);
  });

  test('auto-réparation conserve une date facture déjà en secondes', () async {
    final id = await seed();
    final numero = await factures.creerFacture(credit: false, lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet', quantite: 1, prixUnitaire: 0)]);
    final facture = await factures.findByNumero(numero);
    final seconds = facture!.date.millisecondsSinceEpoch ~/ 1000;
    await stats.reparerCoherence();
    final raw = await db.customSelect('SELECT date FROM factures WHERE id = ?', variables: [Variable(facture.id)]).getSingle();
    expect(raw.read<int>('date'), seconds);
  });

}
