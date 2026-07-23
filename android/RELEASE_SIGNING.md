# Signature Android de production

1. Générer une clé privée avec `keytool` et la conserver hors du dépôt.
2. Copier `key.properties.example` vers `key.properties`.
3. Renseigner les quatre valeurs.
4. Exécuter `flutter build appbundle --release`.

Une version `release` n'utilise jamais automatiquement la clé de débogage.
Le workflow CI produit volontairement un APK `debug` installable pour les tests.
