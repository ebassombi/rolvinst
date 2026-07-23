import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/database/database.dart';
import '../../data/repositories/depense_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/services/ai_agent_service.dart';
import '../../core/services/pdf_service.dart';
import '../../core/utils/snack_helper.dart';
import '../../shared/widgets/app_drawer.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class ComptabiliteScreen extends ConsumerStatefulWidget {
  const ComptabiliteScreen({super.key});
  @override
  ConsumerState<ComptabiliteScreen> createState() => _ComptabiliteScreenState();
}
class _ComptabiliteScreenState extends ConsumerState<ComptabiliteScreen> {
  Map<String, dynamic>? snap;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final s = await ref.read(aiAgentProvider).snapshotFinancier();
    if (mounted) setState(() => snap = s);
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comptabilité'),
        actions: [
          IconButton(
            tooltip: 'Imprimer le document comptable',
            onPressed: snap == null ? null : _imprimerSituation,
            icon: const Icon(Icons.print_outlined),
          ),
          IconButton(
            tooltip: 'Télécharger / partager en PDF',
            onPressed: snap == null ? null : _partagerSituation,
            icon: const Icon(Icons.picture_as_pdf_outlined),
          ),
        ],
      ),
      drawer: const AppDrawer(),
      bottomNavigationBar: const AppBottomNav(),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add), label: const Text('Dépense'),
        onPressed: () => _addDepense(context),
      ),
      body: snap == null ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Période: ${snap!['periode']}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 16),
        _row('Ventes facturées', snap!['ventes'], AppTheme.success),
        _row('Bénéfice encaissé', snap!['benefice_encaisse'], AppTheme.success),
        _row('Bénéfice facturé', snap!['benefice_facture'], AppTheme.info),
        _row('Achats de la période (information)', snap!['achats'], AppTheme.warning),
        const Divider(),
        _row('— Dépenses', -(snap!['depenses'] as num), AppTheme.purple),
        _row('— Pertes', -(snap!['pertes'] as num), AppTheme.danger),
        const Divider(thickness: 2),
        _row('RÉSULTAT NET FACTURÉ', snap!['benefice'], (snap!['benefice'] as num) >= 0 ? AppTheme.success : AppTheme.danger, bold: true),
        const SizedBox(height: 24),
        const Text('Dépenses récentes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        StreamBuilder<List<Depense>>(
          stream: ref.watch(depenseRepositoryProvider).watchAll(),
          builder: (c, s) {
            if (!s.hasData) return const SizedBox.shrink();
            final recentes = s.data!.where((d) => d.statut != 'annulee').toList()..sort((a, b) => b.date.compareTo(a.date));
            return Column(children: recentes.take(20).map((d) => ListTile(
              leading: const Icon(Icons.money_off),
              title: Text(d.libelle),
              subtitle: Text('${d.categorie ?? "sans catégorie"} • ${Fmt.dt(d.date)}'),
              trailing: Text(Fmt.m(d.montant)),
            )).toList());
          }),
      ])),
    );
  }
  List<List<String>> _lignesSituation() => [
        ['Période', '${snap?['periode'] ?? '—'}'],
        ['Ventes facturées', Fmt.m(snap?['ventes'] ?? 0)],
        ['Bénéfice encaissé', Fmt.m(snap?['benefice_encaisse'] ?? 0)],
        ['Bénéfice facturé', Fmt.m(snap?['benefice_facture'] ?? 0)],
        ['Achats de la période', Fmt.m(snap?['achats'] ?? 0)],
        ['Dépenses', Fmt.m(snap?['depenses'] ?? 0)],
        ['Pertes', Fmt.m(snap?['pertes'] ?? 0)],
        ['Résultat net facturé', Fmt.m(snap?['benefice'] ?? 0)],
      ];

  Future<void> _imprimerSituation() async {
    try {
      await PdfService.imprimerRapport(
        'Situation comptable — ColdRoom ERP Pro',
        _lignesSituation(),
      );
    } catch (error) {
      if (mounted) showError(context, 'Impossible d’imprimer le document : $error');
    }
  }

  Future<void> _partagerSituation() async {
    try {
      await PdfService.partagerRapport(
        'Situation comptable — ColdRoom ERP Pro',
        _lignesSituation(),
        fichier: 'situation-comptable.pdf',
      );
    } catch (error) {
      if (mounted) showError(context, 'Impossible de générer le PDF : $error');
    }
  }

  Widget _row(String l, num v, Color c, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(l, style: TextStyle(fontSize: bold ? 18 : 15, fontWeight: bold ? FontWeight.bold : null)),
      Text(Fmt.m(v), style: TextStyle(fontSize: bold ? 18 : 15, fontWeight: FontWeight.bold, color: c)),
    ]));

  Future<void> _addDepense(BuildContext ctx) async {
    final l = TextEditingController(); final m = TextEditingController(); final c = TextEditingController(); final lot = TextEditingController();
    try {
      await showDialog(context: ctx, builder: (cx) => AlertDialog(
      title: const Text('Nouvelle dépense'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: l, decoration: const InputDecoration(labelText: 'Libellé')),
        TextField(controller: c, decoration: const InputDecoration(labelText: 'Catégorie (loyer, électricité…)')),
        TextField(controller: m, decoration: const InputDecoration(labelText: 'Montant'), keyboardType: TextInputType.number),
        TextField(controller: lot, decoration: const InputDecoration(labelText: 'ID lot concerné (optionnel)'), keyboardType: TextInputType.number),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(cx), child: const Text('Annuler')),
        FilledButton(onPressed: () async {
          await ref.read(depenseRepositoryProvider).create(DepensesCompanion(
            lotId: Value<int?>(double.tryParse(lot.text)?.toInt()),
            libelle: Value(l.text), categorie: Value(c.text),
            montant: Value(double.tryParse(m.text) ?? 0),
          ));
          if (cx.mounted) Navigator.pop(cx);
          _load();
        }, child: const Text('OK')),
      ],
      ));
    } finally {
      l.dispose();
      m.dispose();
      c.dispose();
      lot.dispose();
    }
  }
}
