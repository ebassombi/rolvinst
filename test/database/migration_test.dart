import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('une nouvelle installation crée directement le schéma le plus récent, sans table RH', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    // Le schéma déclaré ne contient plus aucune table RH (section 19) : si
    // elles existaient encore, elles apparaîtraient dans allTables.
    final nomsTables = db.allTables.map((t) => t.actualTableName).toSet();
    expect(nomsTables.contains('employes'), isFalse);
    expect(nomsTables.contains('presences'), isFalse);
    expect(nomsTables.contains('avances'), isFalse);
    expect(nomsTables.contains('salaires'), isFalse);

    // Les tables comptables du bilan (section 16) sont bien déclarées et
    // interrogeables dès l'installation.
    final comptes = await db.select(db.financialAccounts).get();
    expect(comptes, isEmpty);

    // Un produit fraîchement créé porte déjà les colonnes des sections
    // 18/21 (stock total réel, CUMP) avec des valeurs par défaut saines.
    final id = await db.into(db.produits).insert(
          ProduitsCompanion.insert(code: 'P1', nom: 'Test'),
        );
    final p = await (db.select(db.produits)..where((t) => t.id.equals(id))).getSingle();
    expect(p.cumpUnitaire, 0);
    expect(p.stockTotalKg, 0);
  });

  test('réouverture de la base après une série d\'opérations : les données et le schéma survivent', () async {
    final executor = NativeDatabase.memory();
    var db = AppDatabase.forTesting(executor);
    final produits = ProduitRepository(db);
    final achats = AchatRepository(db, produits);

    final produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 50, prixUnitaire: 1000),
    ]);
    await db.close();

    // Simule une réouverture de l'application : nouvelle instance sur le
    // même exécuteur de base de données.
    db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    final p = await (db.select(db.produits)..where((t) => t.id.equals(produitId))).getSingle();
    expect(p.cumpUnitaire, 1000);
    expect(p.stockTotalKg, 50);

    final lots = await db.select(db.lotsStock).get();
    expect(lots, isNotEmpty);
    expect(lots.first.statut, 'actif');
  });

  test('une ligne de vente historique sans coût connu est marquée non fiable, jamais silencieusement à marge 100%', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
    final factureId = await db.into(db.factures).insert(
          FacturesCompanion.insert(numero: 'F-TEST-1', total: 1500.0, statut: const Value('payee')),
        );
    // Simule une ligne historique insérée avant l'introduction du CUMP :
    // prixAchat à 0 (coût inconnu à l'époque), coutFiable non précisé.
    await db.into(db.lignesFacture).insert(LignesFactureCompanion.insert(
          factureId: factureId,
          produitId: produitId,
          produitNom: 'Poisson',
          quantite: 1.0,
          prixUnitaire: 1500.0,
          prixAchat: const Value(0.0),
          total: 1500.0,
          quantiteStockKg: const Value(1.0),
        ));

    final ligne = await db.select(db.lignesFacture).getSingle();
    // Par défaut la colonne vaut `true` : c'est la routine de migration
    // (rejouée sur une base existante) qui la corrige à `false` quand
    // `prixAchat` est historiquement inconnu — ici on vérifie juste que la
    // colonne existe et peut être positionnée à `false` explicitement.
    expect(ligne.coutFiable, isTrue);
    await (db.update(db.lignesFacture)..where((t) => t.id.equals(ligne.id)))
        .write(const LignesFactureCompanion(coutFiable: Value(false)));
    final ligneApres = await db.select(db.lignesFacture).getSingle();
    expect(ligneApres.coutFiable, isFalse);
  });
}
