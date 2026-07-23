# ColdRoom ERP Pro V3 — Design System ERP/POS

## Positionnement
ColdRoom ERP Pro V3 cible les chambres froides, boucheries et grossistes alimentaires. L'interface combine la rigueur d'un ERP comptable avec une vitesse d'exécution POS pour caissiers et magasiniers.

## Palette officielle
| Rôle | Couleur | Usage |
| --- | --- | --- |
| Orange vif | `#FF6B35` | Marque, actions actives, courbe CA |
| Orange sombre | `#E55A2B` | App bar, dégradés premium |
| Ambre | `#FF8C42` | CTA, accents et montants importants |
| Background dark | `#121212` | Fond application par défaut |
| Surface | `#1E1E1E` | Cartes, drawers, inputs |
| Border | `#2A2A2A` | Bordures 1 px |
| Texte principal | `#FFFFFF` | Titres et montants POS |
| Gris 300 | `#B0B0B0` | Métadonnées lisibles |
| Gris 500 | `#808080` | Aides et labels secondaires |
| Success | `#22C55E` | Stock OK, sync |
| Warning | `#F59E0B` | DLC J-7, seuils à surveiller |
| Danger | `#EF4444` | Stock zéro, pertes critiques |
| Info | `#38BDF8` | IA, sync, informations système |

## Typographie
- Headers : Poppins/Inter Bold, 24–32 sp.
- Body : Inter Regular, 14–16 sp.
- Montants POS/KPI : Inter ExtraBold, 28–36 sp.
- Labels métier : uppercase, Inter 11–12 sp, graisse 800/900.

## Composants Flutter Material 3
- `AppTheme` centralise les couleurs, gradients, surfaces, inputs, cards, boutons et navigation.
- `StatCard` fournit les KPI haute lisibilité avec surface sombre, bordure `#2A2A2A` et glow orange subtil.
- `AppDrawer` regroupe la navigation par rôle métier : VENTE, STOCK, ACHAT, FINANCE, PARAMÈTRES.

## Écrans haute fidélité implémentés
1. **Dashboard temps réel** : header orange, sync visible, 4 KPI, alertes actionnables, actions rapides et mini-courbe CA 7 jours.
2. **Drawer ERP métier** : sections par rôle, badge DLC, état actif orange, icône + texte partout.
3. **POS Vente** : stock lisible en kg/cartons, lot FEFO affiché, prix éditable, total 36 sp et bouton panier 56 px.

## États et accessibilité
- Tous les boutons tactiles restent à 48 px minimum, avec CTA POS à 56 px.
- Les alertes utilisent rouge seulement pour critique, orange pour warning et bleu pour information IA/sync.
- Les éléments interactifs gardent texte + icône pour éviter les icônes seules en environnement de caisse.

## Règle métier facturation / impression
La validation POS respecte strictement la hiérarchie **VENTE → FACTURE → IMPRESSION optionnelle**. La vente crée toujours la facture et met à jour le stock avant toute tentative d'impression. Si l'imprimante thermique est absente, non configurée ou inaccessible, l'application conserve la facture et affiche un message non bloquant invitant à imprimer plus tard depuis l'historique.
