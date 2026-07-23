import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/printing/printer_service.dart';
import '../../core/services/mass_export_service.dart';
import '../../core/services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../data/repositories/facture_repository.dart';
import '../../data/repositories/rapport_repository.dart';
import 'journal_caisse_screen.dart';
import 'rapport_mensuel_screen.dart';
import 'bilan_annuel_screen.dart';
import '../../shared/widgets/app_drawer.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class RapportsScreen extends ConsumerStatefulWidget {
  const RapportsScreen({super.key});

  @override
  ConsumerState<RapportsScreen> createState() => _RapportsScreenState();
}

class _RapportsScreenState extends ConsumerState<RapportsScreen> {
  int _revision = 0;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(rapportRepositoryProvider);
    final now = DateTime.now();
    final from = now.subtract(const Duration(days: 30));

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Theme(
      data: AppTheme.dark,
      child: Scaffold(
      drawer: const AppDrawer(),
      bottomNavigationBar: const AppBottomNav(),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF050505), Color(0xFF12100F), Color(0xFF050505)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 26),
            children: [
              _ReportsHeader(onRefresh: () => setState(() => _revision++)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JournalCaisseScreen())),
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('Journal de caisse du jour + stock & pertes'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RapportMensuelScreen())),
                  icon: const Icon(Icons.calendar_view_month),
                  label: const Text('Compte de résultat + fiche de stock mensuelle'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BilanAnnuelScreen())),
                  icon: const Icon(Icons.account_balance),
                  label: const Text('Bilan annuel + tableau de rentabilité'),
                ),
              ),
              const SizedBox(height: 18),
              _PeriodSelector(from: from, to: now),
              const SizedBox(height: 18),
              _JsonExportPanel(ref: ref),
              const SizedBox(height: 18),
              _RapportCard(
                title: 'Ventes des 30 derniers jours',
                icon: Icons.trending_up,
                accent: AppTheme.successOnDark,
                child: FutureBuilder<List<VenteJour>>(
                  future: repo.ventes30Jours(revision: _revision),
                  builder: (context, snapshot) {
                    final data = snapshot.data ?? [];
                    return LineChart(
                      LineChartData(
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        gridData: const FlGridData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            isCurved: true,
                            color: AppTheme.primaryOnDark,
                            barWidth: 4,
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                colors: [
                                  AppTheme.primaryOnDark.withValues(alpha: .28),
                                  AppTheme.primaryOnDark.withValues(alpha: 0),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                            spots: [
                              for (var i = 0; i < data.length; i++)
                                FlSpot(i.toDouble(), data[i].total),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              _RapportCard(
                title: 'Mois courant : Ventes / Achats / Pertes',
                icon: Icons.bar_chart,
                accent: AppTheme.infoOnDark,
                child: FutureBuilder<SyntheseMensuelle>(
                  future: repo.syntheseMois(revision: _revision),
                  builder: (context, snapshot) {
                    final data = snapshot.data ?? const SyntheseMensuelle(ventes: 0, achats: 0, pertes: 0);
                    return BarChart(
                      BarChartData(
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        gridData: const FlGridData(show: false),
                        barGroups: [
                          BarChartGroupData(x: 0, barRods: [BarChartRodData(toY: data.ventes, color: AppTheme.successOnDark)]),
                          BarChartGroupData(x: 1, barRods: [BarChartRodData(toY: data.achats, color: AppTheme.amber)]),
                          BarChartGroupData(x: 2, barRods: [BarChartRodData(toY: data.pertes, color: AppTheme.dangerOnDark)]),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              _RapportCard(
                title: 'Répartition des pertes par motif',
                icon: Icons.warning_amber,
                accent: AppTheme.dangerOnDark,
                child: FutureBuilder<List<PerteMotif>>(
                  future: repo.pertesParMotif(),
                  builder: (context, snapshot) {
                    final data = snapshot.data ?? [];
                    if (data.isEmpty) {
                      return const Center(child: Text('Aucune perte'));
                    }
                    return PieChart(
                      PieChartData(
                        sections: [
                          for (final entry in data)
                            PieChartSectionData(value: entry.valeur, title: entry.motif),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              _RecentInvoices(ref: ref),
              const SizedBox(height: 14),
              _PdfButton(
                icon: Icons.today,
                title: 'Rapport journalier',
                subtitle: 'PDF imprimable pour la journée',
                onTap: () => _gen(ref, 1, 'journalier'),
              ),
              _PdfButton(
                icon: Icons.calendar_view_week,
                title: 'Rapport hebdomadaire',
                subtitle: 'Synthèse PDF des 7 derniers jours',
                onTap: () => _gen(ref, 7, 'hebdomadaire'),
              ),
              _PdfButton(
                icon: Icons.calendar_month,
                title: 'Rapport mensuel',
                subtitle: 'Clôture PDF et indicateurs mensuels',
                onTap: () => _gen(ref, 30, 'mensuel'),
              ),
            ],
          ),
        ),
      ),
    )));
  }

  Future<void> _gen(WidgetRef ref, int jours, String type) async {
    final snapshot = await ref.read(rapportRepositoryProvider).snapshotFinancier(
          from: DateTime.now().subtract(Duration(days: jours)),
          to: DateTime.now(),
        );
    await PdfService.imprimerRapport('Rapport $type — ColdRoom ERP Pro', [
      ['Période', snapshot['periode']],
      ['Chiffre d\'affaires', Fmt.m(snapshot['ventes'])],
      ['Achats', Fmt.m(snapshot['achats'])],
      ['Pertes', Fmt.m(snapshot['pertes'])],
      ['Dépenses', Fmt.m(snapshot['depenses'])],
      ['Bénéfice encaissé', Fmt.m(snapshot['benefice_encaisse'])],
      ['Bénéfice facturé', Fmt.m(snapshot['benefice_facture'])],
      ['Résultat net', Fmt.m(snapshot['benefice'])],
      ['Marge (%)', '${(snapshot['marge_pct'] as num).toStringAsFixed(2)}%'],
      ['Valeur du stock', Fmt.m(snapshot['valeur_stock'])],
      ['Nb factures', '${snapshot['nb_factures']}'],
      ['Panier moyen', Fmt.m(snapshot['panier_moyen'])],
    ]);
  }
}

class _ReportsHeader extends StatelessWidget {
  final VoidCallback onRefresh;

  const _ReportsHeader({required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Builder(
          builder: (context) => _RoundIconButton(
            icon: Icons.menu,
            onTap: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Text(
            'Rapports',
            style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900),
          ),
        ),
        Badge(
          label: const Text('4'),
          child: _RoundIconButton(icon: Icons.notifications, onTap: onRefresh),
        ),
      ],
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  final DateTime from;
  final DateTime to;

  const _PeriodSelector({required this.from, required this.to});

  @override
  Widget build(BuildContext context) {
    return _GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          const Icon(Icons.calendar_month, color: AppTheme.primaryOnDark),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Période: ${Fmt.d(from)} → ${Fmt.d(to)}',
              style: const TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          const Icon(Icons.keyboard_arrow_down, color: Colors.white),
        ],
      ),
    );
  }
}

class _JsonExportPanel extends StatelessWidget {
  final WidgetRef ref;

  const _JsonExportPanel({required this.ref});

  @override
  Widget build(BuildContext context) {
    return _GlassPanel(
      highlighted: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              _GlowIcon(icon: Icons.data_object, color: AppTheme.primaryOnDark),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Export JSON des données',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Jour, semaine, mois ou année au choix',
                      style: TextStyle(color: Colors.white60, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _JsonExportButton(label: 'Jour', period: ExportPeriod.day, ref: ref),
              _JsonExportButton(label: 'Semaine', period: ExportPeriod.week, ref: ref),
              _JsonExportButton(label: 'Mois', period: ExportPeriod.month, ref: ref),
              _JsonExportButton(label: 'Année', period: ExportPeriod.year, ref: ref),
            ],
          ),
        ],
      ),
    );
  }
}

class _JsonExportButton extends StatelessWidget {
  final String label;
  final ExportPeriod period;
  final WidgetRef ref;

  const _JsonExportButton({required this.label, required this.period, required this.ref});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppTheme.ctaGradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryOnDark.withValues(alpha: .34),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => _export(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.download, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _export(BuildContext context) async {
    try {
      final file = await ref.read(massExportServiceProvider).exportJsonFile(period: period);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Export JSON ColdRoom ERP Pro — ${period.label}',
      );
      if (context.mounted) showSuccess(context, 'Export JSON généré : ${file.path}');
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export JSON impossible : $error')),
        );
      }
    }
  }
}

class _RecentInvoices extends StatelessWidget {
  final WidgetRef ref;

  const _RecentInvoices({required this.ref});

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(factureRepositoryProvider);
    return _RapportCard(
      title: 'Historique factures : réimpression, PDF et partage',
      icon: Icons.receipt_long,
      accent: AppTheme.amber,
      child: StreamBuilder(
        stream: repo.watchAll(),
        builder: (context, snapshot) {
          final factures = snapshot.data ?? const [];
          if (factures.isEmpty) {
            return const Center(child: Text('Aucune facture enregistrée'));
          }
          return ListView.separated(
            itemCount: factures.length,
            separatorBuilder: (_, __) => Divider(height: 1, color: Colors.white.withValues(alpha: .08)),
            itemBuilder: (context, index) {
              final facture = factures[index];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  facture.numero,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                  '${facture.clientNom ?? 'Client comptoir'} · ${Fmt.dt(facture.date)}',
                  style: const TextStyle(color: Colors.white60),
                ),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    IconButton(
                      tooltip: 'Réimprimer ticket',
                      icon: const Icon(Icons.local_printshop, color: AppTheme.amber),
                      onPressed: () => _reprintThermal(context, ref, facture.id),
                    ),
                    IconButton(
                      tooltip: 'Exporter PDF',
                      icon: const Icon(Icons.picture_as_pdf, color: AppTheme.dangerOnDark),
                      onPressed: () => _openPdf(ref, facture.id),
                    ),
                    IconButton(
                      tooltip: 'Partager',
                      icon: const Icon(Icons.share, color: AppTheme.infoOnDark),
                      onPressed: () => _sharePdf(ref, facture.id),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _reprintThermal(BuildContext context, WidgetRef ref, int factureId) async {
    final data = await _invoicePayload(ref, factureId);
    final printResult = await ref.read(printerServiceProvider).printThermalIfAvailable(
          numero: data.numero,
          entreprise: 'ColdRoom ERP Pro',
          telephone: '',
          client: data.client,
          date: data.date,
          lignes: data.printerLines,
          total: data.total,
        );
    if (context.mounted) showSuccess(context, printResult.message);
  }

  Future<void> _openPdf(WidgetRef ref, int factureId) async {
    final data = await _invoicePayload(ref, factureId);
    await PdfService.imprimerFacture(
      numero: data.numero,
      client: data.client,
      lignes: data.pdfLines,
      total: data.total,
    );
  }

  Future<void> _sharePdf(WidgetRef ref, int factureId) async {
    final data = await _invoicePayload(ref, factureId);
    await PdfService.partagerFacture(
      numero: data.numero,
      client: data.client,
      lignes: data.pdfLines,
      total: data.total,
    );
  }

  Future<_InvoicePayload> _invoicePayload(WidgetRef ref, int factureId) async {
    final repo = ref.read(factureRepositoryProvider);
    final facture = await repo.findById(factureId);
    if (facture == null) throw StateError('Facture introuvable');
    final lignes = await repo.lignesFacture(factureId);
    return _InvoicePayload(
      numero: facture.numero,
      client: facture.clientNom ?? 'Client comptoir',
      date: facture.date,
      total: facture.total,
      printerLines: lignes
          .map(
            (line) => PrinterReceiptLine(
              nom: line.produitNom,
              quantite: line.quantite,
              prixUnitaire: line.prixUnitaire,
              total: line.total,
            ),
          )
          .toList(),
      pdfLines: lignes
          .map(
            (line) => {
              'nom': line.produitNom,
              'qte': line.quantite,
              'pu': line.prixUnitaire,
              'total': line.total,
            },
          )
          .toList(),
    );
  }
}

class _InvoicePayload {
  final String numero;
  final String client;
  final DateTime date;
  final double total;
  final List<PrinterReceiptLine> printerLines;
  final List<Map<String, dynamic>> pdfLines;

  const _InvoicePayload({
    required this.numero,
    required this.client,
    required this.date,
    required this.total,
    required this.printerLines,
    required this.pdfLines,
  });
}

class _RapportCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final Widget child;

  const _RapportCard({
    required this.title,
    required this.icon,
    required this.accent,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return _GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _GlowIcon(icon: icon, color: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(height: 220, child: child),
        ],
      ),
    );
  }
}

class _PdfButton extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _PdfButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _GlassPanel(
        padding: EdgeInsets.zero,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: _GlowIcon(icon: icon, color: AppTheme.primaryOnDark),
          title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
          subtitle: Text(subtitle, style: const TextStyle(color: Colors.white60)),
          trailing: const Icon(Icons.picture_as_pdf, color: AppTheme.primaryOnDark),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;

  const _GlassPanel({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: highlighted
              ? [const Color(0x663D2117), const Color(0x33221916)]
              : [Colors.white.withValues(alpha: .075), Colors.white.withValues(alpha: .035)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppTheme.primaryOnDark.withValues(alpha: highlighted ? .48 : .28)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryOnDark.withValues(alpha: highlighted ? .20 : .10),
            blurRadius: 32,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _GlowIcon extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _GlowIcon({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color.withValues(alpha: .40), color.withValues(alpha: .10)]),
        border: Border.all(color: color.withValues(alpha: .55)),
        boxShadow: [BoxShadow(color: color.withValues(alpha: .25), blurRadius: 20)],
      ),
      child: Icon(icon, color: color, size: 25),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: .08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppTheme.primaryOnDark.withValues(alpha: .24)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 54,
          height: 54,
          child: Icon(icon, color: Colors.white, size: 28),
        ),
      ),
    );
  }
}
