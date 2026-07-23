import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/analytique_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late AnalytiqueRepository repository;

  setUp(() {
    db = createTestDb();
    repository = AnalytiqueRepository(db);
  });

  tearDown(() => db.close());

  test('sépare bénéfice encaissé et bénéfice facturé', () async {
    final produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Produit')),
        );
    final payeeId = await db.into(db.factures).insert(
          const FacturesCompanion(
            numero: Value('F1'),
            total: Value(2000),
            paye: Value(2000),
            statut: Value('payee'),
          ),
        );
    final creditId = await db.into(db.factures).insert(
          const FacturesCompanion(
            numero: Value('F2'),
            total: Value(3000),
            statut: Value('credit'),
          ),
        );
    for (final factureId in [payeeId, creditId]) {
      await db.into(db.lignesFacture).insert(
            LignesFactureCompanion(
              factureId: Value(factureId),
              produitId: Value(produitId),
              produitNom: const Value('Produit'),
              quantite: const Value(1),
              prixUnitaire: Value(factureId == payeeId ? 2000 : 3000),
              prixAchat: const Value(1000),
              total: Value(factureId == payeeId ? 2000 : 3000),
            ),
          );
    }

    expect(await repository.beneficeEncaisse(), 1000);
    expect(await repository.beneficeFacture(), 3000);
  });

  test('signale un coût manquant sans fabriquer de bénéfice', () async {
    final produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P2'), nom: Value('Sans coût')),
        );
    final factureId = await db.into(db.factures).insert(
          const FacturesCompanion(
            numero: Value('F3'),
            total: Value(5000),
            paye: Value(5000),
            statut: Value('payee'),
          ),
        );
    await db.into(db.lignesFacture).insert(
          LignesFactureCompanion(
            factureId: Value(factureId),
            produitId: Value(produitId),
            produitNom: const Value('Sans coût'),
            quantite: const Value(1),
            prixUnitaire: const Value(5000),
            prixAchat: const Value(0),
            total: const Value(5000),
          ),
        );

    final produit = (await repository.ventesParProduit()).single;
    expect(produit.coutDisponible, isFalse);
    expect(produit.chiffreAffairesSansCout, 5000);
    expect(await repository.beneficeEncaisse(), 0);
  });
}
