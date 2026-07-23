import 'package:coldroom_erp_pro/core/theme/app_colors.dart';
import 'package:coldroom_erp_pro/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrastRatio(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  final lighter = a > b ? a : b;
  final darker = a > b ? b : a;
  return (lighter + 0.05) / (darker + 0.05);
}

void expectAaText(Color foreground, Color background, String label) {
  expect(
    contrastRatio(foreground, background),
    greaterThanOrEqualTo(4.5),
    reason: '$label doit respecter un contraste WCAG AA de 4.5:1',
  );
}

void main() {
  group('contrastes du thème clair', () {
    test('les couleurs principales restent lisibles sur blanc', () {
      expectAaText(AppTheme.primary, Colors.white, 'Primaire sur blanc');
      expectAaText(AppTheme.textMuted, Colors.white, 'Texte secondaire sur blanc');
      expectAaText(AppTheme.success, Colors.white, 'Succès sur blanc');
      expectAaText(AppTheme.warning, Colors.white, 'Avertissement sur blanc');
      expectAaText(AppTheme.danger, Colors.white, 'Danger sur blanc');
      expectAaText(AppTheme.info, Colors.white, 'Information sur blanc');
      expectAaText(AppTheme.purple, Colors.white, 'Violet sur blanc');
    });

    test('le texte blanc des contrôles colorés reste lisible', () {
      expectAaText(Colors.white, AppTheme.primary, 'Blanc sur primaire');
      expectAaText(Colors.white, AppTheme.success, 'Blanc sur succès');
      expectAaText(Colors.white, AppTheme.warning, 'Blanc sur avertissement');
      expectAaText(Colors.white, AppTheme.danger, 'Blanc sur danger');
      expectAaText(Colors.white, AppTheme.info, 'Blanc sur information');
      expectAaText(Colors.white, AppTheme.purple, 'Blanc sur violet');
    });


    test('les états désactivés restent identifiables', () {
      expectAaText(
        const Color(0xFF4B5563),
        const Color(0xFFD7DCE2),
        'Texte désactivé sur contrôle désactivé',
      );
    });

    test('le ColorScheme clair expose un texte lisible', () {
      final scheme = AppTheme.light.colorScheme;
      expectAaText(scheme.onSurface, scheme.surface, 'onSurface clair');
      expectAaText(scheme.onPrimary, scheme.primary, 'onPrimary clair');
      expectAaText(scheme.onError, scheme.error, 'onError clair');
    });
  });

  group('contrastes du thème sombre', () {
    test('les textes standards restent lisibles', () {
      expectAaText(AppColors.textPrimary, AppTheme.bgDark, 'Texte principal sombre');
      expectAaText(AppColors.textSecondary, AppTheme.surfaceDark, 'Texte secondaire sombre');
    });

    test('les accents dédiés aux panneaux sombres restent visibles', () {
      expectAaText(AppTheme.primaryOnDark, const Color(0xFF050505), 'Primaire sur noir');
      expectAaText(AppTheme.successOnDark, const Color(0xFF050505), 'Succès sur noir');
      expectAaText(AppTheme.warningOnDark, const Color(0xFF050505), 'Avertissement sur noir');
      expectAaText(AppTheme.dangerOnDark, const Color(0xFF050505), 'Danger sur noir');
      expectAaText(AppTheme.infoOnDark, const Color(0xFF050505), 'Information sur noir');
    });

    test('le ColorScheme sombre expose un texte lisible', () {
      final scheme = AppTheme.dark.colorScheme;
      expectAaText(scheme.onSurface, scheme.surface, 'onSurface sombre');
      expectAaText(scheme.onPrimary, scheme.primary, 'onPrimary sombre');
      expectAaText(scheme.onError, scheme.error, 'onError sombre');
    });
  });
}
