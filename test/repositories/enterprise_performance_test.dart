import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:coldroom_erp_pro/core/services/predictive_service.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/pagination.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/stats_repository.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = createTestDb());
  tearDown(() => db.close());

  test('les agrégats journaliers suivent vente, marge et dépense', () async {
    final produitId = await db.into(db.produits).insert(
      const ProduitsCompanion(
        code: Value('ENT-1'),
        nom: Value('Poulet Enterprise'),
        stock: Value(100),
        prixAchat: Value(500),
        prixVente: Value(800),
      ),
    );
    final factureId = await db.into(db.factures).insert(
      FacturesCompanion(
        numero: const Value('ENT-F-1'),
        total: const Value(1600),
        paye: const Value(1600),
        statut: const Value('payee'),
        date: Value(DateTime.now()),
      ),
    );
    await db.into(db.lignesFacture).insert(
      LignesFactureCompanion(
        factureId: Value(factureId),
        produitId: Value(produitId),
        produitNom: const Value('Poulet Enterprise'),
        quantite: const Value(2),
        prixUnitaire: const Value(800),
        prixAchat: const Value(500),
        total: const Value(1600),
      ),
    );
    await db.into(db.depenses).insert(
      DepensesCompanion(
        libelle: const Value('Électricité'),
        montant: const Value(100),
        date: Value(DateTime.now()),
      ),
    );

    final kpis = await StatsRepository(db).kpis(
      from: DateTime.now().subtract(const Duration(days: 1)),
      to: DateTime.now().add(const Duration(days: 1)),
    );
    expect(kpis.chiffreAffaires, 1600);
    expect(kpis.beneficeFacture, 600);
    expect(kpis.beneficeEncaisse, 600);
    expect(kpis.depenses, 100);
    expect(kpis.factures, 1);
  });

  test('la pagination repository est plafonnée à 50 lignes', () async {
    for (var i = 0; i < 55; i++) {
      await db.into(db.factures).insert(
        FacturesCompanion(
          numero: Value('PAGE-$i'),
          total: const Value(1),
          date: Value(DateTime(2026, 1, 1).add(Duration(minutes: i))),
        ),
      );
    }
    final repository = FactureRepository(db, ProduitRepository(db));
    final page = await repository.watchPage(const PageRequest(size: 500)).first;
    expect(page, hasLength(50));
    expect(page.first.numero, 'PAGE-54');
  });

  test('SQLite utilise l index composite facture statut-date', () async {
    final plan = await db.customSelect(
      "EXPLAIN QUERY PLAN SELECT * FROM factures WHERE statut = 'payee' ORDER BY date DESC LIMIT 50",
    ).get();
    final detail = plan.map((row) => row.data.values.join(' ')).join('\n');
    expect(detail, contains('idx_factures_statut_date'));
  });

  test('le moteur prédictif limite son résultat à 50 produits', () async {
    for (var i = 0; i < 60; i++) {
      await db.into(db.produits).insert(
        ProduitsCompanion(code: Value('P-$i'), nom: Value('Produit $i')),
      );
    }
    final rows = await PredictiveService(db).previsions(limite: 500);
    expect(rows, hasLength(50));
  });
}
