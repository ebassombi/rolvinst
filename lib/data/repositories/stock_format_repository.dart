import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';

/// Gestion des stocks par format logistique (carton 10 kg, 15 kg, vrac).
@Deprecated('Les compartiments de stock vivent désormais sur LotsStock par lot; conserver uniquement pour compatibilité.')
class StockFormatRepository {
  final AppDatabase _db;
  StockFormatRepository(this._db);

  Stream<List<StockFormat>> watchFormats(int produitId) =>
      (_db.select(_db.stockFormats)..where((t) => t.produitId.equals(produitId))).watch();

  Future<StockFormat?> findFormat(int produitId, double formatKg) =>
      (_db.select(_db.stockFormats)
            ..where((t) => t.produitId.equals(produitId) & t.formatKg.equals(formatKg)))
          .getSingleOrNull();

  /// Enregistre une entrée de cartons lors d'un achat.
  Future<void> entreeCartons({
    required int produitId,
    required double formatKg,
    required double nbCartons,
    required double prixAchat,
    required double prixVente,
  }) async {
    final existing = await findFormat(produitId, formatKg);
    if (existing == null) {
      await _db.into(_db.stockFormats).insert(StockFormatsCompanion(
            produitId: Value(produitId),
            formatKg: Value(formatKg),
            nbCartons: Value(nbCartons),
            poidsTotal: Value(formatKg * nbCartons),
            prixAchat: Value(prixAchat),
            prixVente: Value(prixVente),
          ));
    } else {
      await (_db.update(_db.stockFormats)..where((t) => t.id.equals(existing.id))).write(
        StockFormatsCompanion(
          nbCartons: Value(existing.nbCartons + nbCartons),
          poidsTotal: Value(existing.poidsTotal + formatKg * nbCartons),
          prixAchat: Value(prixAchat),
          prixVente: Value(prixVente),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }

  /// Décrémente lors d'une vente en gros (cartons entiers).
  Future<void> sortieCartons({
    required int produitId,
    required double formatKg,
    required double nbCartons,
  }) async {
    final existing = await findFormat(produitId, formatKg);
    if (existing == null || existing.nbCartons < nbCartons - 0.001) {
      throw AppException(
        'format.insuffisant',
        'Stock format ${formatKg}kg insuffisant : disponible ${existing?.nbCartons ?? 0} carton(s), demandé $nbCartons',
      );
    }
    await (_db.update(_db.stockFormats)..where((t) => t.id.equals(existing.id))).write(
      StockFormatsCompanion(
        nbCartons: Value(existing.nbCartons - nbCartons),
        poidsTotal: Value(existing.poidsTotal - formatKg * nbCartons),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Ouvre des cartons gros → ajoute le poids en stock détail (format 0 = vrac).
  Future<void> transfererVersDetail({
    required int produitId,
    required double formatKg,
    required double nbCartons,
    double pertesDecoupeKg = 0,
    double coutUnitaireHistorique = 0,
    String? referenceDocument,
  }) async {
    await _db.transaction(() async {
      await sortieCartons(produitId: produitId, formatKg: formatKg, nbCartons: nbCartons);

      final poidsNet = formatKg * nbCartons - pertesDecoupeKg;
      final vrac = await findFormat(produitId, 0);
      if (vrac == null) {
        await _db.into(_db.stockFormats).insert(StockFormatsCompanion(
              produitId: Value(produitId),
              formatKg: const Value(0),
              nbCartons: const Value(0),
              poidsTotal: Value(poidsNet),
            ));
      } else {
        await (_db.update(_db.stockFormats)..where((t) => t.id.equals(vrac.id))).write(
          StockFormatsCompanion(
            poidsTotal: Value(vrac.poidsTotal + poidsNet),
            updatedAt: Value(DateTime.now()),
          ),
        );
      }

      await _db.into(_db.transfertsDetail).insert(TransfertsDetailCompanion(
            produitId: Value(produitId),
            formatSourceKg: Value(formatKg),
            nbCartons: Value(nbCartons),
            quantiteDetailKg: Value(poidsNet),
            coutUnitaireHistorique: Value(coutUnitaireHistorique),
            coutTotalHistorique: Value(coutUnitaireHistorique * poidsNet),
            referenceDocument: Value(referenceDocument),
          ));
    });
  }
}

final stockFormatRepositoryProvider = Provider<StockFormatRepository>(
  (ref) => StockFormatRepository(ref.watch(databaseProvider)),
);
