import 'package:coldroom_erp_pro/core/services/cump_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CUMP - approvisionnement (section 22)', () {
    test('100kg à 1000 F/kg + 50kg à 1200 F/kg => CUMP = 1066.666...', () {
      final r = CumpService.recalculerCump(
        quantiteAvantKg: 100,
        cumpAvant: 1000,
        quantiteEntreeKg: 50,
        coutReelUnitaireEntree: 1200,
      );
      expect(r.quantiteApres, 150);
      expect(r.valeurApres, 160000); // 100 000 + 60 000
      expect(r.nouveauCump, closeTo(1066.6667, 0.001));
    });

    test('rejette une quantité entrée négative', () {
      expect(
        () => CumpService.recalculerCump(
          quantiteAvantKg: 10,
          cumpAvant: 500,
          quantiteEntreeKg: -1,
          coutReelUnitaireEntree: 500,
        ),
        throwsArgumentError,
      );
    });

    test('premier achat (stock initial nul) => CUMP = coût de l\'entrée', () {
      final r = CumpService.recalculerCump(
        quantiteAvantKg: 0,
        cumpAvant: 0,
        quantiteEntreeKg: 20,
        coutReelUnitaireEntree: 900,
      );
      expect(r.nouveauCump, 900);
    });
  });

  group('CoutReelEntree (section 4.2)', () {
    test('inclut transport, manutention, chargement, déchargement, frais, remise', () {
      final c = CoutReelEntree(
        prixAchat: 100000,
        transport: 5000,
        manutention: 2000,
        chargement: 1000,
        dechargement: 1000,
        fraisAnnexes: 500,
        remiseFournisseur: 2500,
      );
      // 100000+5000+2000+1000+1000+500-2500 = 107000
      expect(c.coutTotal, 107000);
      expect(c.coutUnitaire(100), 1070);
    });
  });

  group('Quantité réelle depuis les lots (section 4.2 / 18)', () {
    test('additionne kg vrac + cartons restants * format, par lot', () {
      final lots = [
        (kgVracRestant: 5.0, nbCartonsRestant: 3.0, formatPackKg: 10.0), // 35
        (kgVracRestant: 0.0, nbCartonsRestant: 2.0, formatPackKg: 15.0), // 30
      ];
      expect(CumpService.quantiteTotaleDepuisLots(lots), 65);
    });
  });

  group('Vente au kilogramme (section 22)', () {
    test('10 kg vendus à 1500 F/kg', () {
      final ligne = LigneVenteValorisee(
        quantiteCommerciale: 10,
        uniteCommerciale: 'kg',
        formatPackKg: 1,
        quantiteStockKg: 10,
        prixVenteUnitaireCommercial: 1500,
        cumpUnitaireKg: 1000,
      );
      expect(ligne.chiffreAffairesNetHt, 15000);
      expect(ligne.coutTotalSortie, 10000);
      expect(ligne.margeBrute, 5000);
    });
  });

  group('Vente en carton (section 5 / 22)', () {
    test('1 carton de 10kg vendu 13000F avec CUMP=1000F/kg => marge=3000F', () {
      final ligne = LigneVenteValorisee(
        quantiteCommerciale: 1,
        uniteCommerciale: 'carton',
        formatPackKg: 10,
        quantiteStockKg: 10,
        prixVenteUnitaireCommercial: 13000,
        cumpUnitaireKg: 1000,
      );
      expect(ligne.coutTotalSortie, 10000);
      expect(ligne.margeBrute, 3000);

      // La formule interdite (prixCarton - coutParKg) * nbCartons donnerait
      // (13000 - 1000) * 1 = 12000, ce qui est faux : on vérifie qu'on ne
      // retombe jamais dessus.
      final margeInterdite = (13000 - 1000) * 1;
      expect(ligne.margeBrute, isNot(margeInterdite));
    });

    test('mélange de cartons 10kg et 15kg : le coût de sortie suit toujours les kg réels', () {
      final carton10 = LigneVenteValorisee(
        quantiteCommerciale: 1,
        uniteCommerciale: 'carton',
        formatPackKg: 10,
        quantiteStockKg: 10,
        prixVenteUnitaireCommercial: 13000,
        cumpUnitaireKg: 1000,
      );
      final carton15 = LigneVenteValorisee(
        quantiteCommerciale: 1,
        uniteCommerciale: 'carton',
        formatPackKg: 15,
        quantiteStockKg: 15,
        prixVenteUnitaireCommercial: 19000,
        cumpUnitaireKg: 1000,
      );
      expect(carton10.coutTotalSortie, 10000);
      expect(carton15.coutTotalSortie, 15000);
    });
  });

  group('Remise et TVA (section 8)', () {
    test('la remise réduit le CA net mais jamais le coût de sortie', () {
      final ligne = LigneVenteValorisee(
        quantiteCommerciale: 10,
        uniteCommerciale: 'kg',
        formatPackKg: 1,
        quantiteStockKg: 10,
        prixVenteUnitaireCommercial: 1500,
        cumpUnitaireKg: 1000,
        remiseLigne: 1000,
        tauxTva: 0.18,
      );
      expect(ligne.chiffreAffairesBrutHt, 15000);
      expect(ligne.chiffreAffairesNetHt, 14000);
      expect(ligne.coutTotalSortie, 10000); // inchangé par la remise
      expect(ligne.margeBrute, 4000);
      expect(ligne.montantTva, closeTo(2520, 0.001));
      expect(ligne.totalTtc, closeTo(16520, 0.001));
    });
  });

  group('Perte valorisée (section 9 / 22)', () {
    test('0.5 kg perdu avec CUMP 1000 F/kg => valeur = 500 F', () {
      expect(CumpService.valeurPerte(quantitePerdueKg: 0.5, cumpMoment: 1000), 500);
    });

    test('rejette une quantité perdue négative', () {
      expect(
        () => CumpService.valeurPerte(quantitePerdueKg: -1, cumpMoment: 1000),
        throwsArgumentError,
      );
    });
  });

  group('Résultat net (section 7 / 22)', () {
    test('CA=15000, CRMV=10000, Perte=500, Dépense=200 => Résultat net=4300', () {
      final r = CumpService.resultatPeriode(
        caHt: 15000,
        tvaCollectee: 0,
        caTtc: 15000,
        crmv: 10000,
        pertesValorisees: 500,
        depensesExploitation: 200,
      );
      expect(r.margeBrute, 5000);
      expect(r.resultatNet, 4300);
    });

    test('les achats de la période ne sont jamais déduits une deuxième fois', () {
      // Un achat de marchandises n'apparaît pas dans resultatPeriode : il
      // n'est représenté qu'à travers le CRMV constaté au moment des ventes.
      final r = CumpService.resultatPeriode(
        caHt: 15000,
        tvaCollectee: 0,
        caTtc: 15000,
        crmv: 10000,
        pertesValorisees: 0,
        depensesExploitation: 0,
      );
      expect(r.resultatNet, 5000);
    });
  });

  group('Valeur du stock (section 7)', () {
    test('quantité restante x CUMP actuel', () {
      expect(CumpService.valeurStock(quantiteRestanteKg: 40, cumpActuel: 1066.6667), closeTo(42666.67, 0.1));
    });
  });
}
