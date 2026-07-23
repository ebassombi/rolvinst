import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../core/services/ai_agent_service.dart';
import '../../core/printing/printer_config.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/archive_service.dart';
import '../../core/services/database_maintenance_service.dart';
import '../../data/repositories/stats_repository.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/services/product_catalog_import_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/utils/snack_helper.dart';
import '../../core/utils/validators.dart';
import '../../data/repositories/parametres_repository.dart';
import '../../shared/widgets/app_drawer.dart';
import '../../shared/widgets/app_bottom_nav.dart';

class ParametresScreen extends ConsumerStatefulWidget {
  const ParametresScreen({super.key});

  @override
  ConsumerState<ParametresScreen> createState() => _ParametresScreenState();
}

class _ParametresScreenState extends ConsumerState<ParametresScreen> {
  final _formKey = GlobalKey<FormState>();
  final entreprise = TextEditingController();
  final tel = TextEditingController();
  final ollamaUrl = TextEditingController();
  final ollamaModel = TextEditingController();
  final horaireDebut = TextEditingController(text: '08:00');
  final horaireFin = TextEditingController(text: '17:00');
  final pauseDebut = TextEditingController(text: '12:30');
  final pauseFin = TextEditingController(text: '13:30');
  final printerAddress = TextEditingController();
  final devise = TextEditingController(text: 'FCFA');
  final formatsCarton = TextEditingController(text: '10,15,20');
  String? logoPath;
  bool loaded = false;
  bool biometrieActive = true;
  bool biometrieDisponible = false;
  bool testEnCours = false;
  bool logoEnCours = false;
  bool catalogImportEnCours = false;
  bool notificationPermission = false;
  bool tpeMode = false;
  TicketWidth ticketWidth = TicketWidth.mm58;
  PrinterTransport printerType = PrinterTransport.bluetooth;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    entreprise.dispose();
    tel.dispose();
    ollamaUrl.dispose();
    ollamaModel.dispose();
    horaireDebut.dispose();
    horaireFin.dispose();
    pauseDebut.dispose();
    pauseFin.dispose();
    printerAddress.dispose();
    devise.dispose();
    formatsCarton.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(parametresRepositoryProvider);
    entreprise.text = await repo.read('entreprise') ?? 'ColdRoom';
    tel.text = await repo.read('tel') ?? '242 069101357';
    ollamaUrl.text = await repo.read('ollama_url') ?? '';
    ollamaModel.text = await repo.read('ollama_model') ?? 'llama3';
    horaireDebut.text = await repo.read('horaire_debut') ?? '08:00';
    horaireFin.text = await repo.read('horaire_fin') ?? '17:00';
    pauseDebut.text = await repo.read('pause_debut') ?? '12:30';
    pauseFin.text = await repo.read('pause_fin') ?? '13:30';
    logoPath = await repo.read('logo_path');
    devise.text = await repo.devise();
    formatsCarton.text = (await repo.formatsCarton()).map((e) => e.toStringAsFixed(e.truncateToDouble() == e ? 0 : 1)).join(',');
    final printer = await repo.printerConfig();
    printerAddress.text = printer.printerAddress;
    tpeMode = printer.tpeMode;
    ticketWidth = printer.ticketWidth;
    printerType = printer.printerType;
    final auth = ref.read(authProvider.notifier);
    biometrieActive = await auth.isBiometricEnabled();
    biometrieDisponible = await auth.isBiometricSupported();
    notificationPermission = await NotificationService.permissionGranted();
    ref.read(aiAgentProvider).configurerOllama(
          url: ollamaUrl.text,
          modele: ollamaModel.text,
        );
    if (mounted) setState(() => loaded = true);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    try {
      final repo = ref.read(parametresRepositoryProvider);
      await repo.write('entreprise', entreprise.text.trim());
      await repo.write('tel', tel.text.trim());
      await repo.write('ollama_url', ollamaUrl.text.trim());
      await repo.write('ollama_model', ollamaModel.text.trim());
      await repo.write('horaire_debut', horaireDebut.text.trim());
      await repo.write('horaire_fin', horaireFin.text.trim());
      await repo.write('pause_debut', pauseDebut.text.trim());
      await repo.write('pause_fin', pauseFin.text.trim());
      await repo.write('devise', devise.text.trim().isEmpty ? 'FCFA' : devise.text.trim());
      await repo.writeFormatsCarton(formatsCarton.text.split(',').map((e) => double.tryParse(e.trim())).whereType<double>().toList());
      if (logoPath != null) {
        await repo.write('logo_path', logoPath!);
      }
      await repo.writePrinterConfig(
        PrinterConfig(
          tpeMode: tpeMode,
          ticketWidth: ticketWidth,
          printerType: printerType,
          printerAddress: printerAddress.text.trim(),
        ),
      );
      ref.read(aiAgentProvider).configurerOllama(
            url: ollamaUrl.text,
            modele: ollamaModel.text,
          );
      if (mounted) showSuccess(context, 'Paramètres enregistrés');
    } catch (error) {
      if (mounted) showError(context, '$error');
    }
  }


  Future<void> _choisirLogo() async {
    setState(() => logoEnCours = true);
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );
      if (selection == null) return;
      final fichier = selection.files.single;
      final dir = await getApplicationDocumentsDirectory();
      final destination = File(p.join(dir.path, 'logo_etablissement.png'));
      if (fichier.bytes != null) {
        await destination.writeAsBytes(fichier.bytes!, flush: true);
      } else if (fichier.path != null) {
        await File(fichier.path!).copy(destination.path);
      }
      if (mounted) {
        setState(() => logoPath = destination.path);
        showSuccess(context, 'Logo importé');
      }
    } catch (error) {
      if (mounted) showError(context, 'Logo impossible: $error');
    } finally {
      if (mounted) setState(() => logoEnCours = false);
    }
  }

  Widget _timeField(TextEditingController controller, String label) => TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.schedule_outlined),
          helperText: 'Format HH:mm',
        ),
        validator: (value) {
          final input = value?.trim() ?? '';
          final pattern = RegExp(r'^(?:[01]?\d|2[0-3]):[0-5]\d$');
          if (!pattern.hasMatch(input)) {
            return 'Format attendu HH:mm';
          }
          return null;
        },
      );

  Future<void> _testerOllama() async {
    setState(() => testEnCours = true);
    final message = await ref.read(aiAgentProvider).testerConnexion(
          url: ollamaUrl.text,
          modele: ollamaModel.text,
        );
    if (!mounted) return;
    setState(() => testEnCours = false);
    if (message.startsWith('Connexion réussie')) {
      showSuccess(context, message);
    } else {
      showError(context, message);
    }
  }

  Future<void> _maintenance(String action) async {
    try {
      final service = ref.read(databaseMaintenanceProvider);
      switch (action) {
        case 'vacuum':
          await service.vacuum();
          break;
        case 'analyze':
          await service.analyze();
          break;
        case 'reindex':
          await service.reindex();
          break;
        case 'checkpoint':
          await service.checkpointIntelligent(truncateThresholdBytes: 0);
          break;
        case 'stats':
          await ref.read(statsRepositoryProvider).reconstruire();
          break;
      }
      if (mounted) showSuccess(context, 'Maintenance terminée');
    } catch (error) {
      if (mounted) showError(context, 'Maintenance impossible: $error');
    }
  }

  Future<void> _archiver() async {
    try {
      final result = await ref.read(archiveServiceProvider).archiver();
      if (mounted) showSuccess(context, '${result.total} lignes archivées');
    } catch (error) {
      if (mounted) showError(context, 'Archivage impossible: $error');
    }
  }

  Future<void> _backup() async {
    try {
      final fichier = await ref.read(parametresRepositoryProvider).sauvegarder();
      if (mounted) showSuccess(context, 'Sauvegarde créée : ${fichier.path}');
    } catch (error) {
      if (mounted) showError(context, 'Sauvegarde impossible: $error');
    }
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restaurer la base ?'),
        content: const Text('La base actuelle sera remplacée. Redémarrez ensuite l’application.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Restaurer')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final fichier = await ref.read(parametresRepositoryProvider).restaurer();
      if (mounted && fichier != null) showSuccess(context, 'Base restaurée : ${fichier.path}');
    } catch (error) {
      if (mounted) showError(context, 'Restauration impossible: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Paramètres'),
          actions: [IconButton(tooltip: 'Aide', onPressed: () => context.push('/aide'), icon: const Icon(Icons.help_outline_rounded))],
        ),
        drawer: const AppDrawer(),
      bottomNavigationBar: const AppBottomNav(),
        body: !loaded
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Text('Informations entreprise', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    TextFormField(
                      controller: entreprise,
                      validator: Validators.required,
                      decoration: const InputDecoration(labelText: 'Nom de l’entreprise'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: tel,
                      validator: Validators.required,
                      decoration: const InputDecoration(labelText: 'Téléphone'),
                    ),
                    const Divider(height: 32),
                    const Text('Apparence', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<ThemeMode>(
                      value: ref.watch(themeModeProvider),
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.dark_mode_outlined), labelText: 'Thème de l’application'),
                      items: const [
                        DropdownMenuItem(value: ThemeMode.system, child: Text('Suivre le téléphone')),
                        DropdownMenuItem(value: ThemeMode.light, child: Text('Mode clair')),
                        DropdownMenuItem(value: ThemeMode.dark, child: Text('Mode sombre')),
                      ],
                      onChanged: (mode) {
                        if (mode != null) ref.read(themeModeProvider.notifier).setMode(mode);
                      },
                    ),
                    const Divider(height: 32),
                    const Text('Stock & devise', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: devise,
                      decoration: const InputDecoration(labelText: 'Devise', prefixIcon: Icon(Icons.payments_outlined), helperText: r'Exemples : FCFA, €, $, XAF'),
                      validator: Validators.required,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: formatsCarton,
                      decoration: const InputDecoration(labelText: 'Formats de cartons (kg)', prefixIcon: Icon(Icons.inventory_2_outlined), helperText: 'Séparez par des virgules : 10,15,20'),
                      validator: (value) {
                        final values = (value ?? '').split(',').map((e) => double.tryParse(e.trim())).whereType<double>().where((e) => e > 0).toList();
                        return values.isEmpty ? 'Au moins un format carton est requis' : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      tileColor: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .35),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      leading: const Icon(Icons.playlist_add_rounded),
                      title: const Text('Importer le catalogue produit en JSON', style: TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: const Text('Enregistre les noms et les prix sans créer de stock initial.'),
                      trailing: catalogImportEnCours
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.upload_file_rounded),
                      onTap: catalogImportEnCours ? null : _importerCatalogue,
                    ),
                    const Divider(height: 32),
                    const Text('🤖 Assistant IA (Ollama)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 4),
                    const Text(
                      'Ollama est gratuit et s’exécute sur un ordinateur du réseau local. Laissez l’adresse vide pour conserver le mode hors-ligne.',
                      style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: ollamaUrl,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Adresse du serveur Ollama',
                        hintText: 'http://192.168.1.10:11434',
                        prefixIcon: Icon(Icons.lan_outlined),
                      ),
                      validator: (value) {
                        final texte = value?.trim() ?? '';
                        if (texte.isEmpty) return null;
                        return AiAgentService.adresseOllamaAutorisee(texte)
                            ? null
                            : 'Utilisez HTTPS ou une adresse IP locale privée';
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: ollamaModel,
                      decoration: const InputDecoration(
                        labelText: 'Modèle',
                        hintText: 'llama3, mistral ou gemma2',
                        prefixIcon: Icon(Icons.memory),
                      ),
                      validator: Validators.required,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: testEnCours ? null : _testerOllama,
                      icon: testEnCours
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.wifi_tethering),
                      label: Text(testEnCours ? 'Test en cours…' : 'Tester la connexion Ollama'),
                    ),
                    const SizedBox(height: 16),
                    const Text('Horaires de travail', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: _timeField(horaireDebut, 'Début journée')),
                      const SizedBox(width: 8),
                      Expanded(child: _timeField(horaireFin, 'Fin journée')),
                    ]),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(child: _timeField(pauseDebut, 'Début pause')),
                      const SizedBox(width: 8),
                      Expanded(child: _timeField(pauseFin, 'Fin pause')),
                    ]),
                    const SizedBox(height: 16),
                    const Text('Mode TPE Android', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Activer le mode TPE Android'),
                      subtitle: const Text('Les ventes passent alors en ticket thermique ESC/POS.'),
                      value: tpeMode,
                      onChanged: (value) => setState(() => tpeMode = value),
                    ),
                    if (tpeMode) ...[
                      const SizedBox(height: 4),
                      const Text('Format ticket', style: TextStyle(fontWeight: FontWeight.w600)),
                      RadioListTile<TicketWidth>(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('58 mm'),
                        value: TicketWidth.mm58,
                        groupValue: ticketWidth,
                        onChanged: (value) => setState(() => ticketWidth = value ?? ticketWidth),
                      ),
                      RadioListTile<TicketWidth>(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('80 mm'),
                        value: TicketWidth.mm80,
                        groupValue: ticketWidth,
                        onChanged: (value) => setState(() => ticketWidth = value ?? ticketWidth),
                      ),
                      const SizedBox(height: 4),
                      const Text('Connexion imprimante', style: TextStyle(fontWeight: FontWeight.w600)),
                      RadioListTile<PrinterTransport>(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Bluetooth'),
                        value: PrinterTransport.bluetooth,
                        groupValue: printerType,
                        onChanged: (value) => setState(() => printerType = value ?? printerType),
                      ),
                      RadioListTile<PrinterTransport>(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('USB'),
                        value: PrinterTransport.usb,
                        groupValue: printerType,
                        onChanged: (value) => setState(() => printerType = value ?? printerType),
                      ),
                      RadioListTile<PrinterTransport>(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Réseau TCP/IP'),
                        value: PrinterTransport.tcpIp,
                        groupValue: printerType,
                        onChanged: (value) => setState(() => printerType = value ?? printerType),
                      ),
                      TextFormField(
                        controller: printerAddress,
                        decoration: const InputDecoration(
                          labelText: 'Adresse imprimante',
                          hintText: 'Bluetooth: MAC • TCP/IP: 192.168.1.100:9100 • USB: Nom|productId|vendorId',
                          prefixIcon: Icon(Icons.print_outlined),
                        ),
                        validator: (value) {
                          if (!tpeMode) return null;
                          final text = value?.trim() ?? '';
                          if (text.isEmpty) return 'Adresse imprimante requise';
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],
                    const Text('Logo établissement', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 8),
                    ListTile(
                      tileColor: AppTheme.primary.withValues(alpha: .08),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      leading: const Icon(Icons.image_outlined, color: AppTheme.primary),
                      title: Text(logoPath == null ? 'Aucun logo sélectionné' : 'Logo enregistré'),
                      subtitle: Text(logoPath ?? 'Sélectionnez un PNG/JPG pour les PDF'),
                      trailing: logoEnCours ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.upload_file),
                      onTap: logoEnCours ? null : _choisirLogo,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Enregistrer')),
                    const Divider(height: 32),
                    const Text('Performance Enterprise', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    const Text('Maintenance à lancer hors des heures de forte activité.'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(onPressed: () => _maintenance('checkpoint'), icon: const Icon(Icons.sync), label: const Text('Checkpoint WAL')),
                        OutlinedButton.icon(onPressed: () => _maintenance('analyze'), icon: const Icon(Icons.analytics_outlined), label: const Text('Analyze')),
                        OutlinedButton.icon(onPressed: () => _maintenance('reindex'), icon: const Icon(Icons.view_list_outlined), label: const Text('Reindex')),
                        OutlinedButton.icon(onPressed: () => _maintenance('vacuum'), icon: const Icon(Icons.cleaning_services_outlined), label: const Text('Vacuum')),
                        OutlinedButton.icon(onPressed: () => _maintenance('stats'), icon: const Icon(Icons.query_stats), label: const Text('Reconstruire statistiques')),
                        OutlinedButton.icon(onPressed: _archiver, icon: const Icon(Icons.archive_outlined), label: const Text('Archiver > 24 mois')),
                      ],
                    ),
                    const Divider(height: 32),
                    const Text('Sauvegarde & restauration', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ListTile(
                      leading: const Icon(Icons.data_object, color: AppTheme.primary),
                      title: const Text('Importer des données JSON'),
                      subtitle: const Text('Fichier externe ou jeu de données de test'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => context.push('/parametres/import'),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.backup),
                      title: const Text('Créer et partager une sauvegarde SQLite'),
                      onTap: _backup,
                    ),
                    ListTile(
                      leading: const Icon(Icons.restore),
                      title: const Text('Restaurer depuis un fichier SQLite'),
                      onTap: _restore,
                    ),
                    const Divider(height: 32),
                    const Text('Conseils & notifications', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    SwitchListTile.adaptive(
                      secondary: Icon(notificationPermission ? Icons.notifications_active_rounded : Icons.notifications_off_outlined),
                      title: const Text('Notifications système'),
                      subtitle: const Text('Optionnelles : les conseils restent visibles dans l’application sans aucune permission.'),
                      value: notificationPermission,
                      onChanged: (enabled) async {
                        if (!enabled) {
                          await NotificationService.setEnabled(false);
                          if (mounted) setState(() => notificationPermission = false);
                          return;
                        }
                        final granted = await NotificationService.requestPermission();
                        if (!context.mounted) return;
                        setState(() => notificationPermission = granted);
                        if (granted) {
                          showSuccess(context, 'Notifications activées');
                        } else {
                          showError(context, 'Permission refusée. Les alertes resteront visibles dans l’application.');
                        }
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.help_outline_rounded),
                      title: const Text('Comment utiliser l’application'),
                      subtitle: const Text('Guide rapide des principales opérations'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/aide'),
                    ),
                    const Divider(height: 32),
                    const Text('Sécurité & Biométrie', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    SwitchListTile.adaptive(
                      secondary: const Icon(Icons.fingerprint),
                      title: const Text('Activer la biométrie système'),
                      subtitle: Text(biometrieDisponible
                          ? 'Empreinte ou visage enrôlé dans Android/iOS — aucune donnée biométrique stockée par ColdRoom'
                          : 'Aucune biométrie système enrôlée sur cet appareil'),
                      value: biometrieActive && biometrieDisponible,
                      onChanged: biometrieDisponible
                          ? (value) async {
                              await ref.read(authProvider.notifier).setBiometricEnabled(value);
                              if (mounted) setState(() => biometrieActive = value);
                            }
                          : null,
                    ),
                    ListTile(
                      leading: const Icon(Icons.pin),
                      title: const Text('Changer le PIN'),
                      onTap: _definirPin,
                    ),
                    ListTile(
                      enabled: biometrieDisponible && biometrieActive,
                      leading: const Icon(Icons.verified_user_outlined),
                      title: const Text('Tester l’empreinte ou le visage'),
                      onTap: () async {
                        final ok = await ref.read(authProvider.notifier).biometric(reason: 'Tester l’empreinte ou le visage pour ColdRoom ERP');
                        if (!context.mounted) return;
                        if (ok) {
                          showSuccess(context, 'Authentification biométrique réussie');
                        } else {
                          showError(context, 'Authentification annulée ou indisponible');
                        }
                      },
                    ),
                    const Divider(height: 32),
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ColdRoom ERP Pro v1.2.1', style: TextStyle(fontWeight: FontWeight.bold)),
                            SizedBox(height: 4),
                            Text('Développé par Résistance Technologie'),
                            Text('📞 242 069101357'),
                            Text('✉️  ebassombi@gmail.com'),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      );

  Future<void> _importerCatalogue() async {
    setState(() => catalogImportEnCours = true);
    try {
      final selection = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
      if (selection == null) return;
      final file = selection.files.single;
      final bytes = file.bytes ?? (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) throw const FormatException('Impossible de lire le fichier sélectionné.');
      final result = await ref.read(productCatalogImportProvider).importBytes(bytes);
      if (mounted) {
        showSuccess(context, '${result.created} produit(s) créé(s), ${result.updated} mis à jour, ${result.ignored} ignoré(s).');
      }
    } catch (error) {
      if (mounted) showError(context, 'Import du catalogue impossible : $error');
    } finally {
      if (mounted) setState(() => catalogImportEnCours = false);
    }
  }

  Future<void> _definirPin() async {
    final ancienPin = TextEditingController();
    final nouveauPin = TextEditingController();
    final form = GlobalKey<FormState>();
    final auth = ref.read(authProvider.notifier);
    final exigeAncienPin = await auth.hasPin();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier le code PIN'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (exigeAncienPin)
                TextFormField(
                  controller: ancienPin,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 4,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'PIN actuel'),
                  validator: Validators.pin,
                ),
              TextFormField(
                controller: nouveauPin,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Nouveau PIN'),
                validator: Validators.pin,
              ),
              const SizedBox(height: 6),
              const Text(
                'Le PIN est chiffré dans le coffre sécurisé de l’appareil. Le PIN actuel est obligatoire pour toute modification.',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () async {
              if (!form.currentState!.validate()) return;
              if (exigeAncienPin && !await auth.verifyPin(ancienPin.text)) {
                if (dialogContext.mounted) {
                  showError(dialogContext, 'Le PIN actuel est incorrect.');
                }
                return;
              }
              await auth.setPin(nouveauPin.text);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
              if (mounted) showSuccess(context, 'Code PIN modifié avec succès.');
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    ancienPin.dispose();
    nouveauPin.dispose();
  }
}
