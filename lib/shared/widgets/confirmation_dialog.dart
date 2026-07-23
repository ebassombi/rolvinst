import 'package:flutter/material.dart';

/// Confirmation renforcée pour les opérations destructives ou irréversibles.
Future<bool> confirmerActionSensible(
  BuildContext context, {
  required String titre,
  required String message,
  String confirmer = 'Confirmer',
  String annuler = 'Annuler',
  IconData icon = Icons.warning_amber_rounded,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      icon: Icon(icon, color: Theme.of(dialogContext).colorScheme.error),
      title: Text(titre),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(annuler),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmer),
        ),
      ],
    ),
  );
  return result ?? false;
}
