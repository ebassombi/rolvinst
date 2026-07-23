# ColdRoom ERP Pro — Architecture Enterprise Performance

## Objectifs et limites physiques

Cette architecture cible des bases SQLite locales de plusieurs dizaines de Go et des historiques de plusieurs millions de lignes. Le temps inférieur à 100 ms est un **SLO mesuré** pour les opérations indexées et paginées sur le matériel cible; il ne peut pas être garanti pour `VACUUM`, un export complet, une migration initiale ou un rapport portant sur toute la base.

## Chemin de données

```text
Flutter UI (pages <= 50)
  -> StateNotifier / Provider
  -> repositories paginés
  -> SQLite WAL (connexion Drift en arrière-plan)
       |- tables actives: 24 derniers mois
       |- stats_journalieres -> hebdo / mensuelles / annuelles
       |- journal_actions + corbeille
       `- ATTACH coldroom_archive.sqlite (recherche UNION transparente)
```

## SQLite

La connexion applique `WAL`, `synchronous=NORMAL`, `temp_store=MEMORY`, `foreign_keys=ON`, un cache de 80 MiB, `busy_timeout`, `mmap_size` et un auto-checkpoint à 4 000 pages. Les index couvrent les filtres et tris fréquents. `DatabaseMaintenanceService` fournit checkpoint, `ANALYZE`, `REINDEX`, `PRAGMA optimize` et `VACUUM`.

`VACUUM` doit être planifié hors production: il peut requérir jusqu'à la taille de la base en espace libre et prend un verrou exclusif.

## Agrégats

Des triggers O(1) alimentent `stats_journalieres` lors des ventes, achats, pertes et dépenses. Les tables hebdomadaires, mensuelles et annuelles sont reconstruites depuis les statistiques quotidiennes, pas depuis les transactions. Après restauration/import massif, appeler `StatsRepository.reconstruire()`.

Le bénéfice reste fondé exclusivement sur `lignes_facture.prix_achat`:

- facturé: facture `payee` ou `credit`;
- encaissé: facture `payee`;
- coût nul: marge non ajoutée.

## Archivage

`ArchiveService` déplace les transactions antérieures à 24 mois dans `coldroom_archive.sqlite`. Les statistiques restent dans la base active. `rechercherFactures()` effectue une pagination `UNION ALL` active + archive sans exposer l'emplacement à l'UI.

Avant le premier archivage en production:

1. créer une sauvegarde;
2. reconstruire et contrôler les statistiques;
3. lancer l'archivage hors heures de pointe;
4. exécuter un checkpoint puis `VACUUM` si l'espace doit être rendu au système.

## Cache et pagination

`EnterpriseCacheService` maintient uniquement les référentiels (produits, fournisseurs, paramètres), invalidés automatiquement par Drift. Les transactions ne sont jamais mises en cache. `PageRequest` plafonne chaque page à 50 éléments. Les exports utilisent des fenêtres de 5 000 lignes et encodent chaque fenêtre dans un isolate.

## Prédictions locales

`PredictiveService` utilise une moyenne mobile pondérée 7/30/90 jours, estime les jours avant rupture et signale une journée supérieure à trois fois la moyenne 30 jours. Le modèle est explicable, hors ligne et borné à 50 produits par appel. Il constitue un socle; la qualité doit être évaluée sur les données réelles avant automatisation des commandes.

## Sécurité et résilience

- `journal_actions`: journal append-only des actions métier;
- `corbeille`: payload JSON restaurable avec rétention;
- sauvegarde SQLite existante, complétée par checkpoint WAL avant copie;
- `PRAGMA quick_check` exposé par le diagnostic de maintenance;
- aucune donnée transactionnelle n'est supprimée par l'archivage avant sa copie dans la base archive.

## OCR facture

L'OCR n'est pas activé sans moteur natif. L'architecture recommandée est: image locale -> isolate de prétraitement -> moteur OCR embarqué -> normalisation produits -> écran de validation humaine -> création du brouillon d'achat. Aucune écriture en base ne doit être faite sans confirmation de l'utilisateur.

## Exploitation

- checkpoint intelligent: toutes les 15 minutes;
- `PRAGMA optimize`: quotidien;
- `ANALYZE`: après import massif et mensuellement;
- archivage: mensuel;
- sauvegarde: quotidienne, avec rotation;
- `VACUUM`: uniquement si fragmentation élevée ou après archivage massif.

## Tests de performance

Les tests automatisés vérifient les contrats stables: utilisation des index, plafond de pagination et mise à jour des agrégats. Les benchmarks de latence absolue doivent être exécutés sur Android et Windows réels avec jeux de 10 Go et 50 Go; une mesure CI en mémoire ne représente pas les performances disque utilisateur.
