import 'package:coldroom_erp_pro/core/services/ai_agent_service.dart';
import 'package:coldroom_erp_pro/data/database/database.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_db.dart';

void main() {
  late AppDatabase db;
  late AiAgentService ai;

  setUp(() {
    db = createTestDb();
    ai = AiAgentService(db);
  });

  tearDown(() => db.close());

  test('bénéfice négatif contient ALERTE', () async {
    await db.into(db.depenses).insert(
          DepensesCompanion(
            libelle: const Value('Charge exceptionnelle'),
            montant: const Value(1000),
            date: Value(DateTime.now()),
          ),
        );

    final conseils = await ai.conseilsOffline();

    expect(conseils.join(' '), contains('ALERTE'));
  });

  test('marge faible contient faible', () async {
    await db.into(db.factures).insert(
          FacturesCompanion(
            numero: const Value('F1'),
            total: const Value(1000),
            date: Value(DateTime.now()),
          ),
        );
    await db.into(db.bonsAchat).insert(
          BonsAchatCompanion(
            numero: const Value('A1'),
            total: const Value(950),
            date: Value(DateTime.now()),
          ),
        );

    final conseils = await ai.conseilsOffline();

    expect(conseils.join(' ').toLowerCase(), contains('faible'));
  });

  test('produits périmés mentionne périmé', () async {
    await db.into(db.produits).insert(
          ProduitsCompanion(
            code: const Value('P'),
            nom: const Value('P'),
            datePeremption: Value(
              DateTime.now().subtract(const Duration(days: 1)),
            ),
          ),
        );

    final conseils = await ai.conseilsOffline();

    expect(conseils.join(' ').toLowerCase(), contains('périm'));
  });

  test('Ollama autorise le LAN en HTTP et exige HTTPS à distance', () {
    expect(
      AiAgentService.adresseOllamaAutorisee('http://192.168.1.10:11434'),
      isTrue,
    );
    expect(
      AiAgentService.adresseOllamaAutorisee('http://8.8.8.8:11434'),
      isFalse,
    );
    expect(
      AiAgentService.adresseOllamaAutorisee('https://ollama.example.com'),
      isTrue,
    );
  });

  test('demander sans clé reste hors ligne', () async {
    expect(await ai.demander('test'), contains('Mode hors-ligne'));
  });
}
