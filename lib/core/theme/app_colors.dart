import 'package:flutter/material.dart';

/// Palette de couleurs avec contrastes renforcés (WCAG AA pour le texte normal
/// dans les usages principaux de l'application).
class AppColors {
  static const backgroundPrimary = Color(0xFF0B0F14);
  static const backgroundSecondary = Color(0xFF111820);
  static const surfacePrimary = Color(0xFF17202A);
  static const surfaceSecondary = Color(0xFF202B36);
  static const surfaceBrown = Color(0xFF1B2838);

  // Noms conservés pour compatibilité avec les composants existants.
  static const orangePrimary = Color(0xFF0F5FCC);
  static const orangeBright = Color(0xFF1565C0);
  static const orangeDark = Color(0xFF084298);
  static const amber = Color(0xFFFFB300);

  static const borderWarm = Color(0xFF335C85);
  static const borderSoft = Color(0xFF344454);

  static const textPrimary = Color(0xFFF8FAFC);
  static const textSecondary = Color(0xFFC8D0D9);
  static const textMuted = Color(0xFF9AA6B2);

  // Ces teintes restent lisibles sur fond blanc et acceptent du texte blanc
  // lorsqu'elles sont utilisées comme fond de bouton ou de badge.
  static const success = Color(0xFF1B5E20);
  static const info = Color(0xFF0B57D0);
  static const cyan = Color(0xFF006A6A);
  static const warning = Color(0xFF8A4B00);
  static const danger = Color(0xFFB3261E);
  static const purple = Color(0xFF7B1FA2);
}
