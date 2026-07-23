import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/services/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snack_helper.dart';
import '../../core/utils/validators.dart';
import '../../data/repositories/parametres_repository.dart';
import '../../shared/widgets/pattern_lock_widget.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _pin = TextEditingController();
  final _pinFormKey = GlobalKey<FormState>();
  String _entreprise = 'ColdRoom';
  List<BiometricType> _biometries = const [];
  bool _loading = true;
  bool _authenticating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(parametresRepositoryProvider);
    final auth = ref.read(authProvider.notifier);
    final nom = await repo.nomEntreprise();
    final biometries = await auth.biometriesDisponibles();
    if (mounted) {
      setState(() {
        _entreprise = nom;
        _biometries = biometries;
        _loading = false;
      });
    }
  }

  Future<void> _connecterParPin() async {
    if (!_pinFormKey.currentState!.validate()) return;
    setState(() => _authenticating = true);
    final auth = ref.read(authProvider.notifier);
    final ok = await auth.verifyPin(_pin.text);
    if (!mounted) return;
    setState(() => _authenticating = false);
    if (ok) {
      context.go('/');
      return;
    }
    final until = auth.lockedUntil;
    showError(
      context,
      until == null
          ? 'PIN incorrect'
          : 'Trop de tentatives. Réessayez après le délai de verrouillage.',
    );
  }

  Future<void> _connecterParSchema(List<int> pattern) async {
    setState(() => _authenticating = true);
    final auth = ref.read(authProvider.notifier);
    final ok = await auth.verifyPattern(pattern);
    if (!mounted) return;
    setState(() => _authenticating = false);
    if (ok) {
      context.go('/');
      return;
    }
    final until = auth.lockedUntil;
    showError(
      context,
      until == null
          ? 'Schéma incorrect'
          : 'Trop de tentatives. Réessayez après le délai de verrouillage.',
    );
  }

  Future<void> _authentifierParBiometrie() async {
    setState(() => _authenticating = true);
    final ok = await ref.read(authProvider.notifier).biometric(
      reason: 'Déverrouiller ColdRoom ERP avec votre empreinte ou votre visage',
    );
    if (!mounted) return;
    setState(() => _authenticating = false);
    if (ok) {
      context.go('/');
    } else {
      showError(context, 'Authentification par empreinte ou visage impossible ou annulée');
    }
  }

  Future<void> _afficherAideAcces() async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Aide à l’accès'),
        content: const Text(
          'Pour protéger les données de la boucherie, le code PIN ou le schéma ne peut pas être réinitialisé depuis l’écran verrouillé. '
          'Utilisez la biométrie si elle a déjà été activée. Après connexion, ouvrez Paramètres > Sécurité & Biométrie pour modifier le PIN. '
          'Conservez aussi une sauvegarde SQLite récente dans un emplacement sûr.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Compris'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _LoginBackground()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Card(
                    elevation: 16,
                    color: Theme.of(context).colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: _loading
                          ? const SizedBox(
                              height: 280,
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : DefaultTabController(
                              length: 2,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.verified_user_outlined,
                                    size: 72,
                                    color: AppTheme.primary,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _entreprise,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'ColdRoom ERP Pro',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: AppTheme.primaryDark),
                                  ),
                                  const SizedBox(height: 16),
                                  if (ref.read(authProvider.notifier).isLockedOut)
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AppTheme.warning.withValues(alpha: .12),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        'Accès temporairement bloqué jusqu’à ${Fmt.dt(ref.read(authProvider.notifier).lockedUntil!)}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  const SizedBox(height: 16),
                                  const TabBar(
                                    tabs: [
                                      Tab(text: 'Schéma'),
                                      Tab(text: 'PIN'),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  SizedBox(
                                    height: 300,
                                    child: TabBarView(
                                      children: [
                                        Center(
                                          child: PatternLockWidget(
                                            helperText: 'Tracez votre schéma pour déverrouiller l’application.',
                                            onCompleted: _connecterParSchema,
                                            onTooShort: () => showError(context, 'Le schéma doit contenir au moins 4 nœuds.'),
                                            activeColor: AppTheme.primary,
                                            lineColor: AppTheme.primaryDark,
                                            inactiveColor: AppTheme.primaryDark.withValues(alpha: .28),
                                          ),
                                        ),
                                        Form(
                                          key: _pinFormKey,
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              TextFormField(
                                                controller: _pin,
                                                obscureText: true,
                                                maxLength: 4,
                                                keyboardType: TextInputType.number,
                                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                                validator: Validators.pin,
                                                decoration: const InputDecoration(
                                                  labelText: 'Code PIN',
                                                  prefixIcon: Icon(Icons.pin_outlined),
                                                ),
                                                onFieldSubmitted: (_) => _connecterParPin(),
                                              ),
                                              const SizedBox(height: 8),
                                              SizedBox(
                                                width: double.infinity,
                                                child: FilledButton.icon(
                                                  onPressed: _authenticating ? null : _connecterParPin,
                                                  icon: _authenticating
                                                      ? SizedBox(
                                                          width: 18,
                                                          height: 18,
                                                          child: CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: AppTheme.primaryDark,
                                                          ),
                                                        )
                                                      : const Icon(Icons.lock_open_outlined),
                                                  label: const Text('Se connecter'),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  if (_biometries.isNotEmpty)
                                    TextButton.icon(
                                      onPressed: _authenticating ? null : _authentifierParBiometrie,
                                      icon: Icon(
                                        _biometries.contains(BiometricType.face)
                                            ? Icons.face
                                            : Icons.fingerprint,
                                      ),
                                      label: Text(
                                        _biometries.contains(BiometricType.face)
                                            ? 'Utiliser le visage'
                                            : 'Utiliser l’empreinte',
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                  TextButton.icon(
                                    onPressed: _afficherAideAcces,
                                    icon: const Icon(Icons.help_outline_rounded),
                                    label: const Text('Aide à l’accès'),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ));
  }
}

class _LoginBackground extends StatelessWidget {
  const _LoginBackground();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppTheme.bgDark, AppTheme.primaryDark, AppTheme.primary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
      );
}
