import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';

/// Gestion des clôtures comptables mensuelles.
class ClotureRepository {
  final AppDatabase _db;
  ClotureRepository(this._db);

  Stream<List<CloturesMensuelle>> watchClotures() =>
      (_db.select(_db.cloturesMensuelles)..orderBy([(t) => OrderingTerm.desc(t.dateCloture)])).watch();

  Future<CloturesMensuelle?> findCloture(int mois, int annee) =>
      (_db.select(_db.cloturesMensuelles)..where((t) => t.mois.equals(mois) & t.annee.equals(annee)))
          .getSingleOrNull();

  /// Vérifie que la période n'est pas verrouillée avant une opération.
  Future<void> verifierPeriodeOuverte(DateTime date) async {
    final cloture = await findCloture(date.month, date.year);
    if (cloture != null) {
      throw AppException(
        'periode.verrouille',
        'La période ${date.month}/${date.year} est clôturée. Aucune modification n\'est autorisée.',
      );
    }
  }

  /// Calcule les KPI du mois et crée une clôture immuable.
  Future<void> cloturerMois({
    required int mois,
    required int annee,
    String utilisateur = 'system',
  }) async {
    await _db.transaction(() async {
      final existing = await findCloture(mois, annee);
      if (existing != null) {
        throw AppException('cloture.deja_existante', 'Le mois $mois/$annee est déjà clôturé.');
      }

      final periodeDebut = '${annee.toString().padLeft(4, '0')}-${mois.toString().padLeft(2, '0')}-01';
      final periodeFin = '${annee.toString().padLeft(4, '0')}-${mois.toString().padLeft(2, '0')}-31';
      final stats = await _db.customSelect(
        '''SELECT
          COALESCE(SUM(chiffre_affaires), 0) AS ca,
          COALESCE(SUM(benefice_facture), 0) AS bf,
          COALESCE(SUM(benefice_encaisse), 0) AS be,
          COALESCE(SUM(achats), 0) AS achats,
          COALESCE(SUM(pertes), 0) AS pertes,
          COALESCE(SUM(depenses), 0) AS depenses,
          COALESCE(SUM(factures_count), 0) AS nb_factures
        FROM stats_journalieres
        WHERE periode BETWEEN ? AND ?''',
        variables: [Variable(periodeDebut), Variable(periodeFin)],
        readsFrom: {_db.statsJournalieres},
      ).getSingle();

      final stockVal = await _db.customSelect(
        'SELECT COALESCE(SUM(quantite_restante * prix_unitaire), 0) AS val FROM lots_stock WHERE quantite_restante > 0',
        readsFrom: {_db.lotsStock},
      ).getSingle();

      final ca = stats.read<double>('ca');
      final bf = stats.read<double>('bf');
      final achats = stats.read<double>('achats');
      final pertes = stats.read<double>('pertes');
      final depenses = stats.read<double>('depenses');
      final beneficeNet = bf - depenses - pertes;
      final snapshotJson =
          '{"ca":$ca,"benefice_brut":$bf,"benefice_net":$beneficeNet,'
          '"achats":$achats,"pertes":$pertes,"depenses":$depenses,'
          '"stock_valorise":${stockVal.read<double>('val')},'
          '"nb_factures":${stats.read<int>('nb_factures')},'
          '"benefice_encaisse":${stats.read<double>('be')},'
          '"utilisateur":"$utilisateur"}';

      await _db.into(_db.cloturesMensuelles).insert(CloturesMensuellesCompanion(
            mois: Value(mois),
            annee: Value(annee),
            snapshotJson: Value(snapshotJson),
          ));

      await _db.into(_db.journalActions).insert(JournalActionsCompanion(
            module: const Value('comptabilite'),
            action: const Value('cloture_mois'),
            detailsJson: Value('{"mois":$mois,"annee":$annee,"utilisateur":"$utilisateur"}'),
          ));
    });
  }
}

final clotureRepositoryProvider = Provider<ClotureRepository>(
  (ref) => ClotureRepository(ref.watch(databaseProvider)),
);
