# Rapport d’audit complet du front — ColdRoom ERP Pro

**Version corrigée : 1.2.1+4**  
**Date de l’audit : 13 juillet 2026**

## 1. Conclusion générale

Le front a été audité sur l’ensemble des **20 routes**, des **21 écrans** et des composants visuels partagés. L’anomalie principale était structurelle : l’application imposait un **thème sombre global**, alors que la majorité des écrans utilisaient des surfaces blanches ou très claires. Les textes sans couleur explicite héritaient donc parfois du blanc du thème sombre et devenaient invisibles ou très difficiles à lire.

La correction a été faite à deux niveaux :

1. correction centrale du système de thème et de la palette ;
2. correction ciblée des écrans, badges, boutons, graphiques, états désactivés, messages et panneaux sombres.

Le front utilise désormais un thème clair cohérent pour les écrans métier, tandis que l’écran Rapports, volontairement sombre, est isolé dans un thème sombre local.

## 2. Périmètre analysé

L’audit a porté sur :

- les écrans d’authentification et de démarrage ;
- le tableau de bord et le menu ;
- le stock et les cartons ;
- les ventes, achats, retours et pertes ;
- les tiers et la comptabilité ;
- les rapports journalier, mensuel et annuel ;
- l’analytique et l’agent IA ;
- les paramètres et l’import ;
- les AppBar, Drawer, navigation inférieure et menus ;
- les cartes, tableaux, dialogues et feuilles modales ;
- les champs, sélecteurs, listes, onglets et infobulles ;
- les boutons normaux, sélectionnés, désactivés et en chargement ;
- les SnackBar, messages de succès, avertissement et erreur ;
- les graphiques, badges, chips et indicateurs de statut ;
- les barres système Android sur écrans clairs et sombres.

Le script statique inspecte **41 fichiers d’interface**. Avec les fichiers centraux du thème, **44 fichiers front** sont couverts par l’audit.

## 3. Anomalies principales détectées et corrigées

### 3.1 Texte blanc sur fond blanc

**Cause :** `ThemeMode.dark` était imposé dans `main.dart`, mais de nombreux écrans utilisaient `Colors.white` comme fond. Les textes sans style explicite héritaient du texte blanc du thème sombre.

**Correction :**

- thème global basculé vers `ThemeMode.light` ;
- couleur de texte principale explicitement sombre sur surfaces claires ;
- couleur `onSurface` définie dans le `ColorScheme` ;
- cartes, dialogues, tableaux, champs et listes alignés sur ce système.

### 3.2 Écran Rapports sombre contaminant le reste du design

L’écran Rapports est volontairement sombre. Il utilise désormais un thème sombre **local**, sans imposer ce thème aux autres écrans.

Les textes, icônes, bordures et graphiques de cet écran utilisent des variantes lumineuses dédiées : `primaryOnDark`, `successOnDark`, `warningOnDark`, `dangerOnDark` et `infoOnDark`.

### 3.3 Couleurs d’état trop claires

Les anciennes couleurs vertes, orange, rouges et bleues étaient parfois trop lumineuses pour du texte blanc ou trop pâles comme texte sur fond blanc.

La palette a été remplacée par des couleurs plus foncées et lisibles :

| Usage | Nouvelle couleur | Contraste sur blanc |
|---|---:|---:|
| Primaire | `#0F5FCC` | 5,95:1 |
| Succès | `#1B5E20` | 7,87:1 |
| Avertissement | `#8A4B00` | 6,80:1 |
| Danger | `#B3261E` | 6,54:1 |
| Information | `#0B57D0` | 6,39:1 |
| Violet analytique | `#7B1FA2` | 8,20:1 |
| Texte secondaire | `#5F6368` | 6,05:1 |

Ces valeurs dépassent le seuil **WCAG AA de 4,5:1** pour le texte normal.

### 3.4 Contrastes sur surfaces sombres

| Usage sombre | Couleur | Contraste sur `#050505` |
|---|---:|---:|
| Primaire | `#8AB4F8` | 9,67:1 |
| Succès | `#66BB6A` | 8,62:1 |
| Avertissement | `#FFB74D` | 11,78:1 |
| Danger | `#EF5350` | 5,85:1 |
| Information | `#64B5F6` | 9,20:1 |

### 3.5 Boutons désactivés et indicateurs de chargement

Sur les écrans de connexion et de configuration, l’indicateur blanc pouvait disparaître sur un bouton devenu gris lorsqu’il était désactivé.

Les couleurs des boutons désactivés et des indicateurs ont été séparées. Le texte désactivé possède maintenant un contraste de **5,48:1** sur son fond.

### 3.6 Agent IA

Corrections effectuées :

- action d’AppBar auparavant blanche sur fond blanc ;
- bulle utilisateur avec bleu suffisamment foncé et texte blanc ;
- bulle assistant avec fond gris clair et texte sombre ;
- séparation claire entre les deux interlocuteurs.

### 3.7 Analytique

Le texte des positions dans les avatars de classement pouvait hériter d’une couleur sombre sur un fond coloré sombre. Le texte des rangs est maintenant explicitement blanc.

### 3.8 Vente par format

Le sous-titre du format sélectionné utilisait un blanc semi-transparent trop faible sur le bleu. Il utilise maintenant un blanc plein.

### 3.9 Stock et alertes

Les alertes utilisaient une couleur orange trop claire. La couleur d’avertissement a été assombrie et harmonisée sur :

- l’icône ;
- le texte ;
- les badges ;
- les panneaux d’alerte.

### 3.10 Comptabilité et tiers

Les couleurs Material brutes (`green`, `red`, `orange`, `blue`, `grey`, `purple`) ont été remplacées par les couleurs sémantiques du thème. Les soldes positifs, négatifs et les catégories comptables restent lisibles sur fond clair.

### 3.11 Navigation et Drawer

Sur le Drawer sombre, le bleu sélectionné était trop foncé et se confondait avec le fond. Il utilise maintenant la variante `primaryOnDark`.

Les éléments sélectionnés et non sélectionnés de la navigation possèdent des couleurs distinctes pour le texte et les icônes.

### 3.12 Champs, cartes et tableaux

Les composants partagés ont été rendus adaptatifs :

- `FieldCard` utilise la surface du thème et sa bordure ;
- `SelectorRow` utilise `onSurface` ;
- les montants restent lisibles même quand le champ est désactivé ;
- les titres de tableaux ont un fond léger et un texte bleu foncé ;
- les lignes de données utilisent le texte de surface ;
- les dialogues et feuilles modales utilisent les mêmes règles.

### 3.13 Messages de succès et d’erreur

Les SnackBar utilisent maintenant :

- un fond vert foncé pour le succès ;
- un fond rouge foncé pour l’erreur ;
- du texte et des icônes blancs ;
- un style flottant uniforme.

### 3.14 Barre système Android

Les écrans de connexion, de configuration et de rapports utilisent désormais le bon mode d’icônes système :

- icônes claires sur les fonds sombres ;
- icônes sombres sur les écrans clairs.

## 4. Couverture écran par écran

| Module | État après correction |
|---|---|
| Splash | couleur principale et barre système harmonisées |
| Configuration initiale | fond sombre lisible, chargement visible, champs cohérents |
| Connexion | fond sombre lisible, chargement et états désactivés corrigés |
| Tableau de bord | texte hérité maintenant sombre sur cartes blanches |
| Menu | navigation et titres alignés sur le thème clair |
| Stock | titres, recherche, alertes, cartes et onglets corrigés |
| Cartons | héritage clair sécurisé par le thème central |
| Ventes | formats sélectionnés, champs, boutons et panneaux corrigés |
| Achats | champs, cartes, dialogues et actions sécurisés par le thème central |
| Tiers | soldes positifs et négatifs lisibles |
| Pertes | sélecteurs et bordures de sélection lisibles |
| Retours | boutons de conformité et états sélectionnés lisibles |
| Comptabilité | toutes les couleurs d’état remplacées par la palette sémantique |
| Rapports | thème sombre isolé, graphiques et accents adaptés |
| Journal de caisse | composants clairs sécurisés par le thème central |
| Rapport mensuel | tableaux et textes sécurisés par le thème central |
| Bilan annuel | tableaux et textes sécurisés par le thème central |
| Analytique | rangs, badges et couleurs analytiques corrigés |
| Paramètres | textes secondaires et panneaux harmonisés |
| Import | champs, dialogues et actions sécurisés par le thème central |
| Agent IA | AppBar et bulles de conversation corrigées |

## 5. Fichiers principaux modifiés

- `lib/main.dart`
- `lib/core/theme/app_colors.dart`
- `lib/core/theme/app_gradients.dart`
- `lib/core/theme/app_theme.dart`
- `lib/core/utils/snack_helper.dart`
- `lib/shared/widgets/app_drawer.dart`
- `lib/shared/widgets/field_row.dart`
- `lib/shared/widgets/premium_widgets.dart`
- `lib/shared/widgets/stat_card.dart`
- `lib/features/auth/login_screen.dart`
- `lib/features/auth/setup_wizard_screen.dart`
- `lib/features/ai_agent/ai_agent_screen.dart`
- `lib/features/analytique/analytique_screen.dart`
- `lib/features/comptabilite/comptabilite_screen.dart`
- `lib/features/parametres/parametres_screen.dart`
- `lib/features/rapports/rapports_screen.dart`
- `lib/features/splash/splash_screen.dart`
- `lib/features/stock/stock_screen.dart`
- `lib/features/tiers/tiers_screen.dart`
- `lib/features/ventes/ventes_screen.dart`

## 6. Prévention des régressions

Deux protections ont été ajoutées :

### Test Flutter

`test/theme/theme_contrast_test.dart` vérifie :

- les couleurs sémantiques sur fond blanc ;
- le texte blanc sur les boutons colorés ;
- les variantes sur fond sombre ;
- les couples `onSurface/surface`, `onPrimary/primary` et `onError/error` ;
- les états désactivés.

### Audit statique

`tool/front_contrast_audit.py` vérifie :

- que le thème global reste clair ;
- que l’écran Rapports reste isolé en thème sombre ;
- que les couleurs principales respectent 4,5:1 ;
- qu’aucune couleur Material brute à risque ne réapparaisse ;
- qu’aucun texte blanc ne soit ajouté dans un écran clair non autorisé.

Le script est exécuté automatiquement dans `.github/workflows/ci.yml`.

## 7. Vérifications exécutées

Contrôles réussis dans l’environnement disponible :

- audit statique des 41 fichiers d’interface ;
- contrôle des ratios de contraste de la palette ;
- absence de couleurs Material brutes à risque dans le front ;
- contrôle des imports du thème et de la barre système ;
- équilibrage des parenthèses, crochets et accolades des fichiers Dart ;
- validation YAML de `pubspec.yaml`, `analysis_options.yaml` et du workflow CI ;
- absence de marqueurs de conflit Git ;
- compilation Python du script d’audit ;
- contrôle de l’intégrité de l’archive ZIP finale.

## 8. Limite de validation

Le SDK Flutter/Dart n’est pas installé dans l’environnement de correction. Les commandes suivantes n’ont donc pas été exécutées localement :

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter build apk
```

Le workflow CI inclus dans le projet exécute automatiquement ces opérations avec Flutter 3.44.6. L’audit effectué ici est un audit complet du code source du front et de ses règles de contraste ; une dernière inspection visuelle sur téléphone reste recommandée après génération de l’APK, notamment pour les différences propres aux écrans, aux polices et aux réglages d’accessibilité du système.
