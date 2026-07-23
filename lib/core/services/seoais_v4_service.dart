import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';
import '../../data/repositories/rapport_repository.dart';
import 'predictive_service.dart';

class AIInsight {
  final String summary;
  final List<String> findings;
  final List<String> adaptiveLearnings;
  final List<String> risks;
  final List<String> recommendations;
  final double confidence;
  final String finalDecision;

  const AIInsight({
    required this.summary,
    required this.findings,
    required this.adaptiveLearnings,
    required this.risks,
    required this.recommendations,
    required this.confidence,
    required this.finalDecision,
  });
}

class AgentOpinion {
  final String agentId;
  final String finding;
  final String recommendation;
  final double confidence;
  const AgentOpinion(this.agentId, this.finding, this.recommendation, this.confidence);
}

class MultiAgentSociety {
  static const agents = ['AnalystAgent', 'PredictorAgent', 'RiskDetectorAgent', 'StrategyAgent'];
  final AppDatabase db;
  MultiAgentSociety(this.db);

  Future<void> ensureProfiles() async {
    for (final agent in agents) {
      await db.customStatement(
        'INSERT OR IGNORE INTO ai_agent_profiles(agent_id, weight, confidence) VALUES(?, 1, .5)',
        [agent],
      );
    }
  }

  Future<List<AgentOpinion>> deliberate(Map<String, dynamic> snapshot, List<PrevisionProduit> previsions) {
    final payload = {
      'ventes': (snapshot['ventes'] as num? ?? 0).toDouble(),
      'marge': (snapshot['marge_pct'] as num? ?? 0).toDouble(),
      'alertes': snapshot['produits_alerte_stock'] as int? ?? 0,
      'ruptures': previsions.where((p) => (p.joursAvantRupture ?? 999) <= 7).length,
    };
    return compute(_agentCompute, payload);
  }
}

List<AgentOpinion> _agentCompute(Map<String, dynamic> p) {
  final ventes = p['ventes'] as double;
  final marge = p['marge'] as double;
  final alertes = p['alertes'] as int;
  final ruptures = p['ruptures'] as int;
  return [
    AgentOpinion('AnalystAgent', 'CA final facturé: ${ventes.toStringAsFixed(0)} FCFA.', marge < 15 ? 'Revoir les coûts et remises.' : 'Maintenir la stratégie marge.', marge >= 15 ? .78 : .62),
    AgentOpinion('PredictorAgent', '$ruptures produit(s) avec risque de rupture ≤ 7 jours.', ruptures > 0 ? 'Prioriser le réassort FIFO.' : 'Surveiller la vélocité hebdomadaire.', ruptures == 0 ? .72 : .66),
    AgentOpinion('RiskDetectorAgent', '$alertes alerte(s) stock détectée(s).', alertes > 0 ? 'Commander les références critiques.' : 'Aucun risque stock immédiat.', alertes == 0 ? .75 : .7),
    AgentOpinion('StrategyAgent', 'Marge nette estimée ${marge.toStringAsFixed(1)}%.', ventes > 0 ? 'Optimiser les packs 10/15 kg à forte rotation.' : 'Créer une première vente de référence.', .68),
  ];
}

class CouncilConsensusEngine {
  final AppDatabase db;
  CouncilConsensusEngine(this.db);

  Future<AIInsight> decide(List<AgentOpinion> opinions, List<String> learnings) async {
    final rows = await db.customSelect('SELECT agent_id, weight FROM ai_agent_profiles').get();
    final weights = {for (final r in rows) r.read<String>('agent_id'): r.read<double>('weight')};
    var weighted = 0.0, total = 0.0;
    for (final opinion in opinions) {
      final w = weights[opinion.agentId] ?? 1.0;
      weighted += opinion.confidence * w;
      total += w;
    }
    final confidence = total == 0 ? .5 : weighted / total;
    final risks = opinions.where((o) => o.agentId.contains('Risk') || o.finding.contains('rupture')).map((o) => o.finding).toList();
    return AIInsight(
      summary: 'SEOAIS v4 — consensus local de ${opinions.length} agents.',
      findings: opinions.map((o) => '${o.agentId}: ${o.finding}').toList(),
      adaptiveLearnings: learnings,
      risks: risks,
      recommendations: opinions.map((o) => o.recommendation).toSet().toList(),
      confidence: confidence.clamp(0, 1),
      finalDecision: confidence >= .7 ? 'Appliquer les recommandations prioritaires.' : 'Surveiller et collecter plus de données avant action majeure.',
    );
  }
}

class MetaLearningEngine {
  final AppDatabase db;
  MetaLearningEngine(this.db);

  Future<List<String>> adjustAgentWeights() async {
    final rows = await db.customSelect('SELECT agent_id, AVG(COALESCE(success_score, .5)) score FROM ai_decision_memory WHERE agent_id IS NOT NULL AND success_score IS NOT NULL GROUP BY agent_id').get();
    final out = <String>[];
    for (final row in rows) {
      final agent = row.read<String>('agent_id');
      final score = row.read<double>('score');
      final current = await db.customSelect('SELECT COALESCE(weight, 1.0) w FROM ai_agent_profiles WHERE agent_id = ?', variables: [Variable(agent)]).getSingleOrNull();
      final before = current?.read<double>('w') ?? 1.0;
      final after = (before * .7 + (0.5 + score) * .3).clamp(.2, 2.0);
      if ((after - before).abs() > .001) {
        await db.customStatement('INSERT OR REPLACE INTO ai_agent_profiles(agent_id, weight, confidence, updated_at) VALUES(?, ?, ?, CAST(strftime(\'%s\',\'now\') AS INTEGER) * 1000)', [agent, after, score]);
        await db.customStatement('INSERT INTO ai_learning_audit(target_type, target_id, before_value, after_value, reason) VALUES(?,?,?,?,?)', ['agent_weight', agent, before.toString(), after.toString(), 'score historique ${score.toStringAsFixed(3)}']);
        out.add('$agent: ${before.toStringAsFixed(2)} → ${after.toStringAsFixed(2)}');
      }
    }
    return out;
  }
}

class SelfOptimizationEngine {
  final AppDatabase db;
  SelfOptimizationEngine(this.db);

  Future<String> selectBestModel() async {
    const defaults = {'weighted_moving_average': .35, 'simple_regression': .55, 'seasonal_naive': .65};
    for (final e in defaults.entries) {
      await db.customStatement('INSERT OR IGNORE INTO ai_model_performance(model_id, error_score, compute_cost) VALUES(?,?,?)', [e.key, e.value, e.key == 'simple_regression' ? 2.0 : 1.0]);
    }
    final rows = await db.customSelect('SELECT model_id, error_score, compute_cost FROM ai_model_performance WHERE enabled = 1 ORDER BY (error_score + compute_cost * .05) ASC').get();
    for (final row in rows.skip(1)) {
      if (row.read<double>('error_score') > .8) {
        await db.customStatement('UPDATE ai_model_performance SET enabled = 0 WHERE model_id = ?', [row.read<String>('model_id')]);
      }
    }
    return rows.isEmpty ? 'weighted_moving_average' : rows.first.read<String>('model_id');
  }
}

class DynamicRuleRewriter {
  final AppDatabase db;
  DynamicRuleRewriter(this.db);

  Future<List<String>> rewritePoorRules() async {
    await db.customStatement("INSERT OR IGNORE INTO ai_adaptive_rules(id, rule_key, version, condition_text, action_text, performance_score) VALUES(1, 'stock_risk', 1, 'IF rupture_days <= 7', 'THEN reorder_fifo_stock', .5)");
    final rows = await db.customSelect('SELECT * FROM ai_adaptive_rules WHERE active = 1 AND performance_score < .4').get();
    final out = <String>[];
    for (final r in rows) {
      final id = r.read<int>('id');
      final key = r.read<String>('rule_key');
      final version = r.read<int>('version');
      await db.customStatement('UPDATE ai_adaptive_rules SET active = 0 WHERE id = ?', [id]);
      final condition = r.read<String>('condition_text');
      final action = r.read<String>('action_text');
      await db.customStatement('INSERT INTO ai_adaptive_rules(rule_key, version, condition_text, action_text, performance_score, active, parent_id) VALUES(?,?,?,?,?,?,?)', [key, version + 1, '$condition AND confidence >= 0.6', action, .55, 1, id]);
      await db.customStatement('INSERT INTO ai_learning_audit(target_type, target_id, before_value, after_value, reason) VALUES(?,?,?,?,?)', ['rule', '$id', 'v$version active', 'v${version + 1} active', 'réécriture performance basse']);
      out.add('$key réécrite v$version → v${version + 1}');
    }
    return out;
  }
}

class MemoryEvolutionCore {
  final AppDatabase db;
  MemoryEvolutionCore(this.db);

  Future<void> rememberDecision(AIInsight insight, {String agentId = 'CouncilConsensus'}) async {
    final id = 'seoais-${DateTime.now().microsecondsSinceEpoch}-${math.Random().nextInt(9999)}';
    await db.customStatement('INSERT INTO ai_decision_memory(decision_id, agent_id, summary, prediction) VALUES(?,?,?,?)', [id, agentId, insight.summary, insight.confidence]);
  }

  Future<void> observeLatestSaleOutcome() async {
    final row = await db.customSelect("SELECT total FROM factures WHERE statut IN ('payee','credit') ORDER BY date DESC LIMIT 1").getSingleOrNull();
    if (row == null) return;
    final total = row.read<double>('total');
    await db.customStatement('UPDATE ai_decision_memory SET actual = ?, success_score = 1.0 - MIN(1.0, ABS(prediction - ?) / CASE WHEN ? <= 0 THEN 1 ELSE ? END), resolved_at = CAST(strftime(\'%s\',\'now\') AS INTEGER) * 1000 WHERE success_score IS NULL', [total, total, total, total]);
  }
}

class OrchestratorMetaCore {
  final AppDatabase db;
  OrchestratorMetaCore(this.db);

  Future<AIInsight> run() async {
    final society = MultiAgentSociety(db);
    await society.ensureProfiles();
    await MemoryEvolutionCore(db).observeLatestSaleOutcome();
    final learnings = <String>[];
    learnings.addAll(await MetaLearningEngine(db).adjustAgentWeights());
    learnings.add('Modèle actif: ${await SelfOptimizationEngine(db).selectBestModel()}');
    learnings.addAll(await DynamicRuleRewriter(db).rewritePoorRules());
    final snapshot = await RapportRepository(db).snapshotFinancier();
    final previsions = await PredictiveService(db).previsions(limite: 20);
    final opinions = await society.deliberate(snapshot, previsions);
    final insight = await CouncilConsensusEngine(db).decide(opinions, learnings);
    await MemoryEvolutionCore(db).rememberDecision(insight);
    return insight;
  }
}

final orchestratorMetaCoreProvider = Provider<OrchestratorMetaCore>((ref) => OrchestratorMetaCore(ref.watch(databaseProvider)));
