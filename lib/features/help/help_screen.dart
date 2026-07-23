import 'package:flutter/material.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _steps = <(String, String, IconData)>[
    ('1. Créer le catalogue', 'Dans Paramètres, importez un fichier JSON contenant les noms et les prix des produits. Cette étape ne crée aucun stock.', Icons.playlist_add_rounded),
    ('2. Réapprovisionner', 'Utilisez Approvisionnement pour enregistrer chaque entrée avec son format de carton, son coût, sa quantité et sa date de péremption.', Icons.local_shipping_rounded),
    ('3. Vendre', 'Dans POS Vente, choisissez le produit et le mode de vente. Le total général reste visible avant validation.', Icons.point_of_sale_rounded),
    ('4. Contrôler les lots', 'Le bouton Stock ouvre directement le tableau de bord des lots. Vérifiez les quantités, coûts et dates.', Icons.inventory_2_rounded),
    ('5. Suivre les résultats', 'Ouvrez le Tableau de bord depuis le menu pour consulter chiffre d’affaires, résultat net, alertes et tendance sur sept jours.', Icons.dashboard_rounded),
    ('6. Déclarer une perte', 'Choisissez kilogramme ou carton. Pour un carton, sélectionnez obligatoirement son format exact afin de ne pas mélanger les lots.', Icons.warning_amber_rounded),
    ('7. Imprimer les documents', 'Les écrans Stock, Comptabilité et Rapports proposent une impression directe et un export PDF lisible en noir sur fond blanc.', Icons.print_rounded),
    ('8. Comprendre les conseils', 'ColdRoom analyse les ruptures, péremptions, heures fortes, records, pertes et créances. Les notifications système sont facultatives.', Icons.lightbulb_rounded),
    ('9. Sauvegarder', 'Créez régulièrement une sauvegarde SQLite dans Paramètres, puis conservez-la dans un emplacement sûr. Le fichier contient des données sensibles.', Icons.backup_rounded),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Comment utiliser l’application')),
        body: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _steps.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final step = _steps[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(child: Icon(step.$3)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(step.$1, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                          const SizedBox(height: 6),
                          Text(step.$2, style: const TextStyle(height: 1.45)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );

}
