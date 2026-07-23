import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/printing/printer_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../core/services/smart_advice_service.dart';
import '../../data/database/database.dart';
import '../../data/repositories/facture_repository.dart';
import '../../data/repositories/lot_repository.dart';
import '../../data/repositories/produit_repository.dart';
import '../../data/repositories/tiers_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';
import '../../shared/widgets/field_row.dart';
import '../../shared/widgets/confirmation_dialog.dart';
import 'notifiers/ventes_notifier.dart';

class VentesScreen extends ConsumerStatefulWidget {
  const VentesScreen({super.key});

  @override
  ConsumerState<VentesScreen> createState() => _VentesScreenState();
}

class _VentesScreenState extends ConsumerState<VentesScreen> {
  final _searchController = TextEditingController();
  final _clientController = TextEditingController(text: 'Client comptoir');

  Produit? _produit;
  ModeVente _mode = ModeVente.kg;
  double _qte = 1;
  double? _format;
  int? _clientId;
  bool _saving = false;

  @override
  void dispose() {
    _searchController.dispose();
    _clientController.dispose();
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
          ...produits.map((p) => ListTile(leading: const Icon(Icons.shopping_bag_outlined, color: AppTheme.primary), title: Text(p.nom), onTap: () => Navigator.pop(context, p))),
        ],
      ),
    );
    if (choix != null) setState(() { _produit = choix; _qte = _mode == ModeVente.kg ? .5 : 1; });
  }

  Future<void> _choisirClient() async {
    final clients = await ref.read(tiersRepositoryProvider).watchClients().first;
    if (!mounted) return;
    final choix = await showModalBottomSheet<Client?>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Sélectionner un client',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: const Text('Client comptoir'),
              subtitle: const Text('Vente comptant uniquement'),
              onTap: () => Navigator.pop(context),
            ),
            ...clients.map(
              (client) => ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(client.nom),
                subtitle: client.telephone == null
                    ? null
                    : Text(client.telephone!),
                trailing: client.id == _clientId
                    ? const Icon(Icons.check, color: AppTheme.primary)
                    : null,
                onTap: () => Navigator.pop(context, client),
              ),
            ),
            if (clients.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Aucun client enregistré. Ajoutez d’abord le client dans le module Clients.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    _clientId = choix?.id;
    _clientController.text = choix?.nom ?? 'Client comptoir';
    ref
        .read(ventesNotifierProvider.notifier)
        .setClient(_clientId, _clientController.text);
    if (mounted) setState(() {});
  }


  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(produitRepositoryProvider);
    final state = ref.watch(ventesNotifierProvider);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.canPop() ? context.pop() : context.go('/')),
        title: const Text('POS Vente', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              onPressed: () => _showCart(state),
              icon: Badge(
                backgroundColor: AppTheme.primary,
                label: Text('${state.articlesCount}'),
                child: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const AppBottomNav(),
      body: StreamBuilder<List<Produit>>(
        stream: repo.watchAll(),
        builder: (context, snap) {
          final produits = snap.data ?? const <Produit>[];
          final query = _searchController.text.trim().toLowerCase();
          final produitsFiltres = query.isEmpty
              ? produits
              : produits.where((p) => p.nom.toLowerCase().contains(query) || p.code.toLowerCase().contains(query)).toList(growable: false);
          if (_produit == null && produitsFiltres.isNotEmpty) {
            _produit = produitsFiltres.first;
          } else if (_produit != null && produitsFiltres.every((p) => p.id != _produit!.id)) {
            _produit = produitsFiltres.isEmpty ? null : produitsFiltres.first;
          }
          final p = _produit;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              _InvoiceTotalHeader(
                total: state.total,
                articles: state.articlesCount,
                onTap: () => _showCart(state),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  hintText: 'Rechercher un produit',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_searchController.clear)),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              SelectorRow(icon: Icons.shopping_bag_outlined, label: 'Produit', value: p?.nom ?? 'Aucun produit', onTap: produitsFiltres.isEmpty ? null : () => _choisirProduit(produitsFiltres)),
              const SizedBox(height: 12),
              SelectorRow(icon: Icons.person_outline, label: 'Client', value: _clientController.text.isEmpty ? 'Client comptoir' : _clientController.text, onTap: _choisirClient),
              const SizedBox(height: 12),
              FieldCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  secondary: const FieldIcon(Icons.credit_card),
                  title: const Text('Vente à crédit', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  subtitle: state.credit ? const Text('Un client nominatif est requis', style: TextStyle(fontSize: 12, color: AppTheme.danger)) : null,
                  value: state.credit,
                  activeColor: AppTheme.primary,
                  onChanged: (value) {
                    try {
                      ref.read(ventesNotifierProvider.notifier).setCredit(value);
                    } catch (e) {
                      showError(context, userMessage(e));
                    }
                  },
                ),
              ),
              if (p != null) ...[
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: _ModeButton(label: 'Au kg', icon: Icons.balance, selected: _mode == ModeVente.kg, onTap: () => setState(() { _mode = ModeVente.kg; _qte = .5; _format = null; }))),
                  const SizedBox(width: 8),
                  Expanded(child: _ModeButton(label: 'Demi-carton', icon: Icons.inventory_outlined, selected: _mode == ModeVente.demiCarton, onTap: () => setState(() { _mode = ModeVente.demiCarton; _qte = 1; _format = null; }))),
                  const SizedBox(width: 8),
                  Expanded(child: _ModeButton(label: 'Au carton', icon: Icons.inventory_2_outlined, selected: _mode == ModeVente.carton, onTap: () => setState(() { _mode = ModeVente.carton; _qte = 1; _format = null; }))),
                ]),
                if (_mode == ModeVente.carton)
                  _buildVenteCarton(p, state)
                else if (_mode == ModeVente.demiCarton)
                  _buildVenteDemiCarton(p)
                else
                  ..._buildVenteKg(p),
              ],
              if (state.panier.isNotEmpty) ...[
                const SizedBox(height: 20),
                const Text('Panier actuel', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
                ...state.panier.entries.map(
                  (e) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text('${e.value.nom} — ${e.value.modeVente.label}${e.value.formatPackKg != null ? ' (${e.value.formatPackKg!.toStringAsFixed(0)}kg)' : ''}'),
                      subtitle: Text('${e.value.quantite} × ${Fmt.m(e.value.prixUnitaire)}'),
                      trailing: IconButton(
                        tooltip: 'Retirer du panier',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final confirme = await confirmerActionSensible(
                            context,
                            titre: 'Retirer cet article ?',
                            message: '${e.value.nom} sera retiré de la facture en cours.',
                            confirmer: 'Retirer',
                            icon: Icons.delete_outline,
                          );
                          if (confirme) {
                            ref.read(ventesNotifierProvider.notifier).retirerDuPanier(e.key);
                          }
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  /// Vente au kilogramme : quantité et prix sont exprimés en kg.
  List<Widget> _buildVenteKg(Produit p) {
    return [
      const SizedBox(height: 12),
      FutureBuilder<double>(
        future: ref
            .read(ventesNotifierProvider.notifier)
            .prixReferenceReel(p, ModeVente.kg),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snap.hasError) {
            return _erreurStock(snap.error!);
          }
          final prix = snap.data!;
          final total = prix * _qte;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StepperRow(
                icon: Icons.numbers,
                label: 'Quantité (kg)',
                value: _qte.toStringAsFixed(1),
                onDecrement:
                    _qte > .5 ? () => setState(() => _qte -= .5) : null,
                onIncrement: () => setState(() => _qte += .5),
                onSaisieDirecte: (v) =>
                    setState(() => _qte = v <= 0 ? .5 : v),
              ),
              const SizedBox(height: 12),
              _ligneMontant('Prix unitaire (kg)', prix),
              const SizedBox(height: 12),
              _bandeauTotal(total),
              const SizedBox(height: 16),
              _boutonAjouterPanier(
                actif: _qte > 0,
                onPressed: () => ref
                    .read(ventesNotifierProvider.notifier)
                    .ajouterAuPanier(
                      p,
                      quantite: _qte,
                      modeVente: ModeVente.kg,
                      prixUnitaire: prix,
                    ),
              ),
              const SizedBox(height: 12),
              _boutonValider(),
            ],
          );
        },
      ),
    ];
  }

  /// Le demi-carton est une unité commerciale. La quantité saisie représente
  /// un nombre de demi-cartons, et non un nombre de kilogrammes.
  Widget _buildVenteDemiCarton(Produit p) {
    return FutureBuilder<List<FormatDemiCartonDisponible>>(
      future: ref
          .read(ventesNotifierProvider.notifier)
          .formatsDemiDisponibles(p.id),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) return _erreurStock(snap.error!);
        final formats = snap.data!;
        if (formats.isEmpty) {
          return _erreurStock(
            'Aucun demi-carton disponible pour ce produit.',
          );
        }
        if (_format == null || formats.every((f) => f.formatKg != _format)) {
          _format = formats.length == 1 ? formats.first.formatKg : null;
        }
        final selection = formats.where((f) => f.formatKg == _format).toList();
        final prix = selection.isEmpty ? 0.0 : selection.first.prixVenteDemiPack;
        final maxUnites =
            selection.isEmpty ? 0.0 : selection.first.demiPacksDisponibles.floorToDouble();
        final poidsDemi =
            selection.isEmpty ? 0.0 : selection.first.poidsDemiPackKg;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 14),
            Text(
              'Format du carton d’origine',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: formats.map((f) {
                final selectionne = f.formatKg == _format;
                return _FormatChip(
                  label:
                      '${f.formatKg.toStringAsFixed(f.formatKg.truncateToDouble() == f.formatKg ? 0 : 1)} kg',
                  sousTitre:
                      '${Fmt.m(f.prixVenteDemiPack)} / demi • ${f.demiPacksDisponibles.floor()} dispo.',
                  selectionne: selectionne,
                  onTap: () => setState(() {
                    _format = f.formatKg;
                    _qte = 1;
                  }),
                );
              }).toList(),
            ),
            if (_format != null) ...[
              const SizedBox(height: 14),
              StepperRow(
                icon: Icons.numbers,
                label: 'Nombre de demi-cartons',
                value: _qte.toStringAsFixed(0),
                onDecrement:
                    _qte > 1 ? () => setState(() => _qte -= 1) : null,
                onIncrement: _qte >= maxUnites
                    ? null
                    : () => setState(() => _qte += 1),
                onSaisieDirecte: (v) => setState(
                  () => _qte = v <= 0 ? 1 : v.floorToDouble(),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Poids sorti: ${(_qte * poidsDemi).toStringAsFixed(2)} kg',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              _ligneMontant('Prix unitaire (demi-carton)', prix),
              const SizedBox(height: 12),
              _bandeauTotal(prix * _qte),
              const SizedBox(height: 16),
              _boutonAjouterPanier(
                actif: _qte > 0 && _qte <= maxUnites,
                onPressed: () => ref
                    .read(ventesNotifierProvider.notifier)
                    .ajouterAuPanier(
                      p,
                      quantite: _qte,
                      modeVente: ModeVente.demiCarton,
                      prixUnitaire: prix,
                      formatPackKg: _format,
                    ),
              ),
              const SizedBox(height: 12),
              _boutonValider(),
            ],
          ],
        );
      },
    );
  }

  Widget _erreurStock(Object erreur) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.danger.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: AppTheme.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                erreur is String ? erreur : userMessage(erreur),
                style: const TextStyle(
                  color: AppTheme.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );

  /// Vente au carton : le format DOIT être choisi parmi les lots réellement
  /// disponibles pour ce produit — jamais un format par défaut, pour ne
  /// jamais mélanger silencieusement des cartons de 10kg et de 15kg par
  /// exemple. Le prix affiché est celui réellement saisi à l'approvisionnement
  /// pour ce format précis (lot FEFO le plus ancien), pas une valeur générique.
  Widget _buildVenteCarton(Produit p, VentesState state) {
    return FutureBuilder<List<FormatCartonDisponible>>(
      future: ref.read(ventesNotifierProvider.notifier).formatsDisponibles(p.id),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator()));
        }
        final formats = snap.data!;
        if (formats.isEmpty) {
          return Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppTheme.danger.withValues(alpha: .08), borderRadius: BorderRadius.circular(14)),
            child: const Row(children: [
              Icon(Icons.error_outline, color: AppTheme.danger),
              SizedBox(width: 10),
              Expanded(child: Text('Aucun carton disponible pour ce produit. Effectuez un réapprovisionnement.', style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w600))),
            ]),
          );
        }
        // Reformate _format si le format sélectionné n'existe plus, ou
        // sélectionne le seul format disponible par défaut.
        if (_format == null || formats.every((f) => f.formatKg != _format)) {
          _format = formats.length == 1 ? formats.first.formatKg : null;
        }
        final formatChoisi = formats.where((f) => f.formatKg == _format).toList();
        final prix = formatChoisi.isEmpty ? 0.0 : formatChoisi.first.prixVenteCarton;
        final maxCartons = formatChoisi.isEmpty ? 0.0 : formatChoisi.first.cartonsDisponibles;
        final total = prix * _qte;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 14),
          Text('Format de carton disponible', style: TextStyle(fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(spacing: 10, runSpacing: 10, children: formats.map((f) {
            final selectionne = f.formatKg == _format;
            return _FormatChip(
              label: '${f.formatKg.toStringAsFixed(f.formatKg.truncateToDouble() == f.formatKg ? 0 : 1)} kg',
              sousTitre: '${Fmt.m(f.prixVenteCarton)} • ${f.cartonsDisponibles.toStringAsFixed(0)} dispo.',
              selectionne: selectionne,
              onTap: () => setState(() { _format = f.formatKg; _qte = 1; }),
            );
          }).toList()),
          if (_format != null) ...[
            const SizedBox(height: 14),
            StepperRow(
              icon: Icons.numbers,
              label: 'Quantité (cartons)',
              value: _qte.toStringAsFixed(0),
              onDecrement: _qte > 1 ? () => setState(() => _qte -= 1) : null,
              onIncrement: _qte >= maxCartons ? null : () => setState(() => _qte += 1),
              onSaisieDirecte: (v) => setState(() => _qte = v <= 0 ? 1 : v.roundToDouble()),
            ),
            if (_qte > maxCartons)
              const Padding(padding: EdgeInsets.only(top: 6), child: Text('Quantité au-delà du stock disponible pour ce format.', style: TextStyle(color: AppTheme.danger, fontSize: 12))),
            const SizedBox(height: 12),
            _ligneMontant('Prix unitaire (carton)', prix),
            const SizedBox(height: 12),
            _bandeauTotal(total),
            const SizedBox(height: 16),
            _boutonAjouterPanier(
              actif: _qte <= maxCartons && _qte > 0,
              onPressed: () => ref.read(ventesNotifierProvider.notifier).ajouterAuPanier(p, quantite: _qte, modeVente: ModeVente.carton, prixUnitaire: prix, formatPackKg: _format),
            ),
            const SizedBox(height: 12),
            _boutonValider(),
          ],
        ]);
      },
    );
  }

  Widget _ligneMontant(String label, double montant) => FieldCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 15))),
          Text(Fmt.m(montant), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _bandeauTotal(double total) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: .08), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          const Expanded(child: Text('Montant total', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 15))),
          Text(Fmt.m(total), style: const TextStyle(color: AppTheme.primary, fontSize: 28, fontWeight: FontWeight.w800)),
        ]),
      );

  Widget _boutonAjouterPanier({required bool actif, required VoidCallback onPressed}) => SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          onPressed: actif ? onPressed : null,
          icon: const Icon(Icons.shopping_cart_outlined),
          label: const Text('Ajouter au panier', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
      );

  Widget _boutonValider() {
    final state = ref.watch(ventesNotifierProvider);
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), side: const BorderSide(color: AppTheme.primary)),
        onPressed: state.panier.isEmpty || _saving || (state.credit && _clientId == null)
            ? null
            : () => _validate(state),
        icon: const Icon(Icons.check_circle_outline),
        label: Text(_saving ? 'Validation...' : 'Valider la vente', style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }

  Future<void> _showCart(VentesState s) => showModalBottomSheet(
        context: context,
        builder: (c) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Panier', style: Theme.of(c).textTheme.titleLarge),
            ...s.panier.values.map((l) => ListTile(title: Text(l.nom), subtitle: Text(l.modeVente.label), trailing: Text(Fmt.m(l.total)))),
            const Divider(),
            ListTile(title: const Text('Client'), trailing: Text(s.client)),
            ListTile(title: const Text('Total général'), trailing: Text(Fmt.m(s.total), style: const TextStyle(fontWeight: FontWeight.bold))),
            TextButton(
              onPressed: () async {
                final confirme = await confirmerActionSensible(
                  c,
                  titre: 'Vider le panier ?',
                  message: 'Tous les articles de cette facture seront retirés. Cette action ne peut pas être annulée.',
                  confirmer: 'Vider le panier',
                  icon: Icons.remove_shopping_cart_outlined,
                );
                if (!confirme || !c.mounted) return;
                ref.read(ventesNotifierProvider.notifier).viderPanier();
                Navigator.pop(c);
              },
              child: const Text('Vider'),
            ),
          ],
        ),
      );

  Future<void> _validate(VentesState s) async {
    ref
        .read(ventesNotifierProvider.notifier)
        .setClient(_clientId, _clientController.text);
    setState(() => _saving = true);
    final result = await ref.read(ventesNotifierProvider.notifier).validerVente();
    if (!mounted) return;
    setState(() => _saving = false);
    result.when(
      data: (numero) async {
        final factureRepo = ref.read(factureRepositoryProvider);
        final facture = await factureRepo.findByNumero(numero);
        final lignesDb = facture == null ? <LignesFactureData>[] : await factureRepo.lignesFacture(facture.id);
        final printResult = await ref.read(printerServiceProvider).printThermalIfAvailable(
              numero: numero,
              entreprise: 'ColdRoom ERP Pro',
              telephone: '',
              client: facture?.clientNom ?? (_clientController.text.trim().isEmpty ? 'Client comptoir' : _clientController.text.trim()),
              date: facture?.date ?? DateTime.now(),
              lignes: lignesDb.map((l) => PrinterReceiptLine(nom: '${l.produitNom} • ${l.unite ?? ''} • ${l.codeLot ?? 'Lot non renseigné'}${l.formatPack == null ? '' : ' • carton ${l.formatPack!.toStringAsFixed(0)} kg'}', quantite: l.quantite, prixUnitaire: l.prixUnitaire, total: l.total)).toList(),
              total: facture?.total ?? 0,
            );
        if (!mounted) return;
        await ref.read(smartAdviceProvider).evaluate();
        final message = 'Vente enregistrée avec succès. Facture $numero générée avec succès. ${printResult.message}';
        showSuccess(context, message);
      },
      error: (e, _) => showError(context, userMessage(e)),
      loading: () {},
    );
  }
}


class _InvoiceTotalHeader extends StatelessWidget {
  final double total;
  final int articles;
  final VoidCallback onTap;

  const _InvoiceTotalHeader({
    required this.total,
    required this.articles,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.receipt_long_rounded,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TOTAL DE LA FACTURE',
                      style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        letterSpacing: .6,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$articles article${articles > 1 ? 's' : ''} • toucher pour voir le panier',
                      style: TextStyle(
                        color: scheme.onPrimaryContainer.withValues(alpha: .75),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                Fmt.m(total),
                style: TextStyle(
                  color: scheme.onPrimaryContainer,
                  fontWeight: FontWeight.w900,
                  fontSize: 25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _ModeButton({required this.label, required this.icon, required this.selected, required this.onTap});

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

class _FormatChip extends StatelessWidget {
  final String label;
  final String sousTitre;
  final bool selectionne;
  final VoidCallback onTap;
  const _FormatChip({required this.label, required this.sousTitre, required this.selectionne, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selectionne ? scheme.primary : scheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selectionne ? scheme.primary : scheme.outlineVariant, width: selectionne ? 1.5 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: TextStyle(color: selectionne ? scheme.onPrimary : scheme.onSurface, fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 2),
          Text(sousTitre, style: TextStyle(color: selectionne ? scheme.onPrimary : scheme.onSurfaceVariant, fontSize: 11)),
        ]),
      ),
    );
  }
}
