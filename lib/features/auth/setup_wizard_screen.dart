import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/services/auth_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/snack_helper.dart';
import '../../core/utils/validators.dart';
import '../../data/repositories/parametres_repository.dart';
import '../../shared/widgets/pattern_lock_widget.dart';

class SetupWizardScreen extends ConsumerStatefulWidget {
  const SetupWizardScreen({super.key});

  @override
  ConsumerState<SetupWizardScreen> createState() => _SetupWizardScreenState();
}

class _SetupWizardScreenState extends ConsumerState<SetupWizardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _entreprise = TextEditingController(text: 'ColdRoom');
  final _telephone = TextEditingController(text: '242 069101357');
  final _pin = TextEditingController();
  final _pinConfirm = TextEditingController();
  bool _biometricEnabled = true;
  bool _loading = true;
  bool _saving = false;
  List<int>? _pattern;
  bool _biometricSupported = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _entreprise.dispose();
    _telephone.dispose();
    _pin.dispose();
    _pinConfirm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final auth = ref.read(authProvider.notifier);
    final repo = ref.read(parametresRepositoryProvider);
    _entreprise.text = await repo.nomEntreprise();
    _telephone.text = await repo.read('tel') ?? '242 069101357';
    _biometricSupported = await auth.isBiometricSupported();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _finaliser() async {
    if (!_formKey.currentState!.validate()) return;
    if (_pattern == null || _pattern!.length < 4) {
      showError(context, 'Définissez un schéma d’au moins 4 nœuds.');
      return;
    }
    if (_pin.text.trim() != _pinConfirm.text.trim()) {
      showError(context, 'Les PIN ne correspondent pas.');
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(parametresRepositoryProvider);
      final auth = ref.read(authProvider.notifier);
      await repo.write('entreprise', _entreprise.text.trim());
      await repo.write('tel', _telephone.text.trim());
      await auth.completeSetup(
        pin: _pin.text.trim(),
        pattern: _pattern!,
        biometricEnabled: _biometricEnabled && _biometricSupported,
      );
      if (!mounted) return;
      context.go('/');
    } catch (error) {
      if (mounted) showError(context, '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _SetupBackground()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Card(
                    elevation: 16,
                    color: Theme.of(context).colorScheme.surface,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: _loading
                          ? const Center(child: Padding(
                              padding: EdgeInsets.all(48),
                              child: CircularProgressIndicator(),
                            ))
                          : Form(
                              key: _formKey,
                              child: Column(
                                mainAxisSize: MainAxisSize.max,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Icon(Icons.verified_user_outlined, size: 72, color: AppTheme.primary),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Première configuration',
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Définissez l’identité de l’établissement et la sécurité locale avant la première utilisation.',
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 24),
                                  TextFormField(
                                    controller: _entreprise,
                                    validator: Validators.required,
                                    decoration: const InputDecoration(
                                      labelText: 'Nom de l’entreprise',
                                      prefixIcon: Icon(Icons.storefront_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _telephone,
                                    decoration: const InputDecoration(
                                      labelText: 'Téléphone principal',
                                      prefixIcon: Icon(Icons.phone_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  _SectionTitle('Définir le schéma'),
                                  const SizedBox(height: 10),
                                  PatternLockWidget(
                                    helperText: 'Tracez un schéma d’au moins 4 nœuds pour sécuriser l’accès.',
                                    minNodes: 4,
                                    onCompleted: (nodes) => setState(() => _pattern = nodes),
                                    onTooShort: () => showError(context, 'Le schéma doit comporter au moins 4 nœuds.'),
                                  ),
                                  const SizedBox(height: 20),
                                  _SectionTitle('PIN de secours'),
                                  const SizedBox(height: 10),
                                  TextFormField(
                                    controller: _pin,
                                    validator: Validators.pin,
                                    obscureText: true,
                                    maxLength: 4,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                    decoration: const InputDecoration(
                                      labelText: 'PIN',
                                      prefixIcon: Icon(Icons.pin_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _pinConfirm,
                                    validator: Validators.pin,
                                    obscureText: true,
                                    maxLength: 4,
                                    keyboardType: TextInputType.number,
                                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                    decoration: const InputDecoration(
                                      labelText: 'Confirmer le PIN',
                                      prefixIcon: Icon(Icons.pin_end_outlined),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SwitchListTile.adaptive(
                                    contentPadding: EdgeInsets.zero,
                                    secondary: const Icon(Icons.fingerprint),
                                    title: const Text('Activer la biométrie système'),
                                    subtitle: Text(
                                      _biometricSupported
                                          ? 'Empreinte ou visage enrôlé dans l’appareil'
                                          : 'Biométrie non disponible sur cet appareil',
                                    ),
                                    value: _biometricSupported && _biometricEnabled,
                                    onChanged: _biometricSupported
                                        ? (value) => setState(() => _biometricEnabled = value)
                                        : null,
                                  ),
                                  const SizedBox(height: 20),
                                  FilledButton.icon(
                                    onPressed: _saving ? null : _finaliser,
                                    icon: _saving
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryDark),
                                          )
                                        : const Icon(Icons.check_circle_outline),
                                    label: Text(_saving ? 'Configuration…' : 'Finaliser la configuration'),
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

class _SetupBackground extends StatelessWidget {
  const _SetupBackground();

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

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppTheme.primaryDark,
            ),
      );
}
