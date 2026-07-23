# Audit et architecture cible ERP ColdRoom

## Synthèse
La refonte introduit une source de vérité append-only pour le stock (`stock_movements`), un FIFO historisé (`consommations_lots`), une séparation logistique par formats (`stock_formats`) et un journal d'audit professionnel (`audit_log`). Les tables historiques existantes sont conservées pour compatibilité.

## Anomalies corrigées ou encadrées
| Gravité | Problème | Impact | Reproduction | Solution |
|---|---|---|---|---|
| Critique | Stock mutable dans `produits.stock` sans stock avant/après | Impossible d'auditer un écart | Créer achat puis vente puis modifier/supprimer une pièce | Ajout `stock_movements` append-only avec `stock_avant`/`stock_apres` |
| Critique | Vente autorisée avec FIFO incomplet via coût estimé | Bénéfice fictif et stock négatif possible | Vendre une quantité supérieure aux lots | Rejet transactionnel si lots insuffisants |
| Critique | FIFO non historisé par facture | Le coût historique peut changer après modification de lot | Modifier lots après une vente | Ajout `consommations_lots` immuable à la création de vente |
| Élevée | Cartons 10/15 kg mélangés au détail | Ruptures et marges fausses | Acheter cartons puis vendre détail | Ajout `stock_formats` et `transferts_detail` |
| Élevée | Suppressions destructrices (`delete`) | Perte de traçabilité | Supprimer facture/achat/produit | Cible: annulation statutaire et mouvements inverses |
| Élevée | Stats pré-calculées divergentes | Dashboard différent des sources | Modifier paiement crédit après vente | Cible: reconstruction et diagnostic automatique |
| Élevée | TVA incluse dans total sans CA HT/TTC partout | Bénéfice fiscalement faux | Facturer avec TVA | Cible: rapports séparant HT, TVA, TTC |
| Moyenne | Frais réels de lot absents | FIFO sous-évalue le coût | Achat avec transport/manutention | Cible: colonnes frais et coût réel lot |
| Moyenne | Clôture mensuelle absente | Périodes anciennes modifiables | Modifier achat d'un mois clos | Ajout `clotures_mensuelles` |

## Schéma cible ajouté
- `stock_movements(id, date, produit_id, type_mouvement, quantite, stock_avant, stock_apres, cout_unitaire, cout_total, utilisateur, reference_document, created_at)`.
- `stock_formats(id, produit_id, format_kg, nb_cartons, poids_total, prix_achat, prix_vente, updated_at)`.
- `transferts_detail(id, produit_id, format_source_kg, nb_cartons, quantite_detail_kg, cout_unitaire_historique, cout_total_historique, reference_document, date)`.
- `consommations_lots(id, lot_id, vente_id, quantite, cout_unitaire, cout_total, date)`.
- `audit_log(id, utilisateur, action, table_nom, avant, apres, date, ip, appareil)`.
- `inventaires`, `clotures_mensuelles`, `diagnostics_erp`.

## Flux métier cible
```mermaid
flowchart LR
  Achat --> Lot[Lots FIFO]
  Achat --> SM[stock_movements ACHAT]
  Lot --> Vente
  Vente --> CL[consommations_lots]
  Vente --> SMV[stock_movements VENTE]
  Inventaire --> Ajustement[stock_movements AJUSTEMENT]
  Gros[stock_formats carton] --> Transfert[transferts_detail]
  Transfert --> Detail[stock_formats détail]
```

## Diagramme ERP
```mermaid
erDiagram
  PRODUITS ||--o{ STOCK_MOVEMENTS : historise
  PRODUITS ||--o{ STOCK_FORMATS : decline
  PRODUITS ||--o{ LOTS_STOCK : possede
  LOTS_STOCK ||--o{ CONSOMMATIONS_LOTS : consomme
  FACTURES ||--o{ CONSOMMATIONS_LOTS : fige_cout
  PRODUITS ||--o{ INVENTAIRES : controle
  PRODUITS ||--o{ TRANSFERTS_DETAIL : transforme
```

## Plan restant obligatoire
1. Remplacer tous les `delete()` par `annuler()` avec statut `ACTIF/ANNULE`.
2. Étendre les lots avec transport, manutention, chargement, déchargement et frais divers.
3. Séparer CA HT, TVA, CA TTC, bénéfice théorique et bénéfice encaissé dans tous les rapports.
4. Bloquer toute modification de période clôturée et forcer les écritures d'ajustement.
5. Ajouter tests d'intégration UI pour transfert détail, inventaire, annulation et clôture.
