# Rapport de corrections — ColdRoom ERP Pro

**Projet traité :** `ColdRoom_ERP_Pro_phase10_diagnostic`  
**Version de base de données après correction :** 25  
**Date :** 13 juillet 2026

## 1. Résultat général

Les anomalies identifiées lors du diagnostic ont été corrigées dans les domaines suivants : stock, achats, ventes, retours, crédits, paiements, statistiques, sauvegarde/restauration, import/export, archivage, sécurité locale et fichiers de compilation Android/Windows.

Le correctif porte sur **65 éléments applicatifs du projet, hors présent rapport** : **52 fichiers modifiés**, **10 fichiers ajoutés** et **3 anciens workflows CI supprimés/remplacés**. Parmi ces changements, **41 fichiers Dart** ont été modifiés ou ajoutés.

## 2. Corrections critiques appliquées

### 2.1 Achats et stock

- Suppression du double comptage des achats simples exprimés en kilogrammes.
- Une réception en vrac ne crée plus simultanément des cartons virtuels et la même quantité en vrac.
- Les lots actifs sont maintenant la source de vérité pour :
  - le stock total ;
  - le stock disponible ;
  - le CUMP ;
  - la valeur du stock.
- Synchronisation systématique du cache produit après chaque mouvement de lot.
- Les ajustements manuels positifs créent un lot traçable.
- Les ajustements manuels négatifs consomment les lots selon FEFO.
- Les pertes et destructions consomment les lots sans déduire une seconde fois le cache produit.
- L’annulation d’un achat est refusée lorsque le lot a déjà été consommé ou lorsque des paiements existent.
- Une réception vide est refusée.
- Les cartons et demi-cartons doivent être saisis en nombres entiers.
- Les quantités, formats et prix non positifs sont rejetés.

### 2.2 Ventes et unités commerciales

- Séparation claire entre :
  - kilogrammes ;
  - cartons ;
  - demi-cartons.
- La quantité commerciale n’est plus confondue avec la quantité sortie du stock en kilogrammes.
- Le prix du demi-carton est désormais appliqué à un nombre de demi-cartons, et non à un nombre de kilogrammes.
- Le coût réel de sortie est calculé depuis les lots effectivement consommés.
- Le prix affiché par l’interface est conservé lorsqu’il est explicitement saisi ; le prix du lot sert uniquement de valeur de repli.
- Le panier et la facture utilisent la même logique de valorisation.
- Les cartons et demi-cartons fractionnaires sont refusés.

### 2.3 Remise, TVA et marge

- Passage du schéma SQLite à la version 25.
- Ajout, sur chaque ligne de facture, de :
  - `total_brut` ;
  - `remise_montant` ;
  - `total_net_ht` ;
  - `tva_montant`.
- La marge est maintenant calculée sur le montant net HT après remise, et non sur le montant brut.
- Le total TTC de ligne est cohérent avec la remise et la TVA de la facture.
- Migration automatique des anciennes lignes de facture.
- Les statistiques de bénéfice suivent maintenant les mises à jour de marge des lignes.

### 2.4 Ventes à crédit et paiements

- Une vente à crédit exige désormais une fiche client réelle et un `clientId` valide.
- La créance est rattachée au bon client.
- Les paiements clients sont affectés aux factures ouvertes les plus anciennes.
- Les paiements fournisseurs sont affectés aux bons d’achat ouverts les plus anciens.
- Chaque règlement crée un historique de paiement et des écritures comptables.
- Les soldes des tiers et les statuts des documents sont mis à jour ensemble dans une transaction.
- Les surpaiements ne sont plus absorbés silencieusement.

### 2.5 Retours clients et annulations

- Correction des retours partiels successifs : le reliquat est calculé à partir de la quantité réellement restante.
- Ventilation proportionnelle correcte du :
  - brut ;
  - montant de remise ;
  - net HT ;
  - TVA ;
  - TTC ;
  - coût repris ;
  - bénéfice.
- Un retour conforme réintègre le stock dans un lot de retour traçable.
- Un retour non conforme crée une quarantaine.
- La destruction d’une quarantaine génère une perte valorisée au lieu d’effacer simplement le stock.
- Un avoir est créé lorsque le montant déjà encaissé devient supérieur au nouveau total dû.
- L’annulation d’une facture :
  - réintègre uniquement le reliquat réellement vendu ;
  - ajuste la créance ;
  - crée l’avoir nécessaire ;
  - génère les contre-écritures comptables ;
  - corrige les statistiques.

### 2.6 Migration de `retours_clients`

- Suppression du conflit entre l’ancienne table SQL brute et la table Drift typée.
- Détection du schéma existant avant migration.
- Renommage sécurisé de toute table incompatible vers un nom de récupération libre.
- Copie idempotente des anciens retours dans le nouveau schéma.
- Reconstitution du coût repris lorsque les anciennes données le permettent.
- Suppression de la table temporaire uniquement après reprise des données.
- La migration peut reprendre après une interruption sans dupliquer les retours déjà copiés.

### 2.7 Statistiques et tableau de bord

- Reconstruction des statistiques depuis les sources transactionnelles lorsque les totaux sont incohérents.
- Exclusion des achats annulés, pertes annulées et factures annulées.
- Mise à jour du bénéfice lors d’un retour ou d’une modification de marge.
- Correction des timestamps historiques stockés en millisecondes au lieu de secondes.
- Les alertes de stock et de péremption utilisent les lots actifs et le stock total réel.
- Les lots épuisés, annulés, archivés ou en quarantaine ne sont plus comptés comme stock vendable.

### 2.8 Dépenses liées aux lots

- Une modification ou annulation contre-passe d’abord l’ancienne imputation.
- Les frais annexes du lot sont recalculés.
- Le coût réel unitaire du lot est recalculé.
- Le CUMP du produit est recalculé après chaque variation.
- Les écritures comptables de dépense sont contre-passées lors d’une annulation.

### 2.9 Sauvegarde SQLite et restauration

- Création d’un instantané SQLite cohérent après checkpoint WAL.
- Utilisation de `VACUUM INTO` pour produire une sauvegarde autonome.
- Contrôle d’intégrité de la sauvegarde avant partage.
- La restauration ne remplace plus le fichier pendant que Drift conserve une connexion ouverte.
- Import de la sauvegarde dans la connexion active sous transaction.
- Suppression préalable de toutes les tables métier actuelles, y compris celles absentes d’une ancienne sauvegarde, afin d’éviter le mélange de deux bases.
- Contrôle `foreign_key_check` avant validation.
- Reconstruction du stock, du CUMP et des statistiques après restauration.
- La file locale de synchronisation n’est pas restaurée afin d’éviter la réémission d’anciennes opérations.

### 2.10 Import/export JSON

- Import basé sur le schéma réel des tables et non sur une liste incomplète de colonnes.
- Import transactionnel avec annulation complète en cas de relation invalide.
- Restauration des tables métier récentes : paiements, avoirs, retours, écritures comptables, coûts, statuts et données de lots.
- Contrôle des clés étrangères avant commit.
- Reconstruction automatique des stocks et statistiques.
- L’export JSON lit toutes les tables dans une transaction unique pour fournir un instantané cohérent malgré des écritures concurrentes.

### 2.11 Archivage

- Archivage ordonné des dépendances enfants avant les documents parents.
- Prise en compte des lignes de facture, consommations de lots, paiements, retours, avoirs et audits.
- Les lots et achats ne sont archivés que lorsqu’aucune référence opérationnelle ne les utilise encore.
- Les écritures comptables restent dans la base opérationnelle pour préserver le grand livre.
- Correction de la conversion des timestamps de l’historique : les secondes ne sont plus interprétées comme des millisecondes.

### 2.12 Sécurité locale

- Le PIN et le schéma ne sont plus enregistrés en clair.
- Stockage sous forme de dérivation salée et itérative SHA-256.
- Migration automatique des anciennes valeurs en clair après une authentification réussie.
- Comparaison en temps constant.
- Verrouillage persistant après plusieurs échecs, même après redémarrage de l’application.
- Validation renforcée : PIN à quatre chiffres et schéma composé de nœuds distincts.

### 2.13 Accès réseau de l’agent local

- HTTP non chiffré accepté uniquement pour `localhost` et les adresses IPv4 privées du réseau local.
- HTTPS exigé pour les hôtes distants.
- Les snapshots financiers et alertes utilisent uniquement les lots opérationnels actifs.

### 2.14 Android, Windows et CI

- Signature release Android conditionnelle : aucune signature debug n’est utilisée pour une release.
- Java 17 configuré.
- Ajout d’un bootstrap du Gradle Wrapper lorsque le JAR n’est pas présent.
- Vérification SHA-256 de la distribution Gradle 8.14.3.
- Correction des fichiers Windows manquants : ressources, manifeste, `Runner.rc`, `resource.h` et CMake.
- Alignement du canal d’impression Flutter/Kotlin.
- Remplacement des trois workflows CI fragmentés par un workflow unique qui exécute :
  - récupération des dépendances ;
  - génération Drift ;
  - formatage ;
  - analyse statique ;
  - tests ;
  - build APK debug ;
  - build Windows release.

### 2.15 Tests

- Suppression des tests factices contenant uniquement `expect(true, isTrue)`.
- Ajout ou renforcement des tests pour :
  - achats en vrac ;
  - synchronisation lots/produits ;
  - FEFO ;
  - unités carton et demi-carton ;
  - retours partiels successifs ;
  - quarantaine et destruction ;
  - ventes à crédit ;
  - paiements et annulations ;
  - statistiques après remise/TVA/retour ;
  - sécurité des URL IA ;
  - construction des écrans et registre des routes.

## 3. Vérifications effectuées dans l’environnement disponible

Les contrôles suivants ont été exécutés avec succès :

- analyse lexicale et équilibrage des délimiteurs sur les **41 fichiers Dart modifiés ou ajoutés** ;
- absence de marqueurs de conflit Git, `TODO`, `FIXME`, `UnimplementedError` et tests factices dans `lib/` et `test/` ;
- compilation Java de `WrapperBootstrap.java` ;
- validation syntaxique de `android/gradlew` avec `bash -n` ;
- lecture valide des fichiers YAML du projet et du workflow CI ;
- validation XML du manifeste Android et du manifeste Windows ;
- contrôle du package/namespace de `MainActivity` ;
- présence des fichiers de plateforme Android et Windows attendus ;
- simulation SQLite de la migration de l’ancienne table `retours_clients` ;
- vérification de l’idempotence de cette migration ;
- simulation SQLite de la migration des montants de ligne vers la version 25 ;
- contrôle d’intégrité des clés étrangères dans la base synthétique ;
- absence de fichiers compilés temporaires dans l’archive.

## 4. Limite de validation à connaître

Le SDK Flutter/Dart n’est pas installé dans l’environnement où les corrections ont été réalisées. Par conséquent, les commandes suivantes n’ont pas pu être exécutées localement :

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter build apk
flutter build windows
```

Le workflow CI livré dans `.github/workflows/ci.yml` exécute précisément ces contrôles et builds. Le fichier `database.g.dart` ainsi que `pubspec.lock` ne sont pas fabriqués manuellement : ils seront générés normalement par `flutter pub get` et `build_runner` dans un environnement Flutter.

## 5. Procédure de premier lancement recommandée

```bash
flutter clean
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter run
```

Avant d’ouvrir une base de production, conserver une copie du fichier SQLite existant. Au premier démarrage, l’application effectuera les migrations jusqu’à la version 25 et reconstruira les statistiques si une incohérence est détectée.

## 6. Audit complet du front et correction des contrastes — version 1.2.1+4

- Remplacement du thème sombre global par un thème clair cohérent avec les écrans métier à fond blanc.
- Isolation explicite de l’écran Rapports dans un thème sombre local.
- Correction des AppBar, cartes, dialogues, feuilles modales, champs, listes, onglets, boutons, navigation et tableaux.
- Nouvelle palette WCAG AA : primaire, succès, avertissement, danger, information et texte secondaire dépassent 4,5:1 sur fond clair.
- Ajout de variantes lumineuses dédiées aux panneaux sombres pour les graphiques, icônes et bordures.
- Correction des bulles de l’agent IA, classements analytiques, chips de formats, alertes de stock et couleurs comptables.
- Correction des états chargement et désactivé, y compris les indicateurs qui étaient blancs sur des boutons gris.
- Correction des icônes de barre système sur les écrans d’authentification et de rapports sombres.
- Harmonisation des SnackBar succès/erreur avec texte et icônes blancs sur fonds suffisamment foncés.
- Ajout du test `test/theme/theme_contrast_test.dart`.
- Ajout de l’audit reproductible `tool/front_contrast_audit.py`, exécuté automatiquement par la CI.
