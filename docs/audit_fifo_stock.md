# Audit FIFO, stock et facturation

## Flux audité

Validation UI → validation métier → contrôle produit actif → contrôle stock disponible → contrôle lots FIFO ouverts → création facture → création lignes → consommation lots → mise à jour stocks produit → mise à jour compte client → synchronisation stock.

## Problèmes détectés et corrections

| Fichier | Méthode | Impact | Correction |
| --- | --- | --- | --- |
| `lib/data/repositories/facture_repository.dart` | `creerFacture` | La validation stock était faite pendant la transaction, ce qui pouvait créer des rollbacks tardifs et des messages techniques. | Ajout d'une validation pré-transaction claire pour produit, palier, quantité, prix, lots disponibles et stock suffisant. |
| `lib/data/repositories/facture_repository.dart` | `creerFacture` | Les stocks produit pouvaient diverger des compartiments FIFO après vente. | Synchronisation automatique après création atomique de facture. |
| `lib/data/repositories/lot_repository.dart` | `prixReferencePourPalier`, `consommerGrosFIFO` | Prix carton recalculé depuis le prix détail lorsque `prixGrosPack` était absent. | Suppression du calcul interdit `prixDetail × format`; les prix de lots restent la source de vérité, avec fallback produit uniquement. |
| `lib/data/repositories/achat_repository.dart` | `validerBon` | Chaque approvisionnement créait un lot même si un lot FIFO compatible existait. | Fusion automatique des lots compatibles et création d'un nouveau lot uniquement en cas de différence de prix/format. |
| `lib/data/repositories/diagnostic_erp_repository.dart` | `verifierIntegrite` | Diagnostic partiel basé sur mouvements, insuffisant pour les compartiments gros/détail. | Ajout de `synchroniserStocks`, `diagnostiquerStock` et `reparerStock` basés sur lots FIFO. |

## Limites restantes recommandées

- Ajouter une colonne persistante `etatLot` si l'UI doit afficher explicitement `OUVERT/FERMÉ`; le statut est actuellement déduit des quantités restantes.
- Étendre les écrans au design glassmorphism/orange fourni dans une passe UI dédiée.
- Ajouter des tests de non-régression dès qu'un SDK Flutter/Dart est disponible dans l'environnement.
