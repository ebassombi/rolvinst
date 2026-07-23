import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';

/// Comptes dont le solde ne peut être déduit d'aucune table transactionnelle
/// existante (aucun suivi du mode de paiement des achats/dépenses, aucune
/// notion de capital ou d'emprunt ailleurs dans l'app) : ils sont donc saisis
/// manuellement ici, plutôt que dérivés silencieusement à partir de données
/// insuffisantes (section 16).
const kComptesBilanParDefaut = <(String, String, String)>[
  ('caisse', 'Caisse (espèces)', 'caisse'),
  ('banque', 'Banque', 'banque'),
  ('mobile_money', 'Mobile Money', 'mobile_money'),
  ('capital_initial', 'Capital initial', 'capital'),
  ('apports', 'Apports complémentaires', 'apport'),
  ('emprunts', 'Emprunts', 'emprunt'),
  ('resultats_anterieurs', 'Résultats antérieurs cumulés', 'resultats_anterieurs'),
  ('autres_actifs', 'Autres actifs', 'autre_actif'),
];

class FinancialAccountsRepository {
  final AppDatabase _db;
  FinancialAccountsRepository(this._db);

  Future<T> _g<T>(String code, Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppException(code, 'Erreur comptes financiers', e);
    }
  }

  /// Garantit l'existence des comptes par défaut (idempotent), sans écraser
  /// un solde déjà saisi par l'utilisateur.
  Future<void> assurerComptesParDefaut() => _g('bilan.seed', () async {
        for (final compte in kComptesBilanParDefaut) {
          await _db.into(_db.financialAccounts).insert(
                FinancialAccountsCompanion.insert(code: compte.$1, nom: compte.$2, type: compte.$3),
                mode: InsertMode.insertOrIgnore,
              );
        }
      });

  Stream<List<FinancialAccount>> watchAll() {
    return (_db.select(_db.financialAccounts)..where((t) => t.actif.equals(true))).watch();
  }

  Future<void> mettreAJourSolde(String code, double solde) => _g('bilan.update', () async {
        await (_db.update(_db.financialAccounts)..where((t) => t.code.equals(code)))
            .write(FinancialAccountsCompanion(solde: Value(solde)));
      });

  Future<double> soldeParType(String type) async {
    final rows = await (_db.select(_db.financialAccounts)..where((t) => t.type.equals(type) & t.actif.equals(true))).get();
    return rows.fold<double>(0, (s, r) => s + r.solde);
  }
}

final financialAccountsRepositoryProvider = Provider<FinancialAccountsRepository>(
  (ref) => FinancialAccountsRepository(ref.watch(databaseProvider)),
);
