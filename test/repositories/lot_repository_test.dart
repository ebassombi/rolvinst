import 'package:coldroom_erp_pro/core/exceptions/app_exception.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/lot_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late LotRepository lots;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    lots = LotRepository(db);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('FIFO'), nom: Value('Poisson')),
        );
  });

  tearDown(() => db.close());

  Future<void> ajouterLot(double quantite, double prix, DateTime date) =>
      db.into(db.lotsStock).insert(
            LotsStockCompanion(
              produitId: Value(produitId),
              reference: Value('LOT-${date.millisecondsSinceEpoch}'),
              quantiteInitiale: Value(quantite),
              quantiteRestante: Value(quantite),
              prixUnitaire: Value(prix),
              coutReelUnitaire: Value(prix),
              formatPackKg: const Value(10),
              nbCartonsInitial: const Value(0),
              nbCartonsRestant: const Value(0),
              kgVracRestant: Value(quantite),
              prixGrosPack: const Value(25000),
              prixDetailKg: const Value(1000),
              dateEntree: Value(date),
            ),
          );

  test('consomme entièrement le lot le plus ancien', () async {
    await ajouterLot(10, 500, DateTime(2026, 1, 1));
    await ajouterLot(10, 800, DateTime(2026, 2, 1));

    final cout = await db.transaction(
      () => lots.consommerLotsFIFO(
        produitId: produitId,
        quantite: 10,
        coutEstime: 650,
      ),
    );
    final actifs = await db.select(db.lotsStock).get();

    expect(cout.coutMoyenReel, 500);
    expect(actifs[0].quantiteRestante, 0);
    expect(actifs[1].quantiteRestante, 10);
  });

  test('calcule un coût pondéré lors du passage entre deux lots', () async {
    await ajouterLot(5, 500, DateTime(2026, 1, 1));
    await ajouterLot(10, 800, DateTime(2026, 2, 1));

    final cout = await db.transaction(
      () => lots.consommerLotsFIFO(
        produitId: produitId,
        quantite: 10,
        coutEstime: 700,
      ),
    );

    expect(cout.coutTotal, 6500);
    expect(cout.coutMoyenReel, 650);
  });

  test('rejette si les lots FIFO sont insuffisants', () async {
    await ajouterLot(2, 500, DateTime(2026, 1, 1));

    expect(
      () => db.transaction(
        () => lots.consommerLotsFIFO(
          produitId: produitId,
          quantite: 5,
          coutEstime: 700,
        ),
      ),
      throwsA(isA<AppException>().having(
        (e) => e.code,
        'code',
        'lot.stock_insuffisant',
      )),
    );
  });

  test('ouverture carton transfère le format exact dans le détail', () async {
    final lotId = await db.into(db.lotsStock).insert(
      LotsStockCompanion(
        produitId: Value(produitId), reference: const Value('LOT-OPEN'), quantiteInitiale: const Value(62), quantiteRestante: const Value(62), prixUnitaire: const Value(1000),
        formatPackKg: const Value(15), nbCartonsInitial: const Value(4), nbCartonsRestant: const Value(4), kgVracRestant: const Value(2), prixGrosPack: const Value(35000), prixDetailKg: const Value(3000),
      ),
    );

    await lots.ouvrirCartons(lotId: lotId, nbCartons: 1);
    final lot = await (db.select(db.lotsStock)..where((l) => l.id.equals(lotId))).getSingle();

    expect(lot.nbCartonsRestant, 3);
    expect(lot.kgVracRestant, 17);
  });

  test('une perte en carton retire uniquement le format sélectionné', () async {
    final lot10 = await db.into(db.lotsStock).insert(
      LotsStockCompanion(
        produitId: Value(produitId),
        reference: const Value('LOT-10KG'),
        quantiteInitiale: const Value(20),
        quantiteRestante: const Value(20),
        prixUnitaire: const Value(700),
        formatPackKg: const Value(10),
        nbCartonsInitial: const Value(2),
        nbCartonsRestant: const Value(2),
        kgVracRestant: const Value(0),
      ),
    );
    final lot15 = await db.into(db.lotsStock).insert(
      LotsStockCompanion(
        produitId: Value(produitId),
        reference: const Value('LOT-15KG'),
        quantiteInitiale: const Value(30),
        quantiteRestante: const Value(30),
        prixUnitaire: const Value(800),
        formatPackKg: const Value(15),
        nbCartonsInitial: const Value(2),
        nbCartonsRestant: const Value(2),
        kgVracRestant: const Value(0),
      ),
    );

    await lots.enregistrerPerteCartonsFIFO(
      produitId: produitId,
      nbCartons: 1,
      formatCartonKg: 15,
    );

    final format10 = await (db.select(db.lotsStock)..where((lot) => lot.id.equals(lot10))).getSingle();
    final format15 = await (db.select(db.lotsStock)..where((lot) => lot.id.equals(lot15))).getSingle();
    expect(format10.nbCartonsRestant, 2);
    expect(format10.quantiteRestante, 20);
    expect(format15.nbCartonsRestant, 1);
    expect(format15.quantiteRestante, 15);
    expect(format15.quantitePerdue, 15);
  });

  test('crée des lignes consommations_lots immuables', () async {
    final factureId = await db.into(db.factures).insert(
          const FacturesCompanion(
            numero: Value('F-FIFO-1'),
            total: Value(1000),
            statut: Value('payee'),
          ),
        );
    await ajouterLot(10, 500, DateTime(2026, 1, 1));

    await db.transaction(
      () => lots.consommerLotsFIFO(
        produitId: produitId,
        quantite: 4,
        coutEstime: 0,
        venteId: factureId,
      ),
    );

    final consommations = await db.select(db.consommationsLots).get();
    expect(consommations, hasLength(1));
    expect(consommations.first.quantite, 4);
    expect(consommations.first.coutUnitaire, 500);
    expect(consommations.first.coutTotal, 2000);
  });
}
