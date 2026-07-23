import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/services/pdf_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/repositories/rapport_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class RapportMensuelScreen extends ConsumerStatefulWidget {
  const RapportMensuelScreen({super.key});
  @override
  ConsumerState<RapportMensuelScreen> createState() => _RapportMensuelScreenState();
}

class _RapportMensuelScreenState extends ConsumerState<RapportMensuelScreen> with SingleTickerProviderStateMixin {
  DateTime _mois = DateTime(DateTime.now().year, DateTime.now().month);
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() { _tabs.dispose(); super.dispose(); }

  void _changerMois(int delta) => setState(() => _mois = DateTime(_mois.year, _mois.month + delta));

  static const _noms = ['', 'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];


  Future<void> _imprimerRapportActif() async {
    final repo = ref.read(rapportRepositoryProvider);
    try {
      if (_tabs.index == 0) {
        final r = await repo.compteResultatMensuel(_mois.year, _mois.month);
        await PdfService.imprimerRapport(
          'Compte de résultat — ${_noms[_mois.month]} ${_mois.year}',
          [
            const ['Rubrique', 'Montant'],
            ['Chiffre d’affaires brut', Fmt.m(r.caBrut)],
            ['Remises', Fmt.m(-r.remises)],
            ['Chiffre d’affaires HT net', Fmt.m(r.caHtNet)],
            ['TVA collectée', Fmt.m(r.tva)],
            ['Chiffre d’affaires TTC', Fmt.m(r.caTtc)],
            ['Coût des marchandises vendues', Fmt.m(-r.crmv)],
            ['Marge brute', Fmt.m(r.margeBrute)],
            ['Pertes valorisées', Fmt.m(-r.pertesValorisees)],
            ['Dépenses d’exploitation', Fmt.m(-r.depensesExploitation)],
            ['Résultat net', Fmt.m(r.resultatNet)],
            ['Valeur du stock final', Fmt.m(r.valeurStockFinal)],
            ['Créances clients', Fmt.m(r.creancesClients)],
            ['Dettes fournisseurs', Fmt.m(r.dettesFournisseurs)],
            ['Total encaissé', Fmt.m(r.totalEncaisse)],
            ['Total décaissé', Fmt.m(r.totalDecaisse)],
          ],
        );
      } else {
        final lignes = await repo.ficheStockMensuelle(_mois.year, _mois.month);
        await PdfService.imprimerRapport(
          'Fiche de stock — ${_noms[_mois.month]} ${_mois.year}',
          [
            const ['Produit', 'Ouverture', 'Entrées', 'Ventes', 'Pertes', 'Stock réel', 'Valeur'],
            ...lignes.map((l) => [
                  l.produitNom,
                  '${l.stockInitialKg.toStringAsFixed(2)} kg',
                  '${l.quantiteAchetee.toStringAsFixed(2)} kg',
                  '${l.quantiteVendue.toStringAsFixed(2)} kg',
                  '${l.quantitePerdue.toStringAsFixed(2)} kg',
                  '${l.stockFinalReel.toStringAsFixed(2)} kg',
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
    final estFutur = DateTime(_mois.year, _mois.month + 1).isAfter(DateTime.now());
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(children: [
          IconButton(icon: const Icon(Icons.chevron_left), onPressed: () => _changerMois(-1)),
          Expanded(child: Text('${_noms[_mois.month]} ${_mois.year}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
          IconButton(icon: const Icon(Icons.chevron_right), onPressed: estFutur ? null : () => _changerMois(1)),
        ]),
        actions: [
          IconButton(
            tooltip: 'Imprimer le document affiché',
            onPressed: _imprimerRapportActif,
            icon: const Icon(Icons.print_outlined),
          ),
        ],
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Compte de résultat'), Tab(text: 'Fiche de stock')]),
      ),
      bottomNavigationBar: const AppBottomNav(),
      body: TabBarView(controller: _tabs, children: [
        FutureBuilder<CompteResultatMensuel>(
          future: repo.compteResultatMensuel(_mois.year, _mois.month),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final r = snap.data!;
            return ListView(padding: const EdgeInsets.all(16), children: [
              _Section('Chiffre d\'affaires', [
                _Ligne('CA brut', r.caBrut),
                _Ligne('Remises', -r.remises),
                _Ligne('CA HT net', r.caHtNet, gras: true),
                _Ligne('TVA collectée', r.tva),
                _Ligne('CA TTC', r.caTtc, gras: true),
              ]),
              _Section('Rentabilité', [
                _Ligne('CRMV (coût des marchandises vendues)', -r.crmv),
                _Ligne('Marge brute', r.margeBrute, gras: true, couleur: r.margeBrute >= 0 ? AppTheme.success : AppTheme.danger),
                _Ligne('Pertes valorisées', -r.pertesValorisees),
                _Ligne('Dépenses d\'exploitation', -r.depensesExploitation),
                _Ligne('Résultat net', r.resultatNet, gras: true, couleur: r.resultatNet >= 0 ? AppTheme.success : AppTheme.danger),
              ]),
              _Section('Trésorerie & bilan', [
                _Ligne('Achats de la période (informatif)', r.achatsPeriode),
                _Ligne('Valeur du stock final', r.valeurStockFinal),
                _Ligne('Créances clients', r.creancesClients),
                _Ligne('Dettes fournisseurs', r.dettesFournisseurs),
                _Ligne('Total encaissé', r.totalEncaisse),
                _Ligne('Total décaissé', r.totalDecaisse),
              ]),
              const SizedBox(height: 8),
              if (r.caCoutInconnuHt > 0)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppTheme.warning.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.info_outline, color: AppTheme.warning, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${Fmt.m(r.caCoutInconnuHt)} de CA a un coût de revient historique inconnu (données antérieures au suivi des coûts) : la marge ci-dessus est sous-estimée sur ce montant.', style: const TextStyle(color: AppTheme.warning, fontSize: 12))),
                  ]),
                ),
              Text(
                'Créances/encaissements du mois utilisent le solde payé actuel des factures, faute d\'historique détaillé des paiements.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ]);
          },
        ),
        FutureBuilder<List<FicheStockMensuelle>>(
          future: repo.ficheStockMensuelle(_mois.year, _mois.month),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final lignes = snap.data!;
            if (lignes.isEmpty) return Center(child: Text('Aucun mouvement de stock ce mois', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)));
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
                        _Kpi('Stock initial', '${l.stockInitialKg.toStringAsFixed(2)} kg'),
                        _Kpi('Achetée', '${l.quantiteAchetee.toStringAsFixed(2)} kg'),
                        _Kpi('Vendue', '${l.quantiteVendue.toStringAsFixed(2)} kg'),
                        _Kpi('Perdue', '${l.quantitePerdue.toStringAsFixed(2)} kg'),
                        _Kpi('Stock théo. final', '${l.stockFinalTheorique.toStringAsFixed(2)} kg'),
                        _Kpi('Stock réel', '${l.stockFinalReel.toStringAsFixed(2)} kg'),
                        if (l.ecart.abs() > .01) _Kpi('Écart', '${l.ecart.toStringAsFixed(2)} kg', color: AppTheme.danger),
                        _Kpi('CUMP ouverture', Fmt.m(l.cumpOuverture)),
                        _Kpi('CUMP clôture', Fmt.m(l.cumpCloture)),
                        _Kpi('Valeur stock final', Fmt.m(l.valeurStockFinal)),
                        _Kpi('Taux de perte', '${l.tauxPertePct.toStringAsFixed(1)} %', color: l.tauxPertePct > 5 ? AppTheme.danger : null),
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

class _Section extends StatelessWidget {
  final String titre;
  final List<Widget> lignes;
  const _Section(this.titre, this.lignes);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 12, offset: const Offset(0, 4))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titre, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const Divider(height: 20),
          ...lignes,
        ]),
      );
}

class _Ligne extends StatelessWidget {
  final String label;
  final double montant;
  final bool gras;
  final Color? couleur;
  const _Ligne(this.label, this.montant, {this.gras = false, this.couleur});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontWeight: gras ? FontWeight.w700 : FontWeight.w400))),
          Text(Fmt.m(montant), style: TextStyle(fontWeight: gras ? FontWeight.w800 : FontWeight.w600, color: couleur)),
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
