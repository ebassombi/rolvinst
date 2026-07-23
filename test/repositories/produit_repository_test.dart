import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository repo;

  setUp(() {
    db = createTestDb();
    repo = ProduitRepository(db);
  });

  tearDown(() => db.close());

  test('créer puis retrouver par id', () async {
    final id = await repo.create(
      const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson')),
    );

    final produit = await repo.findById(id);
    expect(produit, isNotNull);
    expect(produit!.nom, 'Poisson');
  });

  test('mettre à jour stock', () async {
    final id = await repo.create(
      const ProduitsCompanion(
        code: Value('P2'),
        nom: Value('Poulet'),
      ),
    );

    await repo.ajusterStock(id, 3, 'ajustement', 'T');

    final produit = await repo.findById(id);
    expect(produit, isNotNull);
    expect(produit!.stock, 3);
    expect(produit.stockTotalKg, 3);
    final lots = await (db.select(db.lotsStock)
          ..where((lot) => lot.produitId.equals(id)))
        .get();
    expect(lots.fold<double>(0, (sum, lot) => sum + lot.quantiteRestante), 3);
  });

  test('ajustement négatif consomme les lots et ne laisse pas le cache diverger', () async {
    final id = await repo.create(
      const ProduitsCompanion(
        code: Value('P2B'),
        nom: Value('Stock FEFO'),
        prixAchat: Value(500),
        prixVente: Value(900),
      ),
    );

    await repo.ajusterStock(id, 10, 'approvisionnement', 'ENTREE-1');
    await repo.ajusterStock(id, -4, 'ajustement', 'CORR-1');

    final produit = await repo.findById(id);
    expect(produit!.stockTotalKg, 6);
    final lot = await (db.select(db.lotsStock)
          ..where((row) => row.produitId.equals(id)))
        .getSingle();
    expect(lot.quantiteRestante, 6);
    expect(lot.quantitePerdue, 4);
  });

  test('watchEnAlerte ignore le catalogue seul puis émet après approvisionnement', () async {
    final id = await repo.create(
      const ProduitsCompanion(
        code: Value('P3'),
        nom: Value('Alerte'),
        seuilAlerte: Value(2),
      ),
    );

    expect(await repo.watchEnAlerte().first, isEmpty);
    await repo.ajusterStock(id, 3, 'approvisionnement', 'ENTREE-2');
    await repo.ajusterStock(id, -2, 'vente', 'SORTIE-1');

    final items = await repo.watchEnAlerte().first;
    expect(items.map((e) => e.nom), contains('Alerte'));
  });

  test('supprimer retourne null', () async {
    final id = await repo.create(
      const ProduitsCompanion(code: Value('P4'), nom: Value('Del')),
    );

    await repo.delete(id);

    expect(await repo.findById(id), isNull);
  });
}
