import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../data/database/database.dart';
import '../../data/repositories/facture_repository.dart';
import '../../data/repositories/retour_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/field_row.dart';
import '../../shared/widgets/confirmation_dialog.dart';

class RetoursScreen extends ConsumerStatefulWidget {
  const RetoursScreen({super.key});
  @override
  ConsumerState<RetoursScreen> createState() => _RetoursScreenState();
}

class _RetoursScreenState extends ConsumerState<RetoursScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final _numero = TextEditingController();
  Facture? _facture;
  List<LignesFactureData> _lignes = const [];

  @override
  void dispose() {
    _tabs.dispose();
    _numero.dispose();
    super.dispose();
  }

  Future<void> _chercherFacture() async {
    final repo = ref.read(factureRepositoryProvider);
    final f = await repo.findByNumero(_numero.text.trim());
    if (f == null) {
      if (mounted) showError(context, 'Facture introuvable');
      return;
    }
    final lignes = await repo.lignesFacture(f.id);
    setState(() { _facture = f; _lignes = lignes; });
  }

  @override
  Widget build(BuildContext context) {
    final retourRepo = ref.watch(retourRepositoryProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Retours & Quarantaine', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
        bottom: TabBar(controller: _tabs, tabs: const [Tab(text: 'Nouveau retour'), Tab(text: 'Quarantaine')]),
      ),
      bottomNavigationBar: const AppBottomNav(),
      body: TabBarView(controller: _tabs, children: [
        ListView(padding: const EdgeInsets.all(16), children: [
          FieldCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: TextField(
              controller: _numero,
              decoration: const InputDecoration(border: InputBorder.none, labelText: 'Numéro de facture'),
              onSubmitted: (_) => _chercherFacture(),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: _chercherFacture,
              icon: const Icon(Icons.search),
              label: const Text('Rechercher'),
            ),
          ),
          if (_facture != null) ...[
            const SizedBox(height: 18),
            Text('${_facture!.numero} — ${_facture!.clientNom ?? "Client comptoir"}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            Text('Total: ${Fmt.m(_facture!.total)} • ${Fmt.dt(_facture!.date)}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            ..._lignes.map((l) => _LigneRetourCard(
                  ligne: l,
                  retourRepo: retourRepo,
                  onDone: () async {
                    final f = await ref.read(factureRepositoryProvider).findByNumero(_numero.text.trim());
                    final lignes = f == null ? const <LignesFactureData>[] : await ref.read(factureRepositoryProvider).lignesFacture(f.id);
                    if (mounted) setState(() { _facture = f; _lignes = lignes; });
                  },
                )),
          ],
        ]),
        StreamBuilder<List<LotsStockData>>(
          stream: retourRepo.watchQuarantaine(),
          builder: (context, snap) {
            final lots = snap.data ?? const <LotsStockData>[];
            if (lots.isEmpty) return Center(child: Text('Aucun article en quarantaine', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)));
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: lots.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final lot = lots[i];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.colorScheme.outlineVariant)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(lot.reference, style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${lot.quantiteRestante.toStringAsFixed(2)} kg • valeur ${Fmt.m(lot.quantiteRestante * (lot.coutReelUnitaire ?? lot.prixUnitaire))}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 13)),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: AppTheme.success, side: const BorderSide(color: AppTheme.success)),
                          onPressed: () async {
                            try {
                              await retourRepo.statuerSurQuarantaine(lot.id, remettreEnVente: true);
                              if (context.mounted) showSuccess(context, 'Remis en vente');
                            } catch (e) {
                              if (context.mounted) showError(context, userMessage(e));
                            }
                          },
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Remettre en vente'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger, side: const BorderSide(color: AppTheme.danger)),
                          onPressed: () async {
                            final confirme = await confirmerActionSensible(
                              context,
                              titre: 'Détruire ce lot ?',
                              message: 'La marchandise en quarantaine sera déclarée détruite et ne pourra plus être remise en vente.',
                              confirmer: 'Déclarer détruit',
                              icon: Icons.delete_forever_outlined,
                            );
                            if (!confirme) return;
                            try {
                              await retourRepo.statuerSurQuarantaine(lot.id, remettreEnVente: false);
                              if (context.mounted) showSuccess(context, 'Lot déclaré détruit');
                            } catch (e) {
                              if (context.mounted) showError(context, userMessage(e));
                            }
                          },
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Détruire'),
                        ),
                      ),
                    ]),
                  ]),
                );
              },
            );
          },
        ),
      ]),
    );
  }
}

class _LigneRetourCard extends StatefulWidget {
  final LignesFactureData ligne;
  final RetourRepository retourRepo;
  final VoidCallback onDone;
  const _LigneRetourCard({required this.ligne, required this.retourRepo, required this.onDone});
  @override
  State<_LigneRetourCard> createState() => _LigneRetourCardState();
}

class _LigneRetourCardState extends State<_LigneRetourCard> {
  double _qte = 0;
  bool _conforme = true;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = widget.ligne;
    return FutureBuilder<double>(
      future: widget.retourRepo.quantiteDejaRetournee(l.id),
      builder: (context, snap) {
        final dejaRetourne = snap.data ?? 0;
        final disponible = (l.quantiteStockKg - dejaRetourne).clamp(0, double.infinity).toDouble();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.colorScheme.outlineVariant)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.produitNom, style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('Vendu: ${l.quantiteStockKg.toStringAsFixed(2)} kg • Déjà retourné: ${dejaRetourne.toStringAsFixed(2)} kg • Retournable: ${disponible.toStringAsFixed(2)} kg', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontSize: 12)),
            if (disponible > 0) ...[
              const SizedBox(height: 10),
              StepperRow(
                icon: Icons.numbers,
                label: 'Quantité retournée (kg)',
                value: _qte.toStringAsFixed(1),
                onDecrement: _qte > 0 ? () => setState(() => _qte = (_qte - .5).clamp(0, disponible)) : null,
                onIncrement: _qte >= disponible ? null : () => setState(() => _qte = (_qte + .5).clamp(0, disponible)),
                onSaisieDirecte: (v) => setState(() => _qte = v.clamp(0, disponible)),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _ConformeButton(label: 'Conforme (revente)', icon: Icons.check_circle_outline, selected: _conforme, color: AppTheme.success, onTap: () => setState(() => _conforme = true))),
                const SizedBox(width: 10),
                Expanded(child: _ConformeButton(label: 'Non conforme (quarantaine)', icon: Icons.report_gmailerrorred_outlined, selected: !_conforme, color: AppTheme.danger, onTap: () => setState(() => _conforme = false))),
              ]),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _conforme ? AppTheme.success : AppTheme.danger, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  onPressed: _qte <= 0 || _saving
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          try {
                            final res = await widget.retourRepo.creerRetour(ligneFactureId: l.id, quantiteKg: _qte, conforme: _conforme);
                            if (context.mounted) showSuccess(context, 'Retour enregistré — ${Fmt.m(res.montantRembourse)} remboursé');
                            widget.onDone();
                          } catch (e) {
                            if (context.mounted) showError(context, userMessage(e));
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  icon: const Icon(Icons.assignment_return_outlined),
                  label: Text(_saving ? 'Enregistrement...' : 'Enregistrer le retour'),
                ),
              ),
            ],
          ]),
        );
      },
    );
  }
}

class _ConformeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _ConformeButton({required this.label, required this.icon, required this.selected, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: .1) : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? color : theme.colorScheme.outlineVariant, width: selected ? 1.5 : 1),
        ),
        child: Column(children: [
          Icon(icon, color: selected ? color : theme.colorScheme.onSurfaceVariant, size: 18),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: selected ? color : theme.colorScheme.onSurface, fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ]),
      ),
    );
  }
}
