import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/rapport_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late RapportRepository repo;

  setUp(() {
    db = createTestDb();
    repo = RapportRepository(db);
  });

  tearDown(() => db.close());

  test('snapshot vide retourne zéros', () async {
    final snapshot = await repo.snapshotFinancier();

    expect(snapshot['ventes'], 0);
    expect(snapshot['nb_factures'], 0);
    expect(snapshot['benefice_encaisse'], 0);
    expect(snapshot['benefice_facture'], 0);
  });

  test('pertes par motif agrège', () async {
    await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P'), nom: Value('P')),
        );
    await db.into(db.pertes).insert(
          const PertesCompanion(
            produitId: Value(1),
            produitNom: Value('P'),
            quantite: Value(1),
            valeur: Value(100),
            motif: Value('casse'),
          ),
        );

    final repartition = await repo.pertesParMotif();
    expect(repartition.single.valeur, 100);
  });
}
