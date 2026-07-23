import 'package:coldroom_erp_pro/core/services/import_service.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late ImportService service;

  setUp(() {
    db = createTestDb();
    service = ImportService(db);
  });

  tearDown(() => db.close());

  test('importe les tables parentes avant les lignes de facture', () async {
    const json = '''
    {
      "produits": [{"id": 1, "code": "P1", "nom": "Poulet"}],
      "factures": [{"id": 1, "numero": "F1", "total": 2500, "statut": "payee"}],
      "lignesFacture": [{
        "id": 1, "factureId": 1, "produitId": 1,
        "produitNom": "Poulet", "quantite": 1,
        "prixUnitaire": 2500, "prixAchat": 1800, "total": 2500
      }]
    }
    ''';

    final result = await service.importer(json);

    expect(result.compteurs['produits'], 1);
    expect(result.compteurs['factures'], 1);
    expect(result.compteurs['lignes_facture'], 1);
    expect(await db.select(db.lignesFacture).get(), hasLength(1));
  });

  test('vider avant import remplace les données existantes', () async {
    await service.importer(
      '{"produits":[{"id":1,"code":"OLD","nom":"Ancien"}]}',
    );

    await service.importer(
      '{"produits":[{"id":2,"code":"NEW","nom":"Nouveau"}]}',
      viderAvantImport: true,
    );

    final produits = await db.select(db.produits).get();
    expect(produits.single.code, 'NEW');
  });
}
