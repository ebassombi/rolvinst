# Ajout de la plateforme iOS pour FlutLab

## Éléments ajoutés

- projet Xcode `ios/Runner.xcodeproj` ;
- workspace CocoaPods `ios/Runner.xcworkspace` ;
- `Podfile` compatible avec les plugins Flutter ;
- cible minimale iOS 13.0 ;
- bundle identifier `com.resistance.coldroom` ;
- configuration Debug, Profile et Release ;
- `Info.plist` avec les permissions caméra, photothèque, Face ID, Bluetooth et réseau local ;
- entitlement Keychain pour `flutter_secure_storage` ;
- icônes iPhone/iPad et écran de lancement ;
- initialisation des notifications locales sur Android et iOS ;
- protection contre le plantage du canal d’impression thermique Android sur iOS ;
- guide d’import et de signature dans `ios/FLUTLAB_IOS_SETUP.md`.

## Vérifications réalisées

- syntaxe Ruby du `Podfile` ;
- validité du projet Xcode `project.pbxproj` ;
- validité des fichiers plist, entitlements, workspace et scheme ;
- validité des catalogues JSON ;
- intégrité de toutes les images PNG ;
- présence des configurations Debug, Profile et Release ;
- cohérence de la cible iOS 13 et du bundle identifier.

## Limites

La compilation Xcode réelle ne peut pas être exécutée dans l’environnement Linux utilisé pour préparer l’archive. FlutLab devra exécuter `flutter pub get`, installer les pods et lancer la compilation iOS. Une publication App Store exige en plus les informations de signature Apple. La synchronisation Google Drive a été retirée ; les sauvegardes SQLite sont exportées et restaurées manuellement depuis les paramètres.
