import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/database/database.dart';
import '../../data/repositories/financial_accounts_repository.dart';
import '../../data/repositories/rapport_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class BilanAnnuelScreen extends ConsumerStatefulWidget {
  const BilanAnnuelScreen({super.key});
  @override
  ConsumerState<BilanAnnuelScreen> createState() => _BilanAnnuelScreenState();
}

class _BilanAnnuelScreenState extends ConsumerState<BilanAnnuelScreen> with SingleTickerProviderStateMixin {
  int _annee = DateTime.now().year;
  late final TabController _tabs = TabController(length: 3, vsync: this);
  int _revision = 0;

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }


  Future<void> _imprimerBilan() async {
    try {
      final b = await ref.read(rapportRepositoryProvider).bilanAnnuel(_annee);
      await PdfService.imprimerRapport(
        'Bilan annuel $_annee',
        [
          const ['Section', 'Rubrique', 'Montant'],
          ...b.actif.map((l) => ['Actif', l.libelle, Fmt.m(l.montant)]),
          ['Actif', 'TOTAL ACTIF', Fmt.m(b.totalActif)],
          ...b.passif.map((l) => ['Passif', l.libelle, Fmt.m(l.montant)]),
          ['Passif', 'TOTAL PASSIF', Fmt.m(b.totalPassif)],
          ['Contrôle', 'Écart', Fmt.m(b.ecart)],
        ],
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Impression impossible : $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(rapportRepositoryProvider);
    final comptes = ref.watch(financialAccountsRepositoryProvider);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => setState(() => _annee--)),
          Expanded(child: Text('Bilan $_annee', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: _annee >= DateTime.now().year ? null : () => setState(() => _annee++)),
        ]),
        actions: [
          IconButton(
            tooltip: 'Imprimer le bilan',
            onPressed: _imprimerBilan,
            icon: const Icon(Icons.print_outlined),
          ),
        ],
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Bilan'), Tab(text: 'Rentabilité'), Tab(text: 'Comptes')]),
      ),
      bottomNavigationBar: const AppBottomNav(),
      body: TabBarView(controller: _tabs, children: [
        FutureBuilder<BilanAnnuel>(
          key: ValueKey('bilan-$_annee-$_revision'),
          future: repo.bilanAnnuel(_annee),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final b = snap.data!;
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (!b.equilibre)
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppTheme.danger.withValues(alpha: .1), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    const Icon(Icons.error_outline, color: AppTheme.danger),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Le bilan n\'est pas équilibré : écart de ${Fmt.m(b.ecart)}. '
                        '${b.ecart > 0 ? 'L\'actif dépasse le passif + capitaux propres — vérifiez les comptes Caisse/Banque/Mobile Money ou le résultat cumulé.' : 'Le passif + capitaux propres dépasse l\'actif — vérifiez les dettes, emprunts ou apports saisis.'}',
                        style: const TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                  ]),
                ),
              _BilanColonne(titre: 'Actif', lignes: b.actif, total: b.totalActif),
              const SizedBox(height: 14),
              _BilanColonne(titre: 'Passif & capitaux propres', lignes: b.passif, total: b.totalPassif),
            ]);
          },
        ),
        FutureBuilder<List<RentabiliteMois>>(
          future: repo.tableauRentabiliteAnnuel(_annee),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final lignes = snap.data!;
            if (lignes.isEmpty) return Center(child: Text('Aucune donnée pour cette année', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)));
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Mois')), DataColumn(label: Text('CA')), DataColumn(label: Text('CRMV')),
                  DataColumn(label: Text('Marge')), DataColumn(label: Text('Pertes')), DataColumn(label: Text('Dépenses')),
                  DataColumn(label: Text('Résultat')), DataColumn(label: Text('Croiss.')), DataColumn(label: Text('Marge %')),
                  DataColumn(label: Text('Perte %')), DataColumn(label: Text('Stock')), DataColumn(label: Text('Créances')), DataColumn(label: Text('Dettes')),
                ],
                rows: lignes.map((l) => DataRow(cells: [
                      DataCell(Text('${l.mois}')),
                      DataCell(Text(Fmt.m(l.ca))),
                      DataCell(Text(Fmt.m(l.crmv))),
                      DataCell(Text(Fmt.m(l.margeBrute))),
                      DataCell(Text(Fmt.m(l.pertes))),
                      DataCell(Text(Fmt.m(l.depenses))),
                      DataCell(Text(Fmt.m(l.resultatNet), style: TextStyle(color: l.resultatNet >= 0 ? AppTheme.success : AppTheme.danger, fontWeight: FontWeight.w700))),
                      DataCell(Text(l.croissanceMensuellePct == null ? '—' : '${l.croissanceMensuellePct!.toStringAsFixed(1)}%')),
                      DataCell(Text('${l.tauxMargePct.toStringAsFixed(1)}%')),
                      DataCell(Text('${l.tauxPertePct.toStringAsFixed(1)}%')),
                      DataCell(Text(Fmt.m(l.valeurStock))),
                      DataCell(Text(Fmt.m(l.creances))),
                      DataCell(Text(Fmt.m(l.dettes))),
                    ]))
                    .toList(),
              ),
            );
          },
        ),
        StreamBuilder<List<FinancialAccount>>(
          stream: comptes.watchAll(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final rows = snap.data!;
            if (rows.isEmpty) {
              comptes.assurerComptesParDefaut();
              return const Center(child: CircularProgressIndicator());
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Ces soldes ne peuvent être déduits d\'aucune donnée existante (aucun suivi du mode de paiement des achats/dépenses) : saisissez-les manuellement.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
                ...rows.map((c) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(c.nom),
                        subtitle: Text(Fmt.m(c.solde)),
                        trailing: IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () async {
                            final ctrl = TextEditingController(text: c.solde.toStringAsFixed(0));
                            final nouveau = await showDialog<double>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(c.nom),
                                content: TextField(controller: ctrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(suffixText: 'FCFA')),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
                                  FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text) ?? c.solde), child: const Text('Enregistrer')),
                                ],
                              ),
                            );
                            if (nouveau != null) {
                              await comptes.mettreAJourSolde(c.code, nouveau);
                              setState(() => _revision++);
                            }
                          },
                        ),
                      ),
                    )),
              ],
            );
          },
        ),
      ]),
    );
  }
}

class _BilanColonne extends StatelessWidget {
  final String titre;
  final List<LigneBilan> lignes;
  final double total;
  const _BilanColonne({required this.titre, required this.lignes, required this.total});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 12, offset: const Offset(0, 4))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const Divider(height: 20),
          ...lignes.map((l) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [Expanded(child: Text(l.libelle)), Text(Fmt.m(l.montant), style: const TextStyle(fontWeight: FontWeight.w600))]),
              )),
          const Divider(height: 20),
          Row(children: [
            const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w800))),
            Text(Fmt.m(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
        ]),
      );
}
