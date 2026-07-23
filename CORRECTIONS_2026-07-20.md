# Rapport de corrections — ColdRoom ERP Pro

Date : 20 juillet 2026
Version du projet : 1.2.1+4
Schéma de base de données : 26

## 1. Accueil et tableau de bord

- Le tableau de bord n’est plus l’écran affiché à l’entrée de l’application.
- Un nouvel accueil a été créé avec trois images locales, défilement automatique et versets bibliques d’encouragement.
- Le tableau de bord est maintenant un module distinct accessible depuis le menu.
- Il a été reconstruit avec une grille responsive pour téléphone, tablette et grand écran.
- Le résultat net affiché correspond désormais à la marge facturée diminuée des pertes et des dépenses.
- Les données sont observées directement depuis les tables métier afin d’intégrer les ventes réalisées après l’ouverture de l’écran.
- Les alertes n’assimilent plus une simple fiche de catalogue jamais approvisionnée à une rupture de stock.

## 2. Catalogue, stock et lots

- Une nouvelle fiche produit démarre obligatoirement à zéro et ne crée plus de lot `INITIAL`.
- Les anciens lots restent conservés afin de préserver les historiques, factures, CUMP et mouvements existants.
- Un import JSON de catalogue produit a été ajouté dans les paramètres.
- L’import accepte une liste de noms ou des objets détaillés et met à jour les produits existants sans créer de quantité.
- Le module Stock ouvre maintenant un tableau de bord des lots avec recherche par nom/référence, indicateurs, affichage responsive, impression et export PDF.
- Les alertes de stock bas ne concernent que les produits ayant réellement eu un approvisionnement.

## 3. Ventes et pertes

- Le total complet de la facture est affiché en haut de l’interface de vente avant validation.
- La suppression d’une ligne et le vidage du panier demandent confirmation.
- Une perte en carton impose la sélection d’un format réellement disponible dans les lots actifs.
- Le retrait FEFO consomme uniquement les cartons fermés du format choisi.
- Le repository refuse une perte lorsque le nombre de cartons, le format et la quantité totale ne correspondent pas exactement.

## 4. Comptabilité et documents PDF

- Les documents comptables utilisent un fond PDF blanc explicite et du texte noir afin d’éviter les pages blanches ou les écritures invisibles en mode sombre.
- La situation comptable, le journal de caisse, le stock/pertes, le rapport mensuel et le bilan annuel disposent d’une impression directe.
- Les rapports peuvent être partagés/enregistrés en PDF depuis le sélecteur du système.

## 5. Mode sombre et responsive

- Ajout des modes `Système`, `Clair` et `Sombre` dans les paramètres.
- Le choix est mémorisé localement.
- Les écrans principaux ont été adaptés aux couleurs du thème.
- La largeur minimale globale des boutons a été corrigée afin d’éviter les débordements sur les petits écrans.
- La version minimale déclarée est Flutter 3.29 avec Dart 3.7.

## 6. Sécurité et base de données

- Les secrets Android utilisent le stockage chiffré.
- PIN et schéma sont hachés avec un sel aléatoire et 120 000 itérations ; les anciennes valeurs sont migrées après une authentification réussie.
- Le changement de PIN exige le PIN actuel.
- Le bouton de reconfiguration depuis l’écran verrouillé a été remplacé par une aide sécurisée afin d’éviter un contournement.
- L’authentification biométrique utilise la biométrie système générique, empreinte ou visage, et Android utilise `FlutterFragmentActivity`.
- SQLite est configuré avec clés étrangères, WAL, synchronisation complète, suppression sécurisée, délai d’attente et index complémentaires.
- Le schéma 26 installe 16 triggers empêchant notamment les quantités négatives, surpaiements, produits sans identité, pertes nulles et lignes d’achat/vente incohérentes.
- Une restauration provenant d’un schéma plus récent que l’application est refusée.
- Les dépendances Flutter inutilisées `image`, `image_picker`, `provider` et `cupertino_icons` ont été retirées du `pubspec.yaml`.
- La CI ne fabrique plus de clé Android release jetable ; elle exécute désormais génération Drift, formatage, analyse, tests et builds de validation.

## 7. Notifications intelligentes et aide

- Aucune permission de notification n’est demandée automatiquement au démarrage.
- L’utilisateur peut activer explicitement les notifications dans les paramètres.
- L’analyse locale est relancée périodiquement pendant l’utilisation de l’application.
- Conseils prévus : rupture/seuil bas, péremption, plage horaire la plus active, record journalier, taux de perte élevé et créances anciennes.
- Une boîte de dialogue peut afficher le conseil prioritaire dans l’accueil sans dépendre de l’autorisation système.
- Un guide d’utilisation en neuf étapes est accessible depuis le bouton `?` et le menu Aide.

## 8. Google Drive

- Le service de synchronisation Google Drive a été supprimé.
- Les dépendances Google Drive/Google Sign-In ont été retirées du `pubspec.yaml`.
- Les anciennes tables techniques de synchronisation sont supprimées à l’ouverture de la base.
- Les sauvegardes restent locales avec export et restauration manuels.
- `flutter pub get` régénérera `pubspec.lock` sans les anciennes dépendances Google.

## Contrôles exécutés dans l’environnement d’audit

- analyse syntaxique Tree-sitter de 137 fichiers Dart : réussie ;
- détection des expressions `const` utilisant un contexte dynamique : réussie après correction ;
- validation des JSON, YAML et XML : réussie ;
- vérification des imports relatifs : réussie, hors `database.g.dart` généré par Drift ;
- compilation SQLite des 16 triggers de sécurité : réussie ;
- six écritures invalides testées et correctement rejetées par SQLite ;
- vérification de la présence des images et du catalogue JSON d’exemple : réussie ;
- contrôle d’intégrité de l’archive finale : réussi.

## Contrôle restant obligatoire

Le SDK Flutter/Dart n’était pas installé dans l’environnement utilisé pour modifier l’archive. Il n’a donc pas été possible d’exécuter réellement l’analyseur Flutter, les tests ni la compilation APK. Les commandes suivantes doivent réussir dans FlutLab, en local ou dans la CI :

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

Le fichier `lib/data/database/database.g.dart` est volontairement généré par Drift et n’est pas présent avant l’exécution de `build_runner`.
