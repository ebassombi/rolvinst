import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/rapport_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late AchatRepository achats;
  late FactureRepository factures;
  late RapportRepository rapports;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    achats = AchatRepository(db, produits);
    factures = FactureRepository(db, produits);
    rapports = RapportRepository(db);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
  });

  tearDown(() => db.close());

  test('le journal de caisse ne contient que les transactions du jour demandé', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    await factures.creerFacture(clientNom: 'Client A', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);

    final lignes = await rapports.watchJournalCaisse(DateTime.now()).first;
    expect(lignes.length, 1);
    expect(lignes.first.produitNom, 'Poisson');
    expect(lignes.first.totalHt, 7500);
    expect(lignes.first.resteDu, 0);

    final hier = DateTime.now().subtract(const Duration(days: 2));
    final lignesHier = await rapports.watchJournalCaisse(hier).first;
    expect(lignesHier, isEmpty);
  });

  test('une vente à crédit apparaît avec un reste dû dans le journal', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    final clientId = await db.into(db.clients).insert(
      const ClientsCompanion(nom: Value('Client B')),
    );
    await factures.creerFacture(
      clientId: clientId,
      clientNom: 'Client B',
      credit: true,
      lignes: [
        LigneFactureInput(
          produitId: produitId,
          produitNom: 'Poisson',
          quantite: 5,
          prixUnitaire: 1500,
          palier: 'detail',
        ),
      ],
    );

    final lignes = await rapports.watchJournalCaisse(DateTime.now()).first;
    final pied = rapports.piedDePageJournal(lignes);
    expect(lignes.first.statut, 'credit');
    expect(lignes.first.montantEncaisse, 0);
    expect(lignes.first.resteDu, 7500);
    expect(pied.ventesCredit, 7500);
    expect(pied.creancesCreees, 7500);
    expect(pied.totalEncaisse, 0);
  });

  test('stock d\'ouverture du jour = stock actuel moins les mouvements du jour (reconstruit, jamais recopié)', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);

    final lignes = await rapports.rapportStockPertesJour(DateTime.now());
    final ligne = lignes.singleWhere((l) => l.produitId == produitId);
    // Stock actuel = 15kg (20 achetés - 5 vendus). Le jour même a vu +20
    // d'entrée et -5 de vente : le stock d'ouverture du jour doit donc être
    // nul, PAS recopié du stock actuel (15kg), et le théorique final = 15kg.
    expect(ligne.stockOuverture, closeTo(0, 0.001));
    expect(ligne.entrees, 20);
    expect(ligne.ventesKg, 5);
    expect(ligne.stockTheoriqueFinal, closeTo(15, 0.001));
  });
}
