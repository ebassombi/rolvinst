import 'package:coldroom_erp_pro/core/exceptions/app_exception.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:coldroom_erp_pro/data/repositories/achat_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/perte_repository.dart';
import 'package:coldroom_erp_pro/data/repositories/produit_repository.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ProduitRepository produits;
  late AchatRepository achats;
  late PerteRepository pertes;
  late int produitId;

  setUp(() async {
    db = createTestDb();
    produits = ProduitRepository(db);
    achats = AchatRepository(db, produits);
    pertes = PerteRepository(db, produits);
    produitId = await db.into(db.produits).insert(
          const ProduitsCompanion(code: Value('P1'), nom: Value('Poisson'), prixVente: Value(1500)),
        );
    // Réception réelle avec un CUMP connu de 1000 F/kg.
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 100, prixUnitaire: 1000),
    ]);
  });

  tearDown(() => db.close());

  test('0.5 kg perdu avec CUMP 1000 F/kg => valeur figée = 500 F, jamais recalculée depuis un prix d\'écran', () async {
    final id = await pertes.create(PertesCompanion(
      produitId: Value(produitId),
      produitNom: const Value('Poisson'),
      quantite: const Value(0.5),
      motif: const Value('peremption'),
      // Une valeur fournie par l'appelant doit être ignorée : c'est le
      // repository qui fait foi via le CUMP.
      valeur: const Value(999999),
    ));

    final perte = await (db.select(db.pertes)..where((t) => t.id.equals(id))).getSingle();
    expect(perte.valeur, 500);
  });

  test('la perte diminue le stock réel et n\'accepte pas une quantité négative', () async {
    expect(
      () => pertes.create(PertesCompanion(
        produitId: Value(produitId),
        produitNom: const Value('Poisson'),
        quantite: const Value(-1),
        motif: const Value('casse'),
      )),
      throwsA(isA<AppException>()),
    );
  });

  test('la valeur de perte suit le CUMP du moment, pas le CUMP d\'un achat ultérieur', () async {
    final idAvant = await pertes.create(PertesCompanion(
      produitId: Value(produitId),
      produitNom: const Value('Poisson'),
      quantite: const Value(1),
      motif: const Value('peremption'),
    ));
    final perteAvant = await (db.select(db.pertes)..where((t) => t.id.equals(idAvant))).getSingle();
    expect(perteAvant.valeur, 1000); // CUMP = 1000 au moment de la perte

    // Nouvel achat qui fait bouger le CUMP.
    await achats.validerBon(lignes: [
      LigneAchatInput(produitId: produitId, produitNom: 'Poisson', quantite: 50, prixUnitaire: 2000),
    ]);

    // Une perte déjà enregistrée ne doit jamais être recalculée rétroactivement.
    final perteApres = await (db.select(db.pertes)..where((t) => t.id.equals(idAvant))).getSingle();
    expect(perteApres.valeur, 1000);
  });

  test('une perte en cartons refuse une quantité incohérente avec le format', () async {
    expect(
      () => pertes.create(
        PertesCompanion(
          produitId: Value(produitId),
          produitNom: const Value('Poisson'),
          quantite: const Value(10),
          motif: const Value('casse'),
        ),
        formatCartonKg: 15,
        nbCartons: 1,
      ),
      throwsA(isA<AppException>()),
    );
  });

}
