import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../data/database/database.dart';
import '../../data/repositories/achat_repository.dart';
import '../../data/repositories/parametres_repository.dart';
import '../../data/repositories/produit_repository.dart';
import '../../data/repositories/tiers_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/field_row.dart';

class AchatsScreen extends ConsumerStatefulWidget {
  const AchatsScreen({super.key});
  @override
  ConsumerState<AchatsScreen> createState() => _AchatsScreenState();
}

class _AchatsScreenState extends ConsumerState<AchatsScreen> {
  final _fournisseur = TextEditingController();
  final _cartonsCtrl = TextEditingController(text: '1');
  final _prixAchat = TextEditingController();
  final _prixCarton = TextEditingController();
  final _prixDemiCarton = TextEditingController();
  final _prixKg = TextEditingController();
  final _prixDemiKg = TextEditingController();
  Produit? _produit;
  double? _format;
  bool _saving = false;
  bool _showHistory = false;

  int get _cartons => int.tryParse(_cartonsCtrl.text) ?? 1;

  @override
  void dispose() {
    for (final c in [_fournisseur, _cartonsCtrl, _prixAchat, _prixCarton, _prixDemiCarton, _prixKg, _prixDemiKg]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _choisirFournisseur() async {
    final fournisseurs = await ref.read(tiersRepositoryProvider).watchFournisseurs().first;
    if (!mounted) return;
    final nom = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        final saisie = TextEditingController(text: _fournisseur.text);
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom, left: 20, right: 20, top: 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Fournisseur', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            TextField(controller: saisie, decoration: const InputDecoration(labelText: 'Nom du fournisseur', prefixIcon: Icon(Icons.person_outline))),
            if (fournisseurs.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('Fournisseurs existants', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
              ...fournisseurs.map((f) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person, color: AppTheme.primary),
                    title: Text(f.nom),
                    onTap: () => Navigator.pop(context, f.nom),
                  )),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context, saisie.text.trim()), child: const Text('Valider')),
            ),
            const SizedBox(height: 12),
          ]),
        );
      },
    );
    if (nom != null) setState(() => _fournisseur.text = nom);
  }

  Future<void> _choisirProduit(List<Produit> produits) async {
    final choix = await showModalBottomSheet<Produit>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Produit', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          ...produits.map((p) => ListTile(leading: const Icon(Icons.inventory_2_outlined, color: AppTheme.primary), title: Text(p.nom), onTap: () => Navigator.pop(context, p))),
        ],
      ),
    );
    if (choix != null) setState(() => _produit = choix);
  }

  Future<void> _choisirFormat(List<double> formats) async {
    final choix = await showModalBottomSheet<double>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Format du carton', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          ...formats.map((f) => ListTile(leading: const Icon(Icons.inventory_2, color: AppTheme.primary), title: Text('${f.toStringAsFixed(f.truncateToDouble() == f ? 0 : 1)} kg'), onTap: () => Navigator.pop(context, f))),
        ],
      ),
    );
    if (choix != null) setState(() => _format = choix);
  }

  @override
  Widget build(BuildContext context) {
    final achatRepo = ref.watch(achatRepositoryProvider);
    final produitRepo = ref.watch(produitRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Réapprovisionnement', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22)),
      ),
      bottomNavigationBar: const AppBottomNav(),
      body: FutureBuilder<List<double>>(
        future: ref.read(parametresRepositoryProvider).formatsCarton(),
        builder: (context, fs) {
          final formats = fs.data ?? [10, 15, 20];
          _format ??= formats.first;
          return StreamBuilder<List<Produit>>(
            stream: produitRepo.watchAll(),
            builder: (context, snap) {
              final produits = snap.data ?? const <Produit>[];
              _produit ??= produits.isEmpty ? null : produits.first;
              final p = _produit;
              final format = _format ?? formats.first;
              final prix = double.tryParse(_prixAchat.text) ?? 0;
              final total = prix * _cartons;
              final kg = format * _cartons;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  SelectorRow(icon: Icons.person_outline, label: 'Fournisseur', value: _fournisseur.text.isEmpty ? 'Sélectionner' : _fournisseur.text, onTap: _choisirFournisseur),
                  const SizedBox(height: 12),
                  SelectorRow(icon: Icons.inventory_2_outlined, label: 'Produit', value: p?.nom ?? 'Aucun produit', onTap: produits.isEmpty ? null : () => _choisirProduit(produits)),
                  const SizedBox(height: 12),
                  SelectorRow(icon: Icons.all_inbox_outlined, label: 'Format du carton', value: '${format.toStringAsFixed(format.truncateToDouble() == format ? 0 : 1)} kg', onTap: () => _choisirFormat(formats)),
                  const SizedBox(height: 12),
                  StepperRow(
                    icon: Icons.tag,
                    label: 'Quantité',
                    value: '$_cartons',
                    onDecrement: _cartons > 1 ? () => setState(() => _cartonsCtrl.text = '${_cartons - 1}') : null,
                    onIncrement: () => setState(() => _cartonsCtrl.text = '${_cartons + 1}'),
                    onSaisieDirecte: (v) => setState(() => _cartonsCtrl.text = '${v <= 0 ? 1 : v.round()}'),
                  ),
                  const SizedBox(height: 12),
                  AmountFieldRow(icon: Icons.shopping_cart_outlined, label: 'Prix d\'achat du carton', controller: _prixAchat, onChanged: (_) => setState(() {})),
                  const SizedBox(height: 12),
                  AmountFieldRow(icon: Icons.sell_outlined, label: 'Prix de vente du carton', controller: _prixCarton),
                  const SizedBox(height: 12),
                  AmountFieldRow(icon: Icons.inventory_outlined, label: 'Prix de vente du demi-carton', controller: _prixDemiCarton),
                  const SizedBox(height: 12),
                  AmountFieldRow(icon: Icons.scale_outlined, label: 'Prix de vente du kilo', controller: _prixKg),
                  const SizedBox(height: 12),
                  AmountFieldRow(icon: Icons.scale_outlined, label: 'Prix de vente du demi-kilo', controller: _prixDemiKg),
                  const SizedBox(height: 18),
                  Row(children: [
                    SummaryPill(icon: Icons.account_balance_wallet_outlined, label: 'Total achat', value: Fmt.m(total)),
                    const SizedBox(width: 10),
                    SummaryPill(icon: Icons.scale, label: 'Kg ajoutés', value: '${kg.toStringAsFixed(1)} kg'),
                    const SizedBox(width: 10),
                    SummaryPill(icon: Icons.layers_outlined, label: 'Lot', value: 'FIFO automatique'),
                  ]),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                      onPressed: p == null || _saving
                          ? null
                          : () async {
                              setState(() => _saving = true);
                              try {
                                final pc = double.tryParse(_prixCarton.text) ?? prixVenteCartonActif(p, format: format);
                                await achatRepo.validerBon(fournisseurNom: _fournisseur.text, lignes: [
                                  LigneAchatInput(
                                    produitId: p.id,
                                    produitNom: p.nom,
                                    quantite: kg,
                                    prixUnitaire: format <= 0 ? 0 : prix / format,
                                    formatPackKg: format,
                                    nbCartons: _cartons.toDouble(),
                                    prixGrosPack: pc,
                                    prixAchatCarton: prix,
                                    prixDemiPack: double.tryParse(_prixDemiCarton.text),
                                    prixDetailKg: double.tryParse(_prixKg.text) ?? p.prixVente,
                                  ),
                                ]);
                                if (context.mounted) showSuccess(context, 'Achat confirmé');
                              } catch (e) {
                                if (context.mounted) showError(context, userMessage(e));
                              } finally {
                                if (mounted) setState(() => _saving = false);
                              }
                            },
                      icon: const Icon(Icons.check),
                      label: Text(_saving ? 'Confirmation...' : 'Confirmer l\'achat', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), side: const BorderSide(color: AppTheme.primary)),
                      onPressed: () => setState(() => _showHistory = !_showHistory),
                      icon: const Icon(Icons.history),
                      label: Text(_showHistory ? 'Masquer l\'historique' : 'Historique des achats'),
                    ),
                  ),
                  if (_showHistory)
                    StreamBuilder<List<BonsAchatData>>(
                      stream: achatRepo.watchAll(),
                      builder: (context, s) {
                        final items = s.data ?? const <BonsAchatData>[];
                        return Column(
                          children: items
                              .map((b) => Card(
                                    margin: const EdgeInsets.only(top: 10),
                                    child: ListTile(
                                      title: Text(b.numero),
                                      subtitle: Text('${b.fournisseurNom ?? '—'} • ${Fmt.dt(b.date)}'),
                                      trailing: Text(Fmt.m(b.total)),
                                      onTap: () => showDialog<void>(
                                        context: context,
                                        builder: (_) => AlertDialog(
                                          title: Text('Bon ${b.numero}'),
                                          content: Text('Fournisseur: ${b.fournisseurNom ?? '—'}\nDate: ${Fmt.dt(b.date)}\nTotal: ${Fmt.m(b.total)}'),
                                          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer'))],
                                        ),
                                      ),
                                    ),
                                  ))
                              .toList(),
                        );
                      },
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
