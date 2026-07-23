import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/analytique_repository.dart';
import '../../shared/widgets/app_drawer.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import 'notifiers/analytique_notifier.dart';

class AnalytiqueScreen extends ConsumerStatefulWidget {
  const AnalytiqueScreen({super.key});

  @override
  ConsumerState<AnalytiqueScreen> createState() => _AnalytiqueScreenState();
}

class _AnalytiqueScreenState extends ConsumerState<AnalytiqueScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(analytiqueNotifierProvider.notifier).charger());
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(analytiqueNotifierProvider);
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('📊 Analytique & IA'),
          actions: [
            IconButton(
              tooltip: 'Exporter tableau de bord PDF',
              onPressed: state.chargement ? null : () => _exporterDashboardPdf(state),
              icon: const Icon(Icons.picture_as_pdf),
            ),
            IconButton(
              tooltip: 'Actualiser',
              onPressed: state.chargement
                  ? null
                  : () => ref.read(analytiqueNotifierProvider.notifier).charger(),
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(icon: Icon(Icons.inventory_2_outlined), text: 'Produits'),
              Tab(icon: Icon(Icons.schedule), text: 'Horaires'),
              Tab(icon: Icon(Icons.calendar_view_week), text: 'Jours'),
              Tab(icon: Icon(Icons.emoji_events_outlined), text: 'Top / Flop'),
              Tab(icon: Icon(Icons.auto_awesome), text: 'IA Prédictive'),
            ],
          ),
        ),
        drawer: const AppDrawer(),
      bottomNavigationBar: const AppBottomNav(),
        body: _contenu(state),
      ),
    );
  }


  Future<void> _exporterDashboardPdf(AnalytiqueState state) async {
    var exportState = state;
    if (exportState.prediction == null && !exportState.predictionEnCours) {
      await ref.read(analytiqueNotifierProvider.notifier).genererPrediction();
      exportState = ref.read(analytiqueNotifierProvider);
    }
    await PdfService.imprimerTableauBordAnalytique(
      produits: exportState.produits,
      horaires: exportState.horaires,
      jours: exportState.jours,
      classements: exportState.classements,
      contexte: exportState.contexte,
      prediction: exportState.prediction,
    );
  }

  Widget _contenu(AnalytiqueState state) {
    if (state.chargement) return const Center(child: CircularProgressIndicator());
    if (state.erreur != null && state.produits.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppTheme.danger, size: 48),
              const SizedBox(height: 12),
              Text(state.erreur!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => ref.read(analytiqueNotifierProvider.notifier).charger(),
                icon: const Icon(Icons.refresh),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );
    }
    return TabBarView(
      children: [
        _ProduitsTab(produits: state.produits),
        _HorairesTab(horaires: state.horaires),
        _JoursTab(jours: state.jours),
        _TopFlopTab(classements: state.classements),
        _PredictionTab(state: state),
      ],
    );
  }
}

class _ProduitsTab extends StatelessWidget {
  final List<ProduitAnalytique> produits;
  const _ProduitsTab({required this.produits});

  @override
  Widget build(BuildContext context) {
    if (produits.isEmpty) return const _EtatVide(message: 'Aucune vente à analyser.');
    final top = produits.take(8).toList();
    final maxY = top.fold<double>(0, (max, produit) => math.max(max, produit.chiffreAffaires));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _TitreSection(
          titre: 'Chiffre d’affaires par produit',
          sousTitre: 'Top 8 sur les 90 derniers jours',
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 280,
          child: BarChart(
            BarChartData(
              maxY: maxY == 0 ? 1 : maxY * 1.15,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: AppTheme.primary.withValues(alpha: .12), strokeWidth: 1),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 48,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      if (index < 0 || index >= top.length) return const SizedBox.shrink();
                      return SideTitleWidget(
                        axisSide: meta.axisSide,
                        child: SizedBox(
                          width: 54,
                          child: Text(
                            top[index].nom,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 10),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var index = 0; index < top.length; index++)
                  BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: top[index].chiffreAffaires,
                        color: AppTheme.primary,
                        width: 20,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const _TitreSection(titre: 'Détail des performances'),
        const SizedBox(height: 8),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Produit')),
                DataColumn(label: Text('Qté'), numeric: true),
                DataColumn(label: Text('CA'), numeric: true),
                DataColumn(label: Text('Bénéfice'), numeric: true),
                DataColumn(label: Text('Marge'), numeric: true),
              ],
              rows: produits
                  .map(
                    (produit) => DataRow(
                      cells: [
                        DataCell(Text(produit.nom)),
                        DataCell(Text(produit.quantite.toStringAsFixed(1))),
                        DataCell(Text(Fmt.m(produit.chiffreAffaires))),
                        DataCell(
                          Text(
                            produit.coutDisponible
                                ? Fmt.m(produit.benefice)
                                : 'Non calculable',
                            style: TextStyle(
                              color: !produit.coutDisponible
                                  ? AppTheme.warning
                                  : produit.benefice >= 0
                                      ? AppTheme.success
                                      : AppTheme.danger,
                            ),
                          ),
                        ),
                        DataCell(Text(produit.coutDisponible
                            ? '${produit.margePct.toStringAsFixed(1)}%'
                            : 'Coût manquant')),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
      ],
    );
  }
}

class _HorairesTab extends StatelessWidget {
  final List<VenteHoraire> horaires;
  const _HorairesTab({required this.horaires});

  @override
  Widget build(BuildContext context) {
    final actives = horaires.where((horaire) => horaire.chiffreAffaires > 0).toList();
    if (actives.isEmpty) return const _EtatVide(message: 'Aucune plage horaire disponible.');
    final plages = <_PlageHoraire>[
      _plage('Matin', 6, 11),
      _plage('Midi', 12, 14),
      _plage('Après-midi', 15, 18),
      _plage('Soir', 19, 23),
    ];
    final maxY = horaires.fold<double>(0, (max, item) => math.max(max, item.chiffreAffaires));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _TitreSection(
          titre: 'Activité par heure',
          sousTitre: 'Identifiez les heures de pointe et adaptez les équipes',
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 280,
          child: LineChart(
            LineChartData(
              minX: 0,
              maxX: 23,
              minY: 0,
              maxY: maxY == 0 ? 1 : maxY * 1.15,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                drawVerticalLine: false,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: AppTheme.primary.withValues(alpha: .12), strokeWidth: 1),
              ),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 3,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      axisSide: meta.axisSide,
                      child: Text('${value.toInt()}h', style: const TextStyle(fontSize: 10)),
                    ),
                  ),
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: horaires
                      .map((horaire) => FlSpot(horaire.heure.toDouble(), horaire.chiffreAffaires))
                      .toList(),
                  color: AppTheme.primary,
                  barWidth: 4,
                  isCurved: true,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    color: AppTheme.primary.withValues(alpha: .15),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 300,
            childAspectRatio: 1.8,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemCount: plages.length,
          itemBuilder: (context, index) {
            final plage = plages[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(plage.nom, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(Fmt.m(plage.ca), style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                    Text('⭐ ${plage.produitStar}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  _PlageHoraire _plage(String nom, int debut, int fin) {
    final lignes = horaires.where((horaire) => horaire.heure >= debut && horaire.heure <= fin).toList();
    final ca = lignes.fold<double>(0, (somme, ligne) => somme + ligne.chiffreAffaires);
    final stars = lignes.where((ligne) => ligne.chiffreAffaires > 0).toList()
      ..sort((a, b) => b.chiffreAffaires.compareTo(a.chiffreAffaires));
    return _PlageHoraire(
      nom: '$nom ($debut h–$fin h)',
      ca: ca,
      produitStar: stars.isEmpty ? 'Aucune vente' : stars.first.produitStar,
    );
  }
}

class _JoursTab extends StatelessWidget {
  final List<VenteJourSemaine> jours;
  const _JoursTab({required this.jours});

  @override
  Widget build(BuildContext context) {
    if (jours.every((jour) => jour.chiffreAffaires == 0)) {
      return const _EtatVide(message: 'Aucune vente hebdomadaire disponible.');
    }
    final tries = [...jours]..sort((a, b) => b.chiffreAffaires.compareTo(a.chiffreAffaires));
    final meilleur = tries.first;
    final actifs = tries.where((jour) => jour.chiffreAffaires > 0).toList();
    final pire = actifs.isEmpty ? tries.last : actifs.last;
    final maxY = meilleur.chiffreAffaires;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _TitreSection(
          titre: 'Semaine commerciale',
          sousTitre: 'Chiffre d’affaires consolidé par jour',
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 280,
          child: BarChart(
            BarChartData(
              maxY: maxY == 0 ? 1 : maxY * 1.15,
              borderData: FlBorderData(show: false),
              gridData: const FlGridData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (value, meta) {
                      final index = value.toInt();
                      if (index < 0 || index >= jours.length) return const SizedBox.shrink();
                      return SideTitleWidget(axisSide: meta.axisSide, child: Text(jours[index].libelle));
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var index = 0; index < jours.length; index++)
                  BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: jours[index].chiffreAffaires,
                        color: jours[index].jour == meilleur.jour
                            ? AppTheme.success
                            : jours[index].jour == pire.jour
                                ? AppTheme.danger
                                : AppTheme.primary,
                        width: 24,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: _ResumeCard(
                icon: Icons.trending_up,
                titre: 'Meilleur jour',
                valeur: meilleur.libelle,
                detail: Fmt.m(meilleur.chiffreAffaires),
                couleur: AppTheme.success,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _ResumeCard(
                icon: Icons.trending_down,
                titre: 'Jour le plus faible',
                valeur: pire.libelle,
                detail: Fmt.m(pire.chiffreAffaires),
                couleur: AppTheme.danger,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _TopFlopTab extends StatelessWidget {
  final ClassementAnalytique classements;
  const _TopFlopTab({required this.classements});

  @override
  Widget build(BuildContext context) {
    if (classements.topChiffreAffaires.isEmpty) {
      return const _EtatVide(message: 'Les classements apparaîtront après les premières ventes.');
    }
    final totalTop = classements.topChiffreAffaires.fold<double>(0, (somme, produit) => somme + produit.chiffreAffaires);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _TitreSection(titre: 'Podium du chiffre d’affaires'),
        const SizedBox(height: 12),
        SizedBox(
          height: 220,
          child: PieChart(
            PieChartData(
              centerSpaceRadius: 42,
              sectionsSpace: 3,
              sections: [
                for (var index = 0; index < classements.topChiffreAffaires.length; index++)
                  PieChartSectionData(
                    value: classements.topChiffreAffaires[index].chiffreAffaires,
                    color: [AppTheme.primary, AppTheme.success, AppTheme.warning][index],
                    radius: 72,
                    title: totalTop == 0
                        ? '0%'
                        : '${(classements.topChiffreAffaires[index].chiffreAffaires / totalTop * 100).toStringAsFixed(0)}%',
                    titleStyle: const TextStyle(fontWeight: FontWeight.bold),
                  ),
              ],
            ),
          ),
        ),
        _ClassementSection(
          titre: '🏆 Top chiffre d’affaires',
          produits: classements.topChiffreAffaires,
          valeur: (produit) => Fmt.m(produit.chiffreAffaires),
        ),
        _ClassementSection(
          titre: '📦 Top quantité',
          produits: classements.topQuantite,
          valeur: (produit) => '${produit.quantite.toStringAsFixed(1)} unités',
        ),
        _ClassementSection(
          titre: '💰 Top bénéfice',
          produits: classements.topBenefice,
          valeur: (produit) => Fmt.m(produit.benefice),
        ),
        _ClassementSection(
          titre: '⚠️ Flop chiffre d’affaires',
          produits: classements.flopChiffreAffaires,
          valeur: (produit) => Fmt.m(produit.chiffreAffaires),
          danger: true,
        ),
      ],
    );
  }
}

class _PredictionTab extends ConsumerWidget {
  final AnalytiqueState state;
  const _PredictionTab({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prediction = state.prediction;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _TitreSection(
          titre: 'Prévisions commerciales à 7 jours',
          sousTitre: 'Ollama analyse les produits, horaires, jours et marges. Un calcul local prend le relais hors connexion.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: state.predictionEnCours
              ? null
              : () => ref.read(analytiqueNotifierProvider.notifier).genererPrediction(),
          icon: state.predictionEnCours
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.auto_awesome),
          label: Text(state.predictionEnCours ? 'Analyse en cours…' : 'Générer les prévisions'),
        ),
        if (state.predictionEnCours) ...[
          const SizedBox(height: 12),
          const Text('Le modèle local peut prendre jusqu’à 90 secondes.', textAlign: TextAlign.center),
        ],
        if (prediction != null) ...[
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        prediction.genereeParOllama ? Icons.smart_toy : Icons.offline_bolt,
                        color: prediction.genereeParOllama ? AppTheme.primary : AppTheme.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          prediction.genereeParOllama
                              ? 'Analyse Ollama • ${prediction.modele}'
                              : 'Prévision hors ligne',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  Text(prediction.resume),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _TitreSection(titre: 'Prévisions quotidiennes'),
          ...prediction.previsions7Jours.map(
            (ligne) => Card(
              child: ListTile(
                leading: const Icon(Icons.calendar_today, color: AppTheme.primary),
                title: Text(ligne),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const _TitreSection(titre: 'Recommandations'),
          ...prediction.recommandations.map(
            (recommandation) => Card(
              child: ListTile(
                leading: const Icon(Icons.lightbulb_outline, color: AppTheme.success),
                title: Text(recommandation),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TitreSection extends StatelessWidget {
  final String titre;
  final String? sousTitre;
  const _TitreSection({required this.titre, this.sousTitre});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titre, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          if (sousTitre != null) ...[
            const SizedBox(height: 3),
            Text(sousTitre!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      );
}

class _EtatVide extends StatelessWidget {
  final String message;
  const _EtatVide({required this.message});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.query_stats, size: 64, color: AppTheme.primary),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

class _ResumeCard extends StatelessWidget {
  final IconData icon;
  final String titre;
  final String valeur;
  final String detail;
  final Color couleur;

  const _ResumeCard({
    required this.icon,
    required this.titre,
    required this.valeur,
    required this.detail,
    required this.couleur,
  });

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Icon(icon, color: couleur),
              const SizedBox(height: 6),
              Text(titre, textAlign: TextAlign.center),
              Text(valeur, style: TextStyle(color: couleur, fontSize: 20, fontWeight: FontWeight.bold)),
              Text(detail, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

class _ClassementSection extends StatelessWidget {
  final String titre;
  final List<ProduitAnalytique> produits;
  final String Function(ProduitAnalytique) valeur;
  final bool danger;

  const _ClassementSection({
    required this.titre,
    required this.produits,
    required this.valeur,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(top: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titre, style: const TextStyle(fontWeight: FontWeight.bold)),
              const Divider(),
              for (var index = 0; index < produits.length; index++)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: danger ? AppTheme.danger : AppTheme.primary,
                    child: Text(
                      danger ? '!' : ['🥇', '🥈', '🥉'][index],
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  title: Text(produits[index].nom),
                  trailing: Text(
                    valeur(produits[index]),
                    style: TextStyle(
                      color: danger ? AppTheme.danger : AppTheme.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
}

class _PlageHoraire {
  final String nom;
  final double ca;
  final String produitStar;

  const _PlageHoraire({
    required this.nom,
    required this.ca,
    required this.produitStar,
  });
}
