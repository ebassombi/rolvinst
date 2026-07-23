# ColdRoom ERP Pro 1.2.1

Application Flutter offline-first de gestion de boucherie et de chambre froide : catalogue produits, approvisionnements par lots, ventes, pertes, comptabilité, rapports et analyses locales.

## Changements principaux de cette version

- accueil séparé du tableau de bord, avec carrousel local d’images et versets d’encouragement ;
- tableau de bord reconstruit et responsive, accessible depuis le menu ;
- thème clair, sombre ou système, mémorisé dans les paramètres ;
- suppression de la synchronisation Google Drive ;
- catalogue produit importable en JSON sans création de stock initial ;
- stock fondé uniquement sur les lots issus des approvisionnements et mouvements validés ;
- tableau de bord des lots avec recherche, impression et export PDF ;
- total général de la facture visible avant validation ;
- pertes en cartons rattachées à un format exact ;
- biométrie système générique : empreinte digitale ou visage ;
- conseils métier locaux : rupture, péremption, heure forte, record de vente, pertes élevées et créances anciennes ;
- documents comptables PDF en texte noir sur fond blanc avec impression ;
- contraintes SQLite renforcées, sauvegarde contrôlée et restauration refusée si le schéma est plus récent que l’application.

## Architecture

```text
UI Flutter / Riverpod
        ↓
Repositories métier
        ↓
Drift / SQLite local
```

La base locale est la source de vérité. Aucune donnée métier n’est synchronisée vers Google Drive ou un autre service cloud.

## Modules

- **Accueil** : images inspirantes, versets et accès rapides.
- **Tableau de bord** : chiffre d’affaires, résultat net, valeur du stock, pertes, alertes et ventes sur 7 jours.
- **Approvisionnement** : entrées par produit, format carton, prix, quantité et lot.
- **Stock** : lots actifs, recherche, valeur, impression et PDF.
- **Ventes** : détail, carton et demi-carton, panier, total visible, factures et crédit.
- **Pertes** : kilogrammes ou cartons avec sélection du format.
- **Comptabilité** : situation financière, dépenses et documents imprimables.
- **Rapports** : journal, compte de résultat, fiche de stock, bilan et exports PDF.
- **Paramètres** : thème, catalogue JSON, sauvegarde/restauration, sécurité, biométrie, notifications et aide.

## Import du catalogue produit

Dans **Paramètres → Stock & devise → Importer le catalogue produit en JSON**, sélectionner un fichier de ce type :

```json
{
  "produits": [
    {
      "code": "POULET-15",
      "nom": "Poulet entier",
      "categorie": "Volaille",
      "format_carton_kg": 15,
      "prix_vente_carton": 25000,
      "prix_vente_kg": 1800,
      "seuil_alerte_kg": 30
    },
    "Foie de bœuf"
  ]
}
```

L’import crée ou actualise uniquement les fiches produits. Il ne crée aucun lot ni aucune quantité. Le stock apparaît après un approvisionnement validé.

Un exemple est fourni dans `assets/data/catalogue_produits_exemple.json`.

## Sécurité locale

- secrets conservés dans `flutter_secure_storage` avec stockage Android chiffré ;
- PIN et schéma hachés avec sel aléatoire et itérations renforcées ;
- verrouillage après plusieurs échecs ;
- biométrie effectuée exclusivement par Android/iOS ;
- SQLite configuré avec clés étrangères, WAL, écriture synchrone complète et effacement sécurisé ;
- triggers empêchant les montants, quantités et identités produit invalides ;
- sauvegardes contrôlées par `integrity_check` avant restauration.

Les sauvegardes SQLite contiennent des données sensibles. Elles doivent être conservées dans un emplacement sûr.

## Notifications

Aucune permission n’est demandée au démarrage. Les conseils restent visibles dans l’application sans permission. Les notifications système sont activées volontairement dans **Paramètres → Conseils & notifications** et peuvent être désactivées à tout moment dans l’application.

## Compilation locale

Prérequis : Flutter 3.44.6 stable, JDK 17 et Android SDK.

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

`lib/data/database/database.g.dart` est un fichier généré par Drift. Il doit être produit par `build_runner` avant l’analyse ou la compilation.

## Version Android de production

Une version de production doit utiliser une clé persistante appartenant au propriétaire de l’application. Créer `android/key.properties` et ne jamais publier la clé dans Git. Le projet ne remplace plus silencieusement la clé de production par une clé debug.

## Base de données

- `schemaVersion = 26` ;
- lots actifs comme source unique du stock réel ;
- catalogue séparé des quantités ;
- CUMP par kilogramme ;
- historique des ventes, retours, pertes et contrepassations conservé ;
- index dédiés aux recherches de produits, factures, lots, formats et dates ;
- anciennes structures de synchronisation Google Drive supprimées à l’ouverture.

## CI

Le workflow `.github/workflows/Apk.yml` :

1. récupère les dépendances ;
2. génère les sources Drift ;
3. vérifie le formatage ;
4. exécute `flutter analyze` ;
5. exécute tous les tests ;
6. construit Windows et un APK Android de validation après réussite des contrôles.

L’APK CI est volontairement un APK de validation debug. Une release officielle doit être signée avec la clé persistante du propriétaire.

## iOS / FlutLab

Importer l’archive complète, exécuter `flutter pub get`, puis :

```bash
dart run build_runner build --delete-conflicting-outputs
```

La signature Apple reste à configurer dans le compte du propriétaire. Les détails sont dans `ios/FLUTLAB_IOS_SETUP.md`.
