import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../core/utils/validators.dart';
import '../../data/database/database.dart';
import '../../data/repositories/tiers_repository.dart';
import '../../shared/widgets/app_drawer.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/empty_state.dart';

class TiersScreen extends ConsumerWidget {
  const TiersScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(tiersRepositoryProvider);
    return DefaultTabController(length: 2, child: Scaffold(
      appBar: AppBar(title: const Text('Clients & Fournisseurs'), bottom: const TabBar(tabs: [Tab(text: 'Clients'), Tab(text: 'Fournisseurs')])),
      drawer: const AppDrawer(),
      bottomNavigationBar: const AppBottomNav(),
      body: TabBarView(children: [
        _TiersListeTab<Client>(stream: repo.watchClients(), onAdd: (n, t) => repo.createClient(ClientsCompanion(nom: Value(n), telephone: Value(t))), onPay: (x, m) => repo.enregistrerPaiementClient(x.id, m), getNom: (c) => c.nom, getTel: (c) => c.telephone, getSolde: (c) => c.solde),
        _TiersListeTab<Fournisseur>(stream: repo.watchFournisseurs(), onAdd: (n, t) => repo.createFournisseur(FournisseursCompanion(nom: Value(n), telephone: Value(t))), onPay: (x, m) => repo.enregistrerPaiementFournisseur(x.id, m), getNom: (f) => f.nom, getTel: (f) => f.telephone, getSolde: (f) => f.solde),
      ]),
    ));
  }
}

class _TiersListeTab<T> extends StatelessWidget {
  final Stream<List<T>> stream;
  final Future<void> Function(String, String) onAdd;
  final Future<void> Function(T, double) onPay;
  final String Function(T) getNom;
  final String? Function(T) getTel;
  final double Function(T) getSolde;
  const _TiersListeTab({required this.stream, required this.onAdd, required this.onPay, required this.getNom, required this.getTel, required this.getSolde});

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: FloatingActionButton(child: const Icon(Icons.add), onPressed: () => _add(context)),
    body: StreamBuilder<List<T>>(stream: stream, builder: (c, s) {
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      if (s.data!.isEmpty) return const EmptyState(icon: Icons.people, title: 'Aucune entrée');
      return RefreshIndicator(onRefresh: () async {}, child: ListView(children: s.data!.map((x) => ListTile(
        leading: CircleAvatar(child: Text(getNom(x).substring(0, 1))),
        title: Text(getNom(x)),
        subtitle: Text(getTel(x) ?? ''),
        trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(Fmt.m(getSolde(x)), style: TextStyle(fontWeight: FontWeight.bold, color: getSolde(x) > 0 ? AppTheme.danger : AppTheme.success)),
          IconButton(tooltip: 'Enregistrer un paiement', icon: const Icon(Icons.payments), onPressed: getSolde(x) <= 0 ? null : () => _pay(context, x)),
        ]),
      )).toList()));
    }),
  );

  Future<void> _add(BuildContext context) async {
    final form = GlobalKey<FormState>();
    final nom = TextEditingController();
    final telephone = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Ajouter'),
          content: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(controller: nom, validator: Validators.required, decoration: const InputDecoration(labelText: 'Nom')),
              TextFormField(controller: telephone, decoration: const InputDecoration(labelText: 'Téléphone')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Annuler')),
            FilledButton(
              onPressed: () async {
                if (!form.currentState!.validate()) return;
                await onAdd(nom.text, telephone.text);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      nom.dispose();
      telephone.dispose();
    }
  }
  Future<void> _pay(BuildContext context, T item) async {
    final form = GlobalKey<FormState>();
    final montant = TextEditingController(text: getSolde(item).toStringAsFixed(0));
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Enregistrer un paiement'),
          content: Form(
            key: form,
            child: TextFormField(
              controller: montant,
              validator: Validators.positiveNumber,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Montant payé'),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Annuler')),
            FilledButton(
              onPressed: () async {
                if (!form.currentState!.validate()) return;
                try {
                  await onPay(item, double.parse(montant.text));
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  if (context.mounted) showSuccess(context, 'Paiement enregistré');
                } catch (error) {
                  if (context.mounted) showError(context, '$error');
                }
              },
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      montant.dispose();
    }
  }
}
