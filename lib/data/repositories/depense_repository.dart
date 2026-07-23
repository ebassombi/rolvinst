import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'stats_repository.dart';

/// Repository des dépenses, y compris les frais imputables à un lot.
class DepenseRepository {
  final AppDatabase _db;
  final StatsRepository _stats;

  DepenseRepository(this._db, [StatsRepository? stats])
      : _stats = stats ?? StatsRepository(_db);

  Future<T> _g<T>(String code, Future<T> Function() run) async {
    try {
      return await run();
    } on AppException {
      rethrow;
    } catch (error) {
      throw AppException(code, 'Erreur dépense', error);
    }
  }

  Stream<List<Depense>> watchAll() =>
      (_db.select(_db.depenses)
            ..orderBy([(table) => OrderingTerm.desc(table.date)]))
          .watch();

  Future<void> _ecriture({
    required int depenseId,
    required String compte,
    required double debit,
    required double credit,
    required String description,
  }) async {
    if (debit <= 0 && credit <= 0) return;
    await _db.into(_db.accountingEntries).insert(
          AccountingEntriesCompanion(
            journal: const Value('ACH'),
            accountCode: Value(compte),
            debit: Value(debit),
            credit: Value(credit),
            sourceType: const Value('depense'),
            sourceId: Value('$depenseId'),
            description: Value(description),
            entryDate: Value(DateTime.now()),
          ),
        );
  }

  Future<void> _posterDepense(
    int depenseId,
    double montant, {
    required bool contrepassation,
  }) async {
    if (montant <= 0) return;
    await _ecriture(
      depenseId: depenseId,
      compte: '600000',
      debit: contrepassation ? 0 : montant,
      credit: contrepassation ? montant : 0,
      description: contrepassation
          ? 'Contrepassation de dépense'
          : 'Constatation de dépense',
    );
    await _ecriture(
      depenseId: depenseId,
      compte: '530000',
      debit: contrepassation ? montant : 0,
      credit: contrepassation ? 0 : montant,
      description: contrepassation
          ? 'Rétablissement de trésorerie'
          : 'Décaissement lié à la dépense',
    );
  }

  Future<void> _recalculerCumpProduit(int produitId) async {
    final lots = await (_db.select(_db.lotsStock)
          ..where((lot) =>
              lot.produitId.equals(produitId) & lot.statut.equals('actif')))
        .get();
    var quantite = 0.0;
    var valeur = 0.0;
    for (final lot in lots) {
      final qte =
          (lot.kgVracRestant ?? 0) +
          (lot.nbCartonsRestant ?? 0) * (lot.formatPackKg ?? 0);
      final cout = lot.coutReelUnitaire ?? lot.prixUnitaire;
      quantite += qte;
      valeur += qte * cout;
    }
    final cump = quantite <= 0 ? 0.0 : valeur / quantite;
    await (_db.update(_db.produits)
          ..where((produit) => produit.id.equals(produitId)))
        .write(
      ProduitsCompanion(
        cumpUnitaire: Value(cump),
        prixAchat: Value(cump),
      ),
    );
  }

  /// Ajoute ou retire une imputation de frais du coût réel d'un lot.
  Future<void> _modifierImputationLot(int lotId, double delta) async {
    if (delta.abs() <= .000001) return;
    final lot = await (_db.select(_db.lotsStock)
          ..where((row) => row.id.equals(lotId)))
        .getSingleOrNull();
    if (lot == null) {
      throw const AppException(
        'depense.lot_absent',
        'Le lot lié à la dépense est introuvable.',
      );
    }
    if (lot.quantiteInitiale <= 0) {
      throw const AppException(
        'depense.lot_invalide',
        'La quantité initiale du lot est invalide.',
      );
    }
    final nouveauxFrais = ((lot.fraisAnnexes ?? 0) + delta)
        .clamp(0.0, double.infinity)
        .toDouble();
    final coutAchatInitial = lot.prixUnitaire * lot.quantiteInitiale;
    final coutReel =
        (coutAchatInitial + nouveauxFrais) / lot.quantiteInitiale;
    await (_db.update(_db.lotsStock)..where((row) => row.id.equals(lotId)))
        .write(
      LotsStockCompanion(
        fraisAnnexes: Value(nouveauxFrais),
        coutReelUnitaire: Value(coutReel),
      ),
    );
    await _recalculerCumpProduit(lot.produitId);
    await _db.into(_db.journalActions).insert(
          JournalActionsCompanion(
            module: const Value('stock'),
            action: Value(delta >= 0
                ? 'depense_lot_imputee'
                : 'depense_lot_contrepassée'),
            entite: const Value('lots_stock'),
            entiteId: Value('$lotId'),
            detailsJson: Value(
              '{"variation":$delta,"fraisAnnexes":$nouveauxFrais,'
              '"coutReelUnitaire":$coutReel}',
            ),
          ),
        );
  }

  Future<int> create(DepensesCompanion companion) =>
      _g('depense.create', () async {
        if (!companion.libelle.present ||
            !companion.montant.present ||
            companion.montant.value <= 0) {
          throw const AppException(
            'depense.donnees_invalides',
            'Le libellé et un montant positif sont requis.',
          );
        }
        final id = await _db.transaction(() async {
          final depenseId = await _db.into(_db.depenses).insert(
                companion.copyWith(statut: const Value('active')),
              );
          if (companion.lotId.present && companion.lotId.value != null) {
            await _modifierImputationLot(
              companion.lotId.value!,
              companion.montant.value,
            );
          }
          await _posterDepense(
            depenseId,
            companion.montant.value,
            contrepassation: false,
          );
          return depenseId;
        });
        await _stats.reparerCoherence();
        return id;
      });

  Future<int> createForLot({
    required int lotId,
    required String libelle,
    required double montant,
    String categorie = 'frais_lot',
  }) =>
      create(
        DepensesCompanion(
          lotId: Value(lotId),
          libelle: Value(libelle),
          categorie: Value(categorie),
          montant: Value(montant),
        ),
      );

  /// Met à jour une dépense en contrepassant d'abord son ancienne imputation.
  Future<void> update(int id, DepensesCompanion companion) =>
      _g('depense.update', () async {
        await _db.transaction(() async {
          final ancienne = await (_db.select(_db.depenses)
                ..where((table) => table.id.equals(id)))
              .getSingleOrNull();
          if (ancienne == null) {
            throw const AppException(
              'depense.absente',
              'Dépense introuvable.',
            );
          }
          if (ancienne.statut == 'annulee') {
            throw const AppException(
              'depense.annulee',
              'Une dépense annulée ne peut plus être modifiée.',
            );
          }

          if (ancienne.lotId != null) {
            await _modifierImputationLot(ancienne.lotId!, -ancienne.montant);
          }
          await _posterDepense(
            id,
            ancienne.montant,
            contrepassation: true,
          );

          await (_db.update(_db.depenses)
                ..where((table) => table.id.equals(id)))
              .write(companion);
          final nouvelle = await (_db.select(_db.depenses)
                ..where((table) => table.id.equals(id)))
              .getSingle();
          if (nouvelle.montant <= 0) {
            throw const AppException(
              'depense.montant_invalide',
              'Le montant doit être strictement positif.',
            );
          }
          if (nouvelle.lotId != null && nouvelle.statut == 'active') {
            await _modifierImputationLot(nouvelle.lotId!, nouvelle.montant);
          }
          if (nouvelle.statut == 'active') {
            await _posterDepense(
              id,
              nouvelle.montant,
              contrepassation: false,
            );
          }
        });
        await _stats.reparerCoherence();
      });

  /// Annule la dépense, son imputation au lot et ses effets comptables.
  Future<void> delete(int id) => _g('depense.delete', () async {
        await _db.transaction(() async {
          final depense = await (_db.select(_db.depenses)
                ..where((table) => table.id.equals(id)))
              .getSingleOrNull();
          if (depense == null) {
            throw const AppException(
              'depense.absente',
              'Dépense introuvable.',
            );
          }
          if (depense.statut == 'annulee') return;
          if (depense.lotId != null) {
            await _modifierImputationLot(depense.lotId!, -depense.montant);
          }
          await _posterDepense(
            id,
            depense.montant,
            contrepassation: true,
          );
          await (_db.update(_db.depenses)
                ..where((table) => table.id.equals(id)))
              .write(
            const DepensesCompanion(statut: Value('annulee')),
          );
        });
        await _stats.reparerCoherence();
      });

  Future<double> total({DateTime? from, DateTime? to}) =>
      _g('depense.total', () async {
        final rows = await (_db.select(_db.depenses)
              ..where((table) => table.statut.equals('active')))
            .get();
        return rows
            .where(
              (depense) =>
                  (from == null || !depense.date.isBefore(from)) &&
                  (to == null || !depense.date.isAfter(to)),
            )
            .fold<double>(0, (sum, depense) => sum + depense.montant);
      });
}

final depenseRepositoryProvider = Provider<DepenseRepository>(
  (ref) => DepenseRepository(
    ref.watch(databaseProvider),
    ref.watch(statsRepositoryProvider),
  ),
);
