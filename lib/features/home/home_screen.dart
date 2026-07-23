import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/smart_advice_service.dart';

import '../../shared/widgets/app_bottom_nav.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _controller = PageController();
  Timer? _timer;
  int _index = 0;

  static const _slides = <_InspirationSlide>[
    _InspirationSlide(
      asset: 'assets/inspiration/sunrise.jpg',
      verse: 'Sois fort et courageux.',
      reference: 'Josué 1:9',
      message: 'Commence cette journée avec foi, discipline et confiance.',
    ),
    _InspirationSlide(
      asset: 'assets/inspiration/forest.jpg',
      verse: 'Ne crains rien, car je suis avec toi.',
      reference: 'Ésaïe 41:10',
      message: 'Chaque décision juste construit une entreprise plus solide.',
    ),
    _InspirationSlide(
      asset: 'assets/inspiration/ocean.jpg',
      verse: 'Je puis tout par celui qui me fortifie.',
      reference: 'Philippiens 4:13',
      message: 'Travaille avec excellence et garde l’espérance dans les défis.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showSmartAdvice());
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_index + 1) % _slides.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
      );
    });
  }


  Future<void> _showSmartAdvice() async {
    final advices = await ref.read(smartAdviceProvider).evaluate();
    if (!mounted || advices.isEmpty) return;
    const priority = <AdviceLevel, int>{
      AdviceLevel.critical: 4,
      AdviceLevel.warning: 3,
      AdviceLevel.success: 2,
      AdviceLevel.information: 1,
    };
    advices.sort((a, b) => priority[b.level]!.compareTo(priority[a.level]!));
    // L'entrée dans la plage horaire la plus active doit toujours être
    // signalée immédiatement, même si d'autres conseils sont disponibles.
    final peakAdvices = advices.where((a) => a.key.startsWith('peak-hour-'));
    final advice = peakAdvices.isNotEmpty ? peakAdvices.first : advices.first;
    if (!await ref.read(smartAdviceProvider).shouldShowInApp(advice) || !mounted) return;
    final theme = Theme.of(context);
    final color = switch (advice.level) {
      AdviceLevel.critical => theme.colorScheme.error,
      AdviceLevel.warning => Colors.orange.shade800,
      AdviceLevel.success => Colors.green.shade700,
      AdviceLevel.information => theme.colorScheme.primary,
    };
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.lightbulb_rounded, color: color, size: 36),
        title: Text(advice.title),
        content: Text(advice.message),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Compris'))],
      ),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      bottomNavigationBar: const AppBottomNav(),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth >= 900;
            final carousel = ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Stack(
                children: [
                  PageView.builder(
                    controller: _controller,
                    itemCount: _slides.length,
                    onPageChanged: (value) => setState(() => _index = value),
                    itemBuilder: (context, index) => _SlideView(slide: _slides[index]),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 18,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(
                        _slides.length,
                        (index) => AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          width: _index == index ? 28 : 8,
                          height: 8,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: _index == index ? Colors.white : Colors.white54,
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );

            final shortcuts = _QuickActions(
              onDashboard: () => context.go('/dashboard'),
              onSell: () => context.go('/ventes'),
              onSupply: () => context.go('/achats'),
              onStock: () => context.go('/stock'),
            );

            return SingleChildScrollView(
              padding: EdgeInsets.all(horizontal ? 28 : 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1300),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(Icons.ac_unit_rounded, color: theme.colorScheme.primary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('ColdRoom ERP Pro', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                                Text('Bienvenue dans votre espace de travail', style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Aide',
                            onPressed: () => context.push('/aide'),
                            icon: const Icon(Icons.help_outline_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (horizontal)
                        SizedBox(
                          height: 520,
                          child: Row(
                            children: [
                              Expanded(flex: 7, child: carousel),
                              const SizedBox(width: 22),
                              Expanded(flex: 4, child: shortcuts),
                            ],
                          ),
                        )
                      else ...[
                        SizedBox(height: 430, child: carousel),
                        const SizedBox(height: 18),
                        shortcuts,
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final _InspirationSlide slide;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(slide.asset, fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black12, Colors.black87],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 48),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 32),
                const SizedBox(height: 14),
                Text(
                  '« ${slide.verse} »',
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, height: 1.15),
                ),
                const SizedBox(height: 8),
                Text(slide.reference, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Text(slide.message, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.4)),
              ],
            ),
          ),
        ],
      );
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onDashboard, required this.onSell, required this.onSupply, required this.onStock});
  final VoidCallback onDashboard;
  final VoidCallback onSell;
  final VoidCallback onSupply;
  final VoidCallback onStock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final actions = <_QuickAction>[
      _QuickAction('Tableau de bord', 'Suivre les performances', Icons.dashboard_rounded, onDashboard),
      _QuickAction('Nouvelle vente', 'Servir un client', Icons.point_of_sale_rounded, onSell),
      _QuickAction('Réapprovisionner', 'Créer une réception par lot', Icons.local_shipping_rounded, onSupply),
      _QuickAction('Lots en stock', 'Voir les quantités réelles', Icons.inventory_2_rounded, onStock),
    ];
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Accès rapides', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('Choisissez l’opération à effectuer.', style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 14),
            ...actions.map(
              (action) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  tileColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: .55),
                  leading: CircleAvatar(
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(action.icon, color: theme.colorScheme.primary),
                  ),
                  title: Text(action.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(action.subtitle),
                  trailing: const Icon(Icons.arrow_forward_rounded),
                  onTap: action.onTap,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InspirationSlide {
  const _InspirationSlide({required this.asset, required this.verse, required this.reference, required this.message});
  final String asset;
  final String verse;
  final String reference;
  final String message;
}

class _QuickAction {
  const _QuickAction(this.title, this.subtitle, this.icon, this.onTap);
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
}
