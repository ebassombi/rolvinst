# Audit global — améliorations gestion réapprovisionnement, stock et pilotage

## Constats traités

- Les réceptions en réapprovisionnement devaient distinguer la qualité de carton `10 kg` ou `15 kg` et porter les dépenses d'achat (transport, manutention, frais divers) jusqu'au coût réel du lot.
- La fiche produit devait permettre de saisir les dépenses d'achat initiales, les intégrer au prix d'achat total et exposer un tableau de bord lot par lot.
- La valeur de stock utilisée par le dashboard et les rapports reposait sur l'agrégat produit historique, moins fiable que la valorisation FIFO par lot.
- Les modules Rapport, Comptabilité, Analytique et IA consomment déjà les statistiques, factures, pertes et dépenses. Leur fiabilité dépend donc surtout de la qualité des écritures générées lors des ventes, pertes et dépenses de lot.

## Recommandations pour rendre l'application plus puissante et rentable

1. **Piloter tous les coûts par lot** : conserver les frais annexes dans `lots_stock.frais_annexes` et utiliser `cout_reel_unitaire` dans les ventes, rapports et analyses de marge.
2. **Éviter les stocks agrégés comme source financière** : utiliser les lots actifs pour calculer la valeur de stock, les quantités restantes, les pertes et la marge.
3. **Standardiser les pertes mensuelles** : catégoriser casse, invendus, démarque, ouverture carton et péremption dans le module pertes afin que les clôtures mensuelles les déduisent systématiquement du résultat net.
4. **Renforcer les tableaux de bord** : privilégier des flux `StreamBuilder` et des requêtes `readsFrom` couvrant les lots pour que les indicateurs se rafraîchissent dès qu'une vente, perte, dépense ou réception est enregistrée.
5. **Sécuriser les modules décisionnels** : faire dépendre Rapport, Comptabilité, Analytique et IA des mêmes repositories métier afin d'éviter les écarts entre chiffres affichés.
6. **Ajouter des tests de régression** : couvrir le calcul `prix achat carton + dépenses`, la consommation FIFO/FEFO, la valeur de stock lot par lot et l'impact des pertes sur les bilans mensuels.
