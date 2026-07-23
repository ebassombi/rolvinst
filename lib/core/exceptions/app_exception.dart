/// Exception métier normalisée pour isoler Drift/plateforme de l'UI.
class AppException implements Exception {
  /// Code stable exploitable par les couches de présentation.
  final String code;

  /// Message utilisateur lisible.
  final String message;

  /// Cause technique d'origine, conservée pour le diagnostic.
  final Object? cause;

  /// Crée une exception métier typée.
  const AppException(this.code, this.message, [this.cause]);

  @override
  String toString() => 'AppException($code): $message';
}
