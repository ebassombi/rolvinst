import 'package:coldroom_erp_pro/core/services/seoais_v4_service.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = createTestDb());
  tearDown(() => db.close());

  test('MetaLearningEngine ajuste un poids agent depuis l historique', () async {
    await MultiAgentSociety(db).ensureProfiles();
    await db.customStatement("INSERT INTO ai_decision_memory(decision_id, agent_id, summary, prediction, actual, success_score) VALUES('d1','AnalystAgent','ok',1,1,.9)");
    final changes = await MetaLearningEngine(db).adjustAgentWeights();
    expect(changes.any((c) => c.contains('AnalystAgent')), isTrue);
  });

  test('SelfOptimizationEngine sélectionne le modèle local le moins coûteux/erroné', () async {
    final selected = await SelfOptimizationEngine(db).selectBestModel();
    expect(selected, 'weighted_moving_average');
  });

  test('DynamicRuleRewriter versionne et désactive une règle faible', () async {
    await db.customStatement("INSERT INTO ai_adaptive_rules(rule_key, version, condition_text, action_text, performance_score) VALUES('r',1,'IF x','THEN y',.2)");
    final changes = await DynamicRuleRewriter(db).rewritePoorRules();
    expect(changes, isNotEmpty);
    final rows = await db.customSelect("SELECT COUNT(*) c FROM ai_adaptive_rules WHERE rule_key='r'").getSingle();
    expect(rows.read<int>('c'), 2);
  });

  test('vente réelle alimente la mémoire et déclenche un ajustement mesurable', () async {
    final produits = ProduitRepository(db);
    final factures = FactureRepository(db, produits);
    final id = await produits.create(const ProduitsCompanion(code: Value('AI'), nom: Value('Poulet AI'), prixVente: Value(2000), prixAchat: Value(1000)));
    await db.into(db.lotsStock).insert(LotsStockCompanion.insert(produitId: id, reference: 'AI-LOT', quantiteInitiale: 10, quantiteRestante: 10, prixUnitaire: 1000, coutReelUnitaire: const Value(1000), kgVracRestant: const Value(10), prixDetailKg: const Value(2000)));
    await db.customStatement("INSERT INTO ai_decision_memory(decision_id, agent_id, summary, prediction) VALUES('pending','AnalystAgent','avant vente',2000)");
    await factures.creerFacture(credit: false, lignes: [LigneFactureInput(produitId: id, produitNom: 'Poulet AI', quantite: 1, prixUnitaire: 0)]);
    await MemoryEvolutionCore(db).observeLatestSaleOutcome();
    final changes = await MetaLearningEngine(db).adjustAgentWeights();
    expect(changes.any((c) => c.contains('AnalystAgent')), isTrue);
  });
}
