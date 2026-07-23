import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/pdf_service.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../data/database/database.dart';
import '../../data/repositories/lot_repository.dart';
import '../../data/repositories/produit_repository.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class StockScreen extends ConsumerStatefulWidget {
  const StockScreen({super.key});

  @override
  ConsumerState<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends ConsumerState<StockScreen> {
  final _search = TextEditingController();
  bool _exporting = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lotRepo = ref.watch(lotRepositoryProvider);
    final produitRepo = ref.watch(produitRepositoryProvider);
    return Scaffold(
      bottomNavigationBar: const AppBottomNav(),
      body: SafeArea(
        child: StreamBuilder<List<Produit>>(
          stream: produitRepo.watchAll(),
          builder: (context, productSnapshot) {
            final products = productSnapshot.data ?? const <Produit>[];
            final productById = {for (final product in products) product.id: product};
            return StreamBuilder<List<LotsStockData>>(
              stream: lotRepo.watchTousLotsActifs(),
              builder: (context, lotSnapshot) {
                if (!productSnapshot.hasData || !lotSnapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final query = _search.text.trim().toLowerCase();
                final allLots = lotSnapshot.data!;
                final lots = allLots.where((lot) {
                  final product = productById[lot.produitId];
                  return query.isEmpty ||
                      lot.reference.toLowerCase().contains(query) ||
                      (product?.nom.toLowerCase().contains(query) ?? false);
                }).toList(growable: false);
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final desktop = constraints.maxWidth >= 900;
                    return ListView(
                      padding: EdgeInsets.fromLTRB(desktop ? 28 : 16, 16, desktop ? 28 : 16, 28),
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1350),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Header(
                                  exporting: _exporting,
                                  onPrint: () => _export(allLots, productById, share: false),
                                  onDownload: () => _export(allLots, productById, share: true),
                                ),
                                const SizedBox(height: 16),
                                _Metrics(lots: allLots),
                                const SizedBox(height: 16),
                                TextField(
                                  controller: _search,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    hintText: 'Rechercher un produit ou une référence de lot',
                                    prefixIcon: const Icon(Icons.search_rounded),
                                    suffixIcon: query.isEmpty
                                        ? null
                                        : IconButton(
                                            onPressed: () {
                                              _search.clear();
                                              setState(() {});
                                            },
                                            icon: const Icon(Icons.clear_rounded),
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                if (lots.isEmpty)
                                  _EmptyStock(hasProducts: products.isNotEmpty)
                                else if (desktop)
                                  _LotsTable(lots: lots, productById: productById)
                                else
                                  _LotsCards(lots: lots, productById: productById),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _export(List<LotsStockData> lots, Map<int, Produit> products, {required bool share}) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      if (share) {
        await PdfService.partagerStockLots(lots: lots, produits: products);
      } else {
        await PdfService.imprimerStockLots(lots: lots, produits: products);
      }
    } catch (error) {
      if (mounted) showError(context, 'Export du stock impossible : $error');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.exporting, required this.onPrint, required this.onDownload});
  final bool exporting;
  final VoidCallback onPrint;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tableau de bord des lots', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
            Text('Le stock réel provient uniquement des approvisionnements et des mouvements validés.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(onPressed: exporting ? null : onPrint, icon: const Icon(Icons.print_rounded), label: const Text('Imprimer')),
            FilledButton.icon(onPressed: exporting ? null : onDownload, icon: const Icon(Icons.picture_as_pdf_rounded), label: Text(exporting ? 'Préparation…' : 'Télécharger PDF')),
          ],
        ),
      ],
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics({required this.lots});
  final List<LotsStockData> lots;

  @override
  Widget build(BuildContext context) {
    final cartons = lots.fold<double>(0, (sum, lot) => sum + (lot.nbCartonsRestant ?? 0));
    final kg = lots.fold<double>(0, (sum, lot) => sum + lot.quantiteRestante);
    final value = lots.fold<double>(0, (sum, lot) => sum + lot.quantiteRestante * (lot.coutReelUnitaire ?? lot.prixUnitaire));
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000 ? 4 : constraints.maxWidth >= 600 ? 2 : 1;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: columns == 1 ? 3.2 : 1.9,
          children: [
            _Metric('Lots actifs', '${lots.length}', Icons.layers_rounded),
            _Metric('Cartons fermés', cartons.toStringAsFixed(0), Icons.inventory_2_rounded),
            _Metric('Quantité disponible', '${kg.toStringAsFixed(2)} kg', Icons.scale_rounded),
            _Metric('Valeur au coût', Fmt.m(value), Icons.account_balance_wallet_rounded),
          ],
        );
      },
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(backgroundColor: theme.colorScheme.primaryContainer, child: Icon(icon, color: theme.colorScheme.primary)),
            const SizedBox(width: 12),
            Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)), Text(label, style: TextStyle(color: theme.colorScheme.onSurfaceVariant))])),
          ],
        ),
      ),
    );
  }
}

class _LotsTable extends StatelessWidget {
  const _LotsTable({required this.lots, required this.productById});
  final List<LotsStockData> lots;
  final Map<int, Produit> productById;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('Produit')),
              DataColumn(label: Text('Lot')),
              DataColumn(label: Text('Format')),
              DataColumn(label: Text('Cartons')),
              DataColumn(label: Text('Quantité')),
              DataColumn(label: Text('Coût/kg')),
              DataColumn(label: Text('Prix carton')),
              DataColumn(label: Text('Prix/kg')),
              DataColumn(label: Text('Entrée')),
              DataColumn(label: Text('Péremption')),
            ],
            rows: lots.map((lot) {
              final product = productById[lot.produitId];
              return DataRow(cells: [
                DataCell(Text(product?.nom ?? 'Produit #${lot.produitId}')),
                DataCell(Text(lot.reference)),
                DataCell(Text('${(lot.formatPackKg ?? 0).toStringAsFixed(1)} kg')),
                DataCell(Text((lot.nbCartonsRestant ?? 0).toStringAsFixed(0))),
                DataCell(Text('${lot.quantiteRestante.toStringAsFixed(2)} kg')),
                DataCell(Text(Fmt.m(lot.coutReelUnitaire ?? lot.prixUnitaire))),
                DataCell(Text(Fmt.m(lot.prixGrosPack ?? 0))),
                DataCell(Text(Fmt.m(lot.prixDetailKg ?? 0))),
                DataCell(Text(Fmt.d(lot.dateEntree))),
                DataCell(Text(lot.datePeremption == null ? '—' : Fmt.d(lot.datePeremption!))),
              ]);
            }).toList(growable: false),
          ),
        ),
      );
}

class _LotsCards extends StatelessWidget {
  const _LotsCards({required this.lots, required this.productById});
  final List<LotsStockData> lots;
  final Map<int, Produit> productById;

  @override
  Widget build(BuildContext context) => Column(
        children: lots.map((lot) {
          final product = productById[lot.produitId];
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ExpansionTile(
              leading: const Icon(Icons.inventory_2_rounded),
              title: Text(product?.nom ?? 'Produit #${lot.produitId}', style: const TextStyle(fontWeight: FontWeight.w900)),
              subtitle: Text('${lot.reference} • ${lot.quantiteRestante.toStringAsFixed(2)} kg'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                _InfoRow('Format du carton', '${(lot.formatPackKg ?? 0).toStringAsFixed(1)} kg'),
                _InfoRow('Cartons restants', (lot.nbCartonsRestant ?? 0).toStringAsFixed(0)),
                _InfoRow('Coût réel par kg', Fmt.m(lot.coutReelUnitaire ?? lot.prixUnitaire)),
                _InfoRow('Prix de vente carton', Fmt.m(lot.prixGrosPack ?? 0)),
                _InfoRow('Prix de vente kg', Fmt.m(lot.prixDetailKg ?? 0)),
                _InfoRow('Date d’entrée', Fmt.d(lot.dateEntree)),
                _InfoRow('Péremption', lot.datePeremption == null ? 'Non renseignée' : Fmt.d(lot.datePeremption!)),
              ],
            ),
          );
        }).toList(growable: false),
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [Expanded(child: Text(label)), Text(value, style: const TextStyle(fontWeight: FontWeight.w800))]),
      );
}

class _EmptyStock extends StatelessWidget {
  const _EmptyStock({required this.hasProducts});
  final bool hasProducts;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              const Icon(Icons.inventory_2_outlined, size: 52),
              const SizedBox(height: 12),
              Text(hasProducts ? 'Aucun lot actif' : 'Catalogue produit vide', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              Text(
                hasProducts
                    ? 'Enregistrez un approvisionnement pour créer les lots et les quantités de stock.'
                    : 'Importez d’abord les noms des produits en JSON depuis les paramètres, puis effectuez un approvisionnement.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => context.go(hasProducts ? '/achats' : '/parametres'),
                icon: Icon(hasProducts ? Icons.local_shipping_rounded : Icons.settings_rounded),
                label: Text(hasProducts ? 'Réapprovisionner' : 'Ouvrir les paramètres'),
              ),
            ],
          ),
        ),
      );
}
