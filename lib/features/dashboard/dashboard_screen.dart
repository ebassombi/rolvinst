import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/utils/formatters.dart';
import '../../data/repositories/rapport_repository.dart';
import '../../data/repositories/stats_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _repairing = false;
  int _revision = 0;

  Future<void> _refresh() async {
    setState(() => _repairing = true);
    try {
      await ref.read(statsRepositoryProvider).reparerCoherence();
      if (mounted) setState(() => _revision++);
    } finally {
      if (mounted) setState(() => _repairing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final stream = ref.watch(statsRepositoryProvider).watchDashboardSnapshot(from: start, to: start.add(const Duration(days: 1)));
    return Scaffold(
      bottomNavigationBar: const AppBottomNav(),
      body: SafeArea(
        child: StreamBuilder<Map<String, dynamic>>(
          stream: stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _DashboardError(error: snapshot.error!, onRetry: _refresh);
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data!;
            final resultNet = (data['benefice_facture'] as num).toDouble() -
                (data['pertes'] as num).toDouble() -
                (data['depenses'] as num).toDouble();
            return RefreshIndicator(
              onRefresh: _refresh,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final columns = width >= 1180 ? 4 : width >= 700 ? 2 : 1;
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(width >= 900 ? 28 : 16, 16, width >= 900 ? 28 : 16, 28),
                    children: [
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1320),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _Header(
                                repairing: _repairing,
                                onRefresh: _refresh,
                                onHome: () => context.go('/'),
                              ),
                              const SizedBox(height: 18),
                              GridView.count(
                                crossAxisCount: columns,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                childAspectRatio: columns == 1 ? 2.7 : 1.65,
                                children: [
                                  _MetricCard(label: 'Chiffre d’affaires du jour', value: Fmt.m(data['ventes']), icon: Icons.trending_up_rounded, tone: _MetricTone.primary),
                                  _MetricCard(label: 'Résultat net du jour', value: Fmt.m(resultNet), icon: Icons.account_balance_wallet_rounded, tone: resultNet >= 0 ? _MetricTone.success : _MetricTone.danger),
                                  _MetricCard(label: 'Valeur actuelle du stock', value: Fmt.m(data['valeur_stock']), icon: Icons.inventory_2_rounded, tone: _MetricTone.info),
                                  _MetricCard(label: 'Pertes du jour', value: Fmt.m(data['pertes']), icon: Icons.warning_amber_rounded, tone: _MetricTone.danger),
                                ],
                              ),
                              const SizedBox(height: 16),
                              if (width >= 960)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(flex: 7, child: _SevenDaysChart(revision: _revision)),
                                    const SizedBox(width: 16),
                                    Expanded(flex: 4, child: _AlertsPanel(data: data)),
                                  ],
                                )
                              else ...[
                                _SevenDaysChart(revision: _revision),
                                const SizedBox(height: 16),
                                _AlertsPanel(data: data),
                              ],
                              const SizedBox(height: 16),
                              _OperationalSummary(data: data),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.repairing, required this.onRefresh, required this.onHome});
  final bool repairing;
  final VoidCallback onRefresh;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 520;
        return Row(
          children: [
            IconButton.filledTonal(tooltip: 'Accueil', onPressed: onHome, icon: const Icon(Icons.home_rounded)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tableau de bord',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  Text('Indicateurs du ${Fmt.d(DateTime.now())}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ),
            ),
            if (compact)
              IconButton.filledTonal(
                tooltip: repairing ? 'Vérification en cours' : 'Actualiser',
                onPressed: repairing ? null : onRefresh,
                icon: repairing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded),
              )
            else
              FilledButton.tonalIcon(
                onPressed: repairing ? null : onRefresh,
                icon: repairing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded),
                label: Text(repairing ? 'Vérification' : 'Actualiser'),
              ),
          ],
        );
      },
    );
  }
}

enum _MetricTone { primary, success, danger, info }

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value, required this.icon, required this.tone});
  final String label;
  final String value;
  final IconData icon;
  final _MetricTone tone;

  Color _color(ColorScheme scheme) {
    switch (tone) {
      case _MetricTone.success:
        return Colors.green.shade700;
      case _MetricTone.danger:
        return scheme.error;
      case _MetricTone.info:
        return Colors.indigo.shade600;
      case _MetricTone.primary:
        return scheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _color(theme.colorScheme);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, color: color)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SevenDaysChart extends ConsumerWidget {
  const _SevenDaysChart({required this.revision});
  final int revision;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ventes des 7 derniers jours', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('Évolution du chiffre d’affaires', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 18),
            SizedBox(
              height: 250,
              child: FutureBuilder<List<VenteJour>>(
                future: ref.watch(rapportRepositoryProvider).ventes7Jours(revision: revision),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                  final values = snapshot.data!;
                  final maximum = values.fold<double>(0, (max, item) => item.total > max ? item.total : max);
                  return BarChart(
                    BarChartData(
                      maxY: maximum <= 0 ? 1 : maximum * 1.2,
                      alignment: BarChartAlignment.spaceAround,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (value, meta) {
                              final index = value.toInt();
                              if (index < 0 || index >= values.length) return const SizedBox.shrink();
                              final date = values[index].date;
                              return Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text('${date.day}/${date.month}', style: theme.textTheme.labelSmall),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (var index = 0; index < values.length; index++)
                          BarChartGroupData(
                            x: index,
                            barRods: [
                              BarChartRodData(
                                toY: values[index].total,
                                width: 18,
                                color: theme.colorScheme.primary,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                              ),
                            ],
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertsPanel extends StatelessWidget {
  const _AlertsPanel({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final low = (data['produits_alerte_stock'] as int?) ?? 0;
    final expired = (data['produits_perimes'] as int?) ?? 0;
    final items = <_AlertItem>[
      if (low > 0) _AlertItem('$low produit(s) sous le seuil d’alerte', Icons.inventory_2_outlined, Theme.of(context).colorScheme.error),
      if (expired > 0) _AlertItem('$expired produit(s) périmé(s) ou proches', Icons.event_busy_rounded, Colors.orange.shade800),
      if (low == 0 && expired == 0) _AlertItem('Aucune alerte critique', Icons.verified_rounded, Colors.green.shade700),
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Alertes opérationnelles', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            ...items.map(
              (item) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: item.color.withValues(alpha: .09), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [Icon(item.icon, color: item.color), const SizedBox(width: 12), Expanded(child: Text(item.text, style: const TextStyle(fontWeight: FontWeight.w700)))]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OperationalSummary extends StatelessWidget {
  const _OperationalSummary({required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Wrap(
          spacing: 24,
          runSpacing: 16,
          children: [
            _SummaryItem(label: 'Factures du jour', value: '${data['nb_factures']}', icon: Icons.receipt_long_rounded),
            _SummaryItem(label: 'Marge facturée', value: Fmt.m(data['benefice_facture']), icon: Icons.show_chart_rounded),
            _SummaryItem(label: 'Dépenses du jour', value: Fmt.m(data['depenses']), icon: Icons.payments_outlined),
            _SummaryItem(label: 'Achats du jour', value: Fmt.m(data['achats']), icon: Icons.shopping_cart_outlined),
          ],
        ),
      ),
    );
  }
}

class _SummaryItem extends StatelessWidget {
  const _SummaryItem({required this.label, required this.value, required this.icon});
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 250,
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: TextStyle(color: theme.colorScheme.onSurfaceVariant)), Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))])),
        ],
      ),
    );
  }
}

class _AlertItem {
  const _AlertItem(this.text, this.icon, this.color);
  final String text;
  final IconData icon;
  final Color color;
}

class _DashboardError extends StatelessWidget {
  const _DashboardError({required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: Theme.of(context).colorScheme.error, size: 48),
              const SizedBox(height: 12),
              Text('$error', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Réessayer')),
            ],
          ),
        ),
      );
}
