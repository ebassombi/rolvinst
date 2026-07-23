# Configuration iOS / FlutLab

Le dossier `ios/` a été ajouté pour permettre à FlutLab et à Flutter de générer une application iOS.

## Paramètres intégrés

- cible minimale : iOS 13.0 ;
- bundle identifier : `com.resistance.coldroom` ;
- application universelle iPhone/iPad ;
- permissions caméra, photothèque, Face ID, Bluetooth et réseau local ;
- Keychain activé pour `flutter_secure_storage` ;
- notifications locales initialisées sur iOS ;
- icônes et écran de démarrage inclus ;
- CocoaPods configuré pour les plugins Flutter.

## Dans FlutLab

1. Importer le fichier ZIP complet, sans extraire uniquement `lib/`.
2. Vérifier que `pubspec.yaml`, `android/` et `ios/` se trouvent à la racine du projet.
3. Lancer **Pub get**.
4. Sélectionner un simulateur iOS ou le mode de build iOS disponible dans l’espace FlutLab.
5. Pour une archive signée/App Store, renseigner le compte Apple, l’équipe de signature et le profil d’approvisionnement proposés par FlutLab.

## Sauvegardes

La synchronisation Google Drive a été retirée. Les sauvegardes restent locales et peuvent être exportées ou importées manuellement depuis les paramètres.

## Impression thermique

L’impression PDF/iOS est disponible via le dialogue système. Le canal ESC/POS personnalisé existant a été développé pour Android/Windows ; sur iOS, l’application retourne désormais une erreur explicite au lieu de planter lorsqu’un transport thermique natif non pris en charge est sélectionné.
