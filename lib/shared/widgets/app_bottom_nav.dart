import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';



class AppBottomNav extends StatelessWidget {
  const AppBottomNav({super.key});

  static const destinations = <BottomNavDestination>[
    BottomNavDestination('Accueil', Icons.home_rounded, '/'),
    BottomNavDestination('Vendre', Icons.point_of_sale_rounded, '/ventes'),
    BottomNavDestination('Approvisionnement', Icons.local_shipping_rounded, '/achats'),
    BottomNavDestination('Stock', Icons.inventory_2_rounded, '/stock'),
    BottomNavDestination('Menu', Icons.menu_rounded, '/menu'),
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final selectedIndex = destinations.indexWhere((item) => item.route == location);
    return NavigationBar(
      height: 72,
      backgroundColor: Theme.of(context).colorScheme.surface,
      indicatorColor: Theme.of(context).colorScheme.primary.withValues(alpha: .14),
      selectedIndex: selectedIndex < 0 ? 4 : selectedIndex,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (index) {
        final route = destinations[index].route;
        context.go(route);
      },
      destinations: [for (final item in destinations) NavigationDestination(icon: Icon(item.icon), label: item.label)],
    );
  }
}

class BottomNavDestination {
  const BottomNavDestination(this.label, this.icon, this.route);
  final String label;
  final IconData icon;
  final String route;
}
