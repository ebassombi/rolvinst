import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../data/database/database.dart';
import '../../data/repositories/perte_repository.dart';
import '../../data/repositories/lot_repository.dart';
import '../../data/repositories/produit_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/field_row.dart';

enum _UnitePerte { kg, carton }

class PertesScreen extends ConsumerStatefulWidget {
  const PertesScreen({super.key});
  @override
  ConsumerState<PertesScreen> createState() => _PertesScreenState();
}

class _PertesScreenState extends ConsumerState<PertesScreen> {
  Produit? _produit;
  _UnitePerte _unite = _UnitePerte.kg;
  double _qte = 1;
  double? _formatCartonKg;
  String _motif = 'peremption';
  final _note = TextEditingController();
  bool _saving = false;

  static const _motifs = ['peremption', 'casse', 'vol', 'autre'];
  static const _motifsLabels = {'peremption': 'Péremption', 'casse': 'Casse', 'vol': 'Vol', 'autre': 'Autre'};

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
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
    if (choix != null) setState(() {
      _produit = choix;
      _formatCartonKg = null;
      _qte = _unite == _UnitePerte.kg ? .5 : 1;
    });
  }

  Future<void> _choisirMotif() async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Motif', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          ..._motifs.map((m) => ListTile(leading: const Icon(Icons.report_gmailerrorred_outlined, color: AppTheme.primary), title: Text(_motifsLabels[m]!), onTap: () => Navigator.pop(context, m))),
        ],
      ),
    );
    if (choix != null) setState(() => _motif = choix);
  }

  @override
  Widget build(BuildContext context) {
    final produitRepo = ref.watch(produitRepositoryProvider);
    final perteRepo = ref.watch(perteRepositoryProvider);
    final lotRepo = ref.watch(lotRepositoryProvider);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Déclarer une perte', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
      ),
      bottomNavigationBar: const AppBottomNav(),
      body: StreamBuilder<List<Produit>>(
        stream: produitRepo.watchAll(),
        builder: (context, snap) {
          final produits = snap.data ?? const <Produit>[];
          _produit ??= produits.isEmpty ? null : produits.first;
          final p = _produit;
          final cump = p == null ? 0.0 : (p.cumpUnitaire > 0 ? p.cumpUnitaire : p.prixAchat);
          final quantiteKg = p == null
              ? 0.0
              : (_unite == _UnitePerte.carton
                  ? _qte * (_formatCartonKg ?? 0)
                  : _qte);
          final valeurEstimee = quantiteKg * cump;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              _TotalPertesBandeau(stream: perteRepo.watchAll()),
              const SizedBox(height: 16),
              SelectorRow(icon: Icons.inventory_2_outlined, label: 'Produit', value: p?.nom ?? 'Aucun produit', onTap: produits.isEmpty ? null : () => _choisirProduit(produits)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _UniteButton(label: 'En kilos', icon: Icons.balance, selected: _unite == _UnitePerte.kg, onTap: () => setState(() { _unite = _UnitePerte.kg; _formatCartonKg = null; _qte = .5; }))),
                const SizedBox(width: 10),
                Expanded(child: _UniteButton(label: 'En cartons', icon: Icons.inventory_2_outlined, selected: _unite == _UnitePerte.carton, onTap: () => setState(() { _unite = _UnitePerte.carton; _formatCartonKg = null; _qte = 1; }))),
              ]),
              if (_unite == _UnitePerte.carton && p != null) ...[
                const SizedBox(height: 12),
                FutureBuilder<List<FormatCartonDisponible>>(
                  future: lotRepo.formatsDisponibles(p.id),
                  builder: (context, formatSnap) {
                    final formats = formatSnap.data ?? const <FormatCartonDisponible>[];
                    if (formatSnap.connectionState == ConnectionState.waiting) {
                      return const LinearProgressIndicator();
                    }
                    if (formats.isEmpty) {
                      return const FieldCard(
                        child: Text(
                          'Aucun carton fermé disponible pour ce produit. Faites un approvisionnement en précisant le format des cartons.',
                          style: TextStyle(color: AppTheme.danger),
                        ),
                      );
                    }
                    if (_formatCartonKg != null &&
                        formats.every((f) => f.formatKg != _formatCartonKg)) {
                      _formatCartonKg = null;
                    }
                    return FieldCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Format du carton perdu',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: formats.map((format) {
                              final selected = format.formatKg == _formatCartonKg;
                              return ChoiceChip(
                                selected: selected,
                                label: Text(
                                  '${format.formatKg.toStringAsFixed(format.formatKg.truncateToDouble() == format.formatKg ? 0 : 1)} kg • ${format.cartonsDisponibles.toStringAsFixed(0)} disponible(s)',
                                ),
                                onSelected: (_) => setState(() {
                                  _formatCartonKg = format.formatKg;
                                  _qte = 1;
                                }),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 12),
              StepperRow(
                icon: Icons.numbers,
                label: _unite == _UnitePerte.kg ? 'Quantité (kg)' : 'Quantité (cartons)',
                value: _unite == _UnitePerte.kg ? _qte.toStringAsFixed(1) : _qte.toStringAsFixed(0),
                onDecrement: _qte > (_unite == _UnitePerte.kg ? .5 : 1) ? () => setState(() => _qte -= (_unite == _UnitePerte.kg ? .5 : 1)) : null,
                onIncrement: () => setState(() => _qte += (_unite == _UnitePerte.kg ? .5 : 1)),
                onSaisieDirecte: (v) => setState(() => _qte = v <= 0 ? (_unite == _UnitePerte.kg ? .5 : 1) : v),
              ),
              if (_unite == _UnitePerte.carton && _formatCartonKg != null) ...[
                const SizedBox(height: 6),
                Text(
                  '= ${quantiteKg.toStringAsFixed(1)} kg (format ${_formatCartonKg!.toStringAsFixed(_formatCartonKg!.truncateToDouble() == _formatCartonKg ? 0 : 1)} kg/carton)',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              SelectorRow(icon: Icons.report_gmailerrorred_outlined, label: 'Motif', value: _motifsLabels[_motif]!, onTap: _choisirMotif),
              const SizedBox(height: 12),
              FieldCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: TextField(
                  controller: _note,
                  decoration: const InputDecoration(border: InputBorder.none, labelText: 'Note (optionnel)', ),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                decoration: BoxDecoration(color: AppTheme.danger.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  const Expanded(child: Text('Valeur estimée (au prix d\'achat / CUMP)', style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w700, fontSize: 14))),
                  Text(Fmt.m(valeurEstimee), style: const TextStyle(color: AppTheme.danger, fontSize: 24, fontWeight: FontWeight.w800)),
                ]),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.danger, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  onPressed: p == null ||
                          _saving ||
                          (_unite == _UnitePerte.carton && _formatCartonKg == null)
                      ? null
                      : () async {
                          setState(() => _saving = true);
                          try {
                            await perteRepo.create(
                              PertesCompanion(
                                produitId: Value(p.id),
                                produitNom: Value(p.nom),
                                // Le repository fige la valeur depuis le CUMP courant.
                                quantite: Value(quantiteKg),
                                motif: Value(_motif),
                                note: Value(_note.text),
                              ),
                              formatCartonKg: _unite == _UnitePerte.carton
                                  ? _formatCartonKg
                                  : null,
                              nbCartons: _unite == _UnitePerte.carton
                                  ? _qte
                                  : null,
                            );
                            if (context.mounted) {
                              showSuccess(context, 'Perte enregistrée');
                              setState(() {
                                _qte = _unite == _UnitePerte.kg ? .5 : 1;
                                _note.clear();
                              });
                            }
                          } catch (e) {
                            if (context.mounted) showError(context, userMessage(e));
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                  icon: const Icon(Icons.warning_amber_rounded),
                  label: Text(_saving ? 'Enregistrement...' : 'Déclarer la perte', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ),
              const SizedBox(height: 24),
              const Text('Pertes récentes', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              StreamBuilder<List<Perte>>(
                stream: perteRepo.watchAll(),
                builder: (context, s) {
                  final pertes = s.data ?? const <Perte>[];
                  if (pertes.isEmpty) return Padding(padding: const EdgeInsets.symmetric(vertical: 16), child: Text('Aucune perte enregistrée', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)));
                  return Column(
                    children: pertes.take(30).map((perte) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 10, offset: const Offset(0, 3))]),
                          child: Row(children: [
                            Container(width: 40, height: 40, decoration: BoxDecoration(color: AppTheme.danger.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.warning_amber_rounded, color: AppTheme.danger, size: 20)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${perte.produitNom} (${perte.quantite.toStringAsFixed(2)} kg)', style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text('${_motifsLabels[perte.motif] ?? perte.motif} • ${Fmt.dt(perte.date)}${perte.statut == 'annulee' ? ' • annulée' : ''}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                              ]),
                            ),
                            Text(Fmt.m(perte.valeur), style: TextStyle(color: perte.statut == 'annulee' ? Theme.of(context).colorScheme.onSurfaceVariant : AppTheme.danger, fontWeight: FontWeight.w800, decoration: perte.statut == 'annulee' ? TextDecoration.lineThrough : null)),
                          ]),
                        ))
                        .toList(),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TotalPertesBandeau extends StatelessWidget {
  final Stream<List<Perte>> stream;
  const _TotalPertesBandeau({required this.stream});
  @override
  Widget build(BuildContext context) => StreamBuilder<List<Perte>>(
        stream: stream,
        builder: (context, snap) {
          final pertes = (snap.data ?? const <Perte>[]).where((p) => p.statut != 'annulee');
          final total = pertes.fold<double>(0, (s, p) => s + p.valeur);
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(color: AppTheme.danger.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded, color: AppTheme.danger),
              const SizedBox(width: 10),
              const Expanded(child: Text('Total des pertes actives', style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w700))),
              Text(Fmt.m(total), style: const TextStyle(color: AppTheme.danger, fontSize: 20, fontWeight: FontWeight.w800)),
            ]),
          );
        },
      );
}

class _UniteButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _UniteButton({required this.label, required this.icon, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: selected ? scheme.primaryContainer : scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? scheme.primary : scheme.outlineVariant, width: selected ? 1.5 : 1),
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, size: 18, color: selected ? scheme.primary : scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Text(label, style: TextStyle(color: selected ? scheme.primary : scheme.onSurface, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}
