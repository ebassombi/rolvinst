import 'package:flutter/material.dart';

import '../exceptions/app_exception.dart';
import '../theme/app_theme.dart';

String userMessage(Object error) {
  if (error is AppException) return error.message;
  return 'Une erreur est survenue. Veuillez réessayer.';
}

/// Affiche un message de succès avec un contraste AA.
void showSuccess(BuildContext ctx, String msg) =>
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle_outline, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text(msg, style: const TextStyle(color: Colors.white))),
          ],
        ),
        backgroundColor: AppTheme.success,
      ),
    );

/// Affiche un message d'erreur avec un contraste AA.
void showError(BuildContext ctx, String msg) =>
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white),
            const SizedBox(width: 10),
            Expanded(child: Text(msg, style: const TextStyle(color: Colors.white))),
          ],
        ),
        backgroundColor: AppTheme.danger,
        duration: const Duration(seconds: 4),
      ),
    );
