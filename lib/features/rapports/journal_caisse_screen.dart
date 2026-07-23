import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/rapport_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class JournalCaisseScreen extends ConsumerStatefulWidget {
  const JournalCaisseScreen({super.key});
  @override
  ConsumerState<JournalCaisseScreen> createState() => _JournalCaisseScreenState();
}

class _JournalCaisseScreenState extends ConsumerState<JournalCaisseScreen> with SingleTickerProviderStateMixin {
  DateTime _jour = DateTime.now();
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  Future<void> _choisirJour() async {
    final choix = await showDatePicker(context: context, initialDate: _jour, firstDate: DateTime(2020), lastDate: DateTime.now());
    if (choix != null) setState(() => _jour = choix);
  }


  Future<void> _imprimerRapportActif() async {
    final repo = ref.read(rapportRepositoryProvider);
    try {
      if (_tabs.index == 0) {
        final lignes = await repo.watchJournalCaisse(_jour).first;
        final pied = repo.piedDePageJournal(lignes);
        await PdfService.imprimerRapport(
          'Journal de caisse — ${Fmt.d(_jour)}',
          [
            const ['Facture', 'Heure', 'Client', 'Produit', 'Quantité', 'Facturé', 'Encaissé', 'Reste'],
            ...lignes.map((l) => [
                  l.numeroFacture,
                  Fmt.dt(l.dateHeure),
                  l.client,
                  l.produitNom,
                  '${l.quantiteCommerciale.toStringAsFixed(l.unite == 'carton' ? 0 : 2)} ${l.unite}',
                  Fmt.m(l.totalHt),
                  Fmt.m(l.montantEncaisse),
                  Fmt.m(l.resteDu),
                ]),
            const ['', '', '', '', '', '', '', ''],
            ['TOTAL', '', '${pied.nombreTransactions} transaction(s)', '', '', Fmt.m(pied.totalFacture), Fmt.m(pied.totalEncaisse), Fmt.m(pied.creancesCreees)],
          ],
        );
      } else {
        final lignes = await repo.rapportStockPertesJour(_jour);
        await PdfService.imprimerRapport(
          'Stock et pertes — ${Fmt.d(_jour)}',
          [
            const ['Produit', 'Ouverture', 'Entrées', 'Ventes', 'Pertes', 'Stock réel', 'Valeur stock'],
            ...lignes.map((l) => [
                  l.produitNom,
                  '${l.stockOuverture.toStringAsFixed(2)} kg',
                  '${l.entrees.toStringAsFixed(2)} kg',
                  '${l.ventesKg.toStringAsFixed(2)} kg',
                  '${l.pertesKg.toStringAsFixed(2)} kg',
                  '${l.stockReel.toStringAsFixed(2)} kg',
                  Fmt.m(l.valeurStockFinal),
                ]),
          ],
        );
      }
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
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Journal du jour', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'Imprimer le document affiché', onPressed: _imprimerRapportActif, icon: const Icon(Icons.print_outlined)),
          TextButton.icon(onPressed: _choisirJour, icon: const Icon(Icons.calendar_today, size: 16), label: Text(Fmt.d(_jour))),
        ],
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Caisse'), Tab(text: 'Stock & pertes')]),
      ),
      bottomNavigationBar: const AppBottomNav(),
      body: TabBarView(controller: _tabs, children: [
        StreamBuilder<List<JournalCaisseLigne>>(
          stream: repo.watchJournalCaisse(_jour),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final lignes = snap.data!;
            final pied = repo.piedDePageJournal(lignes);
            if (lignes.isEmpty) return Center(child: Text('Aucune transaction ce jour', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)));
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _FooterCard(pied: pied),
                const SizedBox(height: 16),
                ...lignes.map((l) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text('${l.produitNom} — ${l.numeroFacture}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${l.client} • ${l.quantiteCommerciale.toStringAsFixed(l.unite == 'carton' ? 0 : 2)} ${l.unite} • ${Fmt.dt(l.dateHeure)}'),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(Fmt.m(l.totalHt), style: const TextStyle(fontWeight: FontWeight.w800)),
                          if (l.resteDu > .5) Text('Reste: ${Fmt.m(l.resteDu)}', style: const TextStyle(color: AppTheme.danger, fontSize: 12)),
                        ]),
                      ),
                    )),
              ],
            );
          },
        ),
        FutureBuilder<List<StockJourLigne>>(
          future: repo.rapportStockPertesJour(_jour),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final lignes = snap.data!;
            if (lignes.isEmpty) return Center(child: Text('Aucun mouvement de stock ce jour', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)));
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: lignes.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final l = lignes[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(l.produitNom, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 16, runSpacing: 6, children: [
                        _Kpi('Ouverture', '${l.stockOuverture.toStringAsFixed(2)} kg'),
                        _Kpi('Entrées', '${l.entrees.toStringAsFixed(2)} kg'),
                        _Kpi('Ventes', '${l.ventesKg.toStringAsFixed(2)} kg'),
                        _Kpi('Pertes', '${l.pertesKg.toStringAsFixed(2)} kg (${Fmt.m(l.valeurPertes)})'),
                        _Kpi('Stock théo.', '${l.stockTheoriqueFinal.toStringAsFixed(2)} kg'),
                        _Kpi('Stock réel', '${l.stockReel.toStringAsFixed(2)} kg'),
                        if (l.ecartInventaire.abs() > .01) _Kpi('Écart', '${l.ecartInventaire.toStringAsFixed(2)} kg', color: AppTheme.danger),
                        _Kpi('Valeur stock', Fmt.m(l.valeurStockFinal)),
                      ]),
                    ]),
                  ),
                );
              },
            );
          },
        ),
      ]),
    );
  }
}

class _FooterCard extends StatelessWidget {
  final JournalCaissePiedDePage pied;
  const _FooterCard({required this.pied});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
        child: Wrap(spacing: 20, runSpacing: 10, children: [
          _Kpi('Total facturé', Fmt.m(pied.totalFacture)),
          _Kpi('Total encaissé', Fmt.m(pied.totalEncaisse)),
          _Kpi('Ventes à crédit', Fmt.m(pied.ventesCredit)),
          _Kpi('Créances créées', Fmt.m(pied.creancesCreees)),
          _Kpi('Transactions', '${pied.nombreTransactions}'),
        ]),
      );
}

class _Kpi extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _Kpi(this.label, this.value, {this.color});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
        Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: color)),
      ]);
}
