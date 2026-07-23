/// Validateurs réutilisables pour les formulaires de saisie.
class Validators {
  /// Valide qu'une chaîne non vide a été saisie.
  static String? required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Champ requis' : null;

  /// Valide un nombre positif ou nul.
  static String? positiveNumber(String? v) {
    if (v == null || v.trim().isEmpty) return 'Champ requis';
    final n = double.tryParse(v.replaceAll(',', '.'));
    if (n == null || n < 0) return 'Nombre positif requis';
    return null;
  }

  /// Valide un code PIN numérique à 4 chiffres.
  static String? pin(String? v) =>
      (v == null || v.length != 4 || int.tryParse(v) == null)
          ? 'PIN à 4 chiffres requis'
          : null;
}
