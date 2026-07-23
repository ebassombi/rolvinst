import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/import_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/snack_helper.dart';

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  String? _source;
  String? _fichier;
  bool _viderAvantImport = false;
  bool _importEnCours = false;

  Future<void> _choisirFichier() async {
    final selection = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
      withData: true,
    );
    if (selection == null) return;
    final fichier = selection.files.single;
    try {
      final contenu = fichier.bytes != null
          ? utf8.decode(fichier.bytes!)
          : await File(fichier.path!).readAsString();
      jsonDecode(contenu);
      if (!mounted) return;
      setState(() {
        _source = contenu;
        _fichier = fichier.name;
      });
    } catch (error) {
      if (mounted) showError(context, 'Fichier JSON invalide : $error');
    }
  }

  Future<void> _chargerDonneesTest() async {
    try {
      final contenu = await rootBundle.loadString(
        'assets/data/coldroom_test_data.json',
      );
      if (!mounted) return;
      setState(() {
        _source = contenu;
        _fichier = 'coldroom_test_data.json';
      });
    } catch (error) {
      if (mounted) showError(context, 'Données de test indisponibles : $error');
    }
  }

  Future<void> _lancerImport() async {
    final source = _source;
    if (source == null || _importEnCours) return;
    setState(() => _importEnCours = true);
    final progression = ValueNotifier<ImportProgress>(
      const ImportProgress(etape: 'Préparation', index: 0, total: 1),
    );

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Import en cours'),
          content: ValueListenableBuilder<ImportProgress>(
            valueListenable: progression,
            builder: (context, value, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(value: value.fraction),
                const SizedBox(height: 14),
                Text(value.etape),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      final resultat = await ref.read(importServiceProvider).importer(
            source,
            viderAvantImport: _viderAvantImport,
            onProgress: (value) => progression.value = value,
          );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      await _afficherResultat(resultat);
    } catch (error) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      showError(context, 'Import impossible : $error');
    } finally {
      progression.dispose();
      if (mounted) setState(() => _importEnCours = false);
    }
  }

  Future<void> _afficherResultat(ImportResult resultat) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.check_circle, color: AppTheme.success, size: 44),
          title: const Text('Import terminé'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${resultat.total} ligne(s) ajoutée(s)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Divider(height: 24),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: ListView(
                    shrinkWrap: true,
                    children: resultat.compteurs.entries.map(
                          (entree) => ListTile(
                            dense: true,
                            title: Text(entree.key),
                            trailing: Text('${entree.value}'),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Import JSON')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(
                      Icons.data_object_rounded,
                      size: 54,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Importer des données ColdRoom',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Le fichier peut contenir les produits, clients, fournisseurs, '
                      'factures, achats, stock, dépenses et paramètres.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    OutlinedButton.icon(
                      onPressed: _importEnCours ? null : _choisirFichier,
                      icon: const Icon(Icons.folder_open),
                      label: const Text('📂 Choisir un fichier JSON'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _importEnCours ? null : _chargerDonneesTest,
                      icon: const Icon(Icons.inventory_2_outlined),
                      label: const Text('📦 Charger données de test'),
                    ),
                    if (_fichier != null) ...[
                      const SizedBox(height: 14),
                      ListTile(
                        tileColor: AppTheme.primary.withValues(alpha: .08),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: const Icon(Icons.description_outlined),
                        title: Text(_fichier!),
                        subtitle: const Text('Fichier prêt à être importé'),
                      ),
                    ],
                    const SizedBox(height: 10),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Vider avant import'),
                      subtitle: const Text(
                        'Supprime toutes les données existantes avant le chargement.',
                      ),
                      value: _viderAvantImport,
                      onChanged: _importEnCours
                          ? null
                          : (value) => setState(() => _viderAvantImport = value),
                    ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: _source == null || _importEnCours
                          ? null
                          : _lancerImport,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Lancer l’import'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline, color: AppTheme.warning),
                title: Text('Conseil de sécurité'),
                subtitle: Text(
                  'Créez une sauvegarde SQLite avant d’utiliser “Vider avant import”. '
                  'Les lignes en doublon sont ignorées lorsque cette option est désactivée.',
                ),
              ),
            ),
          ],
        ),
      );
}
