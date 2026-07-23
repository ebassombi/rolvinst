import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/snack_helper.dart';
import '../../data/database/database.dart';
import '../../data/repositories/produit_repository.dart';
import '../../shared/widgets/app_drawer.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import 'notifiers/cartons_notifier.dart';

class CartonsScreen extends ConsumerStatefulWidget {
  const CartonsScreen({super.key});
  @override
  ConsumerState<CartonsScreen> createState() => _CartonsScreenState();
}

class _CartonsScreenState extends ConsumerState<CartonsScreen> {
  Produit? _produit;
  int _nb = 1;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(produitRepositoryProvider);
    return Scaffold(
      appBar: AppBar(leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.canPop() ? context.pop() : context.go('/')), title: const Text('Ouvrir un carton')),
      drawer: const AppDrawer(),
      bottomNavigationBar: const AppBottomNav(),
      body: StreamBuilder<List<Produit>>(
        stream: repo.watchAll(),
        builder: (context, snapshot) {
          final produits = snapshot.data ?? const <Produit>[];
          _produit ??= produits.isEmpty ? null : produits.first;
          final p = _produit;
          final kg = p == null ? 0.0 : _nb * p.poidsParCarton;
          return ListView(padding: const EdgeInsets.all(16), children: [
            DropdownButtonFormField<Produit>(
              value: p,
              items: produits.map((e) => DropdownMenuItem(value: e, child: Text(e.nom))).toList(),
              onChanged: (v) => setState(() { _produit = v; _nb = 1; }),
              decoration: const InputDecoration(labelText: 'Produit'),
            ),
            const SizedBox(height: 12),
            if (p != null) ...[
              _InfoTile(color: AppTheme.primaryLight, text: 'Stock en Gros actuel : ${p.stockCartons.toStringAsFixed(0)} cartons'),
              const SizedBox(height: 12),
              Row(children: [
                const Expanded(child: Text('Nombre de cartons à ouvrir', style: TextStyle(fontWeight: FontWeight.bold))),
                IconButton(onPressed: _nb > 1 ? () => setState(() => _nb--) : null, icon: const Icon(Icons.remove_circle_outline)),
                Text('$_nb', style: Theme.of(context).textTheme.titleLarge),
                IconButton(onPressed: _nb < p.stockCartons ? () => setState(() => _nb++) : null, icon: const Icon(Icons.add_circle_outline)),
              ]),
              _InfoTile(color: AppTheme.warning.withValues(alpha: .14), text: 'Conversion : 1 ctn = ${p.poidsParCarton.toStringAsFixed(1)} kg'),
              const SizedBox(height: 18),
              Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('RÉSULTAT DU TRANSFERT', style: TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 12),
                Text('📦 − $_nb carton(s)   → sera déduit du Stock Gros'),
                Text('⚖️ + ${kg.toStringAsFixed(1)} kg          → sera ajouté au Stock Détail'),
              ]))),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _saving || _nb > p.stockCartons ? null : () async {
                  setState(() => _saving = true);
                  try { await ref.read(cartonsNotifierProvider).confirmerTransfert(p, _nb); if (context.mounted) showSuccess(context, 'Transfert confirmé'); }
                  catch (e) { if (context.mounted) showError(context, userMessage(e)); }
                  finally { if (mounted) setState(() => _saving = false); }
                },
                icon: const Icon(Icons.check), label: Text(_saving ? 'Transfert...' : 'CONFIRMER LE TRANSFERT'),
              ),
            ],
          ]);
        },
      ),
    );
  }
}

class _InfoTile extends StatelessWidget { final Color color; final String text; const _InfoTile({required this.color, required this.text}); @override Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700))); }
