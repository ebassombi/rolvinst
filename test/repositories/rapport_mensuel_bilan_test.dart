import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/depense_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/facture_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/financial_accounts_repository.dart';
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
  late DepenseRepository depenses;
  late RapportRepository rapports;
  late FinancialAccountsRepository comptes;
  late int produitId;
  final maintenant = DateTime.now();

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    achats = AchatRepository(db, produits);
    factures = FactureRepository(db, produits);
    depenses = DepenseRepository(db);
    rapports = RapportRepository(db);
    comptes = FinancialAccountsRepository(db);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
  });

  tearDown(() => db.close());

  test('compte de résultat mensuel : CA, CRMV, marge, dépenses et résultat net cohérents', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);
    await depenses.create(const DepensesCompanion(libelle: Value('Sacs plastique'), montant: Value(200)));

    final r = await rapports.compteResultatMensuel(maintenant.year, maintenant.month);
    expect(r.caBrut, 7500);
    expect(r.caHtNet, 7500);
    expect(r.crmv, 5000);
    expect(r.margeBrute, 2500);
    expect(r.depensesExploitation, 200);
    expect(r.resultatNet, 2300);
    expect(r.achatsPeriode, 20000);
    expect(r.valeurStockFinal, 15000); // 15kg restants x 1000F/kg
    expect(r.creancesClients, 0);
    expect(r.dettesFournisseurs, 0);
    expect(r.totalEncaisse, 7500);
    expect(r.totalDecaisse, 20200);
  });

  test('une vente à crédit non soldée crée une créance dans le mois', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    final clientId = await db.into(db.clients).insert(
      const ClientsCompanion(nom: Value('Client à crédit')),
    );
    await factures.creerFacture(
      clientId: clientId,
      clientNom: 'Client à crédit',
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

    final r = await rapports.compteResultatMensuel(maintenant.year, maintenant.month);
    expect(r.creancesClients, 7500);
    expect(r.totalEncaisse, 0);
  });

  test('le bilan annuel affiche un écart réel plutôt que de forcer l\'équilibre', () async {
    // Aucun compte manuel renseigné : caisse/banque/capital restent à 0,
    // donc le bilan ne peut pas être équilibré si un résultat existe.
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);

    final b = await rapports.bilanAnnuel(maintenant.year);
    // Actif = stock (15000) puisque caisse/banque ne sont pas encore saisis.
    expect(b.totalActif, 15000);
    // Passif = résultat de l'année (2500, aucune dépense/perte ici).
    expect(b.totalPassif, closeTo(2500, 0.01));
    expect(b.equilibre, isFalse);
    expect(b.ecart, closeTo(12500, 0.01));
  });

  test('en renseignant caisse/capital manuellement, le bilan peut s\'équilibrer', () async {
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 20, prixUnitaire: 1000),
    ]);
    await factures.creerFacture(clientNom: 'Client', credit: false, lignes: [
      LigneFactureInput(produitId: produitId, produitNom: 'Poisson', quantite: 5, prixUnitaire: 1500, palier: 'detail'),
    ]);
    await comptes.assurerComptesParDefaut();
    // On simule un capital initial couvrant l'achat, encaissé en caisse.
    await comptes.mettreAJourSolde('caisse', 7500); // vente encaissée
    await comptes.mettreAJourSolde('capital_initial', 20000); // a financé l'achat

    final b = await rapports.bilanAnnuel(maintenant.year);
    // Actif = caisse(7500) + stock(15000) = 22500
    expect(b.totalActif, 22500);
    // Passif = capital(20000) + résultat de l'année(2500) = 22500
    expect(b.totalPassif, closeTo(22500, 0.01));
    expect(b.equilibre, isTrue);
  });
}
