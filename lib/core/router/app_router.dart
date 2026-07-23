import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/achats/achats_screen.dart';
import '../../features/ai_agent/ai_agent_screen.dart';
import '../../features/analytique/analytique_screen.dart';
import '../../features/auth/login_screen.dart';
import '../../features/auth/setup_wizard_screen.dart';
import '../../features/comptabilite/comptabilite_screen.dart';
import '../../features/cartons/cartons_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/dashboard/menu_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/help/help_screen.dart';
import '../../features/parametres/import_screen.dart';
import '../../features/parametres/parametres_screen.dart';
import '../../features/pertes/pertes_screen.dart';
import '../../features/rapports/rapports_screen.dart';
import '../../features/rapports/journal_caisse_screen.dart';
import '../../features/rapports/rapport_mensuel_screen.dart';
import '../../features/rapports/bilan_annuel_screen.dart';
import '../../features/retours/retours_screen.dart';
import '../../features/stock/stock_screen.dart';
import '../../features/tiers/tiers_screen.dart';
import '../../features/ventes/ventes_screen.dart';
import '../services/auth_service.dart';

/// Registre unique des routes exposées par l'application.
/// Les tests vérifient son unicité afin d'éviter les routes oubliées ou
/// dupliquées lors de l'ajout d'un module.
const appRoutePaths = <String>[
  '/setup',
  '/login',
  '/',
  '/dashboard',
  '/aide',
  '/stock',
  '/carton',
  '/ventes',
  '/achats',
  '/tiers',
  '/pertes',
  '/comptabilite',
  '/rapports',
  '/rapports/journal',
  '/rapports/mensuel',
  '/rapports/bilan',
  '/retours',
  '/analytique',
  '/parametres',
  '/parametres/import',
  '/menu',
  '/ai',
];

final appRouterProvider = Provider<GoRouter>((ref) {
  final auth = ref.watch(authProvider);
  final authNotifier = ref.read(authProvider.notifier);
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) async {
      final setupDone = await authNotifier.isSetupComplete();
      final loggingIn = state.matchedLocation == '/login';
      final settingUp = state.matchedLocation == '/setup';
      final authOk = auth;

      if (!setupDone) {
        if (settingUp) return null;
        return '/setup';
      }
      if (settingUp) return authOk ? '/' : '/login';
      if (!authOk && !loggingIn) return '/login';
      if (authOk && loggingIn) return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/setup', builder: (_, __) => const SetupWizardScreen()),
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/', builder: (_, __) => const HomeScreen()),
      GoRoute(path: '/dashboard', builder: (_, __) => const DashboardScreen()),
      GoRoute(path: '/aide', builder: (_, __) => const HelpScreen()),
      GoRoute(path: '/stock', builder: (_, __) => const StockScreen()),
      GoRoute(path: '/carton', builder: (_, __) => const CartonsScreen()),
      GoRoute(path: '/ventes', builder: (_, __) => const VentesScreen()),
      GoRoute(path: '/achats', builder: (_, __) => const AchatsScreen()),
      GoRoute(path: '/tiers', builder: (_, __) => const TiersScreen()),
      GoRoute(path: '/pertes', builder: (_, __) => const PertesScreen()),
      GoRoute(path: '/comptabilite', builder: (_, __) => const ComptabiliteScreen()),
      GoRoute(path: '/rapports', builder: (_, __) => const RapportsScreen()),
      GoRoute(path: '/rapports/journal', builder: (_, __) => const JournalCaisseScreen()),
      GoRoute(path: '/rapports/mensuel', builder: (_, __) => const RapportMensuelScreen()),
      GoRoute(path: '/rapports/bilan', builder: (_, __) => const BilanAnnuelScreen()),
      GoRoute(path: '/retours', builder: (_, __) => const RetoursScreen()),
      GoRoute(path: '/analytique', builder: (_, __) => const AnalytiqueScreen()),
      GoRoute(path: '/parametres', builder: (_, __) => const ParametresScreen()),
      GoRoute(path: '/parametres/import', builder: (_, __) => const ImportScreen()),
      GoRoute(path: '/menu', builder: (_, __) => const MenuScreen()),
      GoRoute(path: '/ai', builder: (_, __) => const AiAgentScreen()),
    ],
  );
});
