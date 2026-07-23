import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'premium_widgets.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final width = MediaQuery.of(context).size.width;
    final sections = <_DrawerSection>[
      _DrawerSection('VENTE', Icons.point_of_sale, [('POS Vente', Icons.point_of_sale, '/ventes'), ('Clients', Icons.people, '/tiers')]),
      _DrawerSection('STOCK', Icons.inventory_2, [('Stock', Icons.inventory_2, '/stock'), ('Ouvrir un carton', Icons.open_in_new, '/carton'), ('Pertes', Icons.warning_amber, '/pertes')]),
      _DrawerSection('ACHAT', Icons.shopping_cart, [('Achats & lots', Icons.shopping_cart, '/achats')]),
      _DrawerSection('FINANCE', Icons.payments, [('Caisse & comptabilité', Icons.account_balance, '/comptabilite'), ('Rapports', Icons.bar_chart, '/rapports'), ('Analytique & IA', Icons.query_stats, '/analytique')]),
      _DrawerSection('PARAMÈTRES', Icons.settings, [('Agent IA', Icons.smart_toy, '/ai'), ('Paramètres', Icons.settings, '/parametres'), ('Importation', Icons.upload_file, '/parametres/import')]),
    ];

    return Drawer(
      width: width < 600 ? width * .86 : 360,
      backgroundColor: AppColors.backgroundPrimary,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 18, 14, 20),
              decoration: const BoxDecoration(gradient: AppTheme.appGradient, borderRadius: BorderRadius.only(bottomRight: Radius.circular(30))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Text('🥶', style: TextStyle(fontSize: 34)),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('ColdRoom ERP Pro', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900))),
                  Tooltip(message: 'Fermer le menu', child: IconButton(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close, color: Colors.white))),
                ]),
                const SizedBox(height: 8),
                const Text('V3 Enterprise · POS · Stock · Finance', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                const SizedBox(height: 14),
                const StatusChip(label: 'Données locales sécurisées', color: Colors.white),
              ]),
            ),
            const SizedBox(height: 10),
            _DrawerTile(label: 'Accueil', icon: Icons.home_rounded, route: '/', active: location == '/'),
            _DrawerTile(label: 'Tableau de bord', icon: Icons.dashboard, route: '/dashboard', active: location == '/dashboard'),
            for (final section in sections) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
                child: Row(children: [
                  Icon(section.icon, color: AppTheme.primaryOnDark, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text(section.title, style: const TextStyle(color: AppColors.textMuted, fontWeight: FontWeight.w900, letterSpacing: .8))),
                ]),
              ),
              for (final item in section.items) _DrawerTile(label: item.$1, icon: item.$2, route: item.$3, active: location == item.$3),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final String route;
  final bool active;
  const _DrawerTile({required this.label, required this.icon, required this.route, this.active = false});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          gradient: active ? LinearGradient(colors: [AppTheme.primaryOnDark.withValues(alpha: .22), AppColors.surfaceBrown]) : null,
          color: active ? null : AppColors.surfacePrimary,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: active ? AppTheme.primaryOnDark : AppColors.borderSoft),
        ),
        child: ListTile(
          minTileHeight: 50,
          leading: Icon(icon, color: active ? AppTheme.primaryOnDark : AppColors.textSecondary),
          title: Text(label, style: TextStyle(color: active ? AppColors.textPrimary : AppColors.textSecondary, fontWeight: active ? FontWeight.w900 : FontWeight.w700)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.textMuted),
          onTap: () {
            Navigator.pop(context);
            context.go(route);
          },
        ),
      );
}

class _DrawerSection {
  final String title;
  final IconData icon;
  final List<(String, IconData, String)> items;
  const _DrawerSection(this.title, this.icon, this.items);
}
