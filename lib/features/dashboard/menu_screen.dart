import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shared/widgets/app_bottom_nav.dart';

class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  static const _items = <_MenuItem>[
    _MenuItem('Tableau de bord', Icons.dashboard_rounded, '/dashboard'),
    _MenuItem('Clients et fournisseurs', Icons.groups_rounded, '/tiers'),
    _MenuItem('Dettes et règlements', Icons.account_balance_wallet_rounded, '/tiers'),
    _MenuItem('Factures', Icons.receipt_long_rounded, '/rapports'),
    _MenuItem('Historique des approvisionnements', Icons.history_rounded, '/achats'),
    _MenuItem('Pertes', Icons.warning_amber_rounded, '/pertes'),
    _MenuItem('Retours & Quarantaine', Icons.assignment_return_rounded, '/retours'),
    _MenuItem('Comptabilité', Icons.account_balance_rounded, '/comptabilite'),
    _MenuItem('Rapports', Icons.bar_chart_rounded, '/rapports'),
    _MenuItem('Analyses', Icons.query_stats_rounded, '/analytique'),
    _MenuItem('Paramètres', Icons.settings_rounded, '/parametres'),
    _MenuItem('Assistant IA', Icons.smart_toy_rounded, '/ai'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final content = CustomScrollView(
      slivers: [
        SliverAppBar.large(title: const Text('Menu')),
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverGrid.builder(
            itemCount: _items.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: wide ? 3 : 1,
              mainAxisExtent: 76,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
            ),
            itemBuilder: (context, index) {
              final item = _items[index];
              return Card(
                child: ListTile(
                  minTileHeight: 72,
                  leading: Icon(item.icon, color: Theme.of(context).colorScheme.primary),
                  title: Text(item.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.go(item.route),
                ),
              );
            },
          ),
        ),
      ],
    );
    if (wide) {
      return Scaffold(body: Row(children: [const _SideNav(), Expanded(child: content)]));
    }
    return Scaffold(bottomNavigationBar: const AppBottomNav(), body: content);
  }
}

class _SideNav extends StatelessWidget {
  const _SideNav();
  @override
  Widget build(BuildContext context) => NavigationRail(
        selectedIndex: 4,
        extended: true,
        onDestinationSelected: (index) => context.go(AppBottomNav.destinations[index].route),
        destinations: [
          for (final item in AppBottomNav.destinations)
            NavigationRailDestination(icon: Icon(item.icon), label: Text(item.label)),
        ],
      );
}

class _MenuItem {
  const _MenuItem(this.label, this.icon, this.route);
  final String label;
  final IconData icon;
  final String route;
}
