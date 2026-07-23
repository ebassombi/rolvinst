import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';
import 'notification_service.dart';

class BusinessAdvice {
  const BusinessAdvice({required this.key, required this.title, required this.message, required this.level});
  final String key;
  final String title;
  final String message;
  final AdviceLevel level;
}

enum AdviceLevel { information, success, warning, critical }

class SmartAdviceService {
  SmartAdviceService(this._db);
  final AppDatabase _db;

  int _epoch(DateTime value) => value.millisecondsSinceEpoch ~/ 1000;
  String _dayKey(DateTime value) => '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<List<BusinessAdvice>> evaluate({bool notifySystem = true}) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thirtyDays = today.subtract(const Duration(days: 30));
    final advices = <BusinessAdvice>[];

    final lowRows = await _db.customSelect(
      '''SELECT nom, stock_total_kg, seuil_alerte FROM produits
         WHERE nom NOT LIKE '[ARCHIVÉ]%'
           AND stock_total_kg <= seuil_alerte
           AND EXISTS (SELECT 1 FROM lots_stock l WHERE l.produit_id = produits.id)
         ORDER BY stock_total_kg ASC LIMIT 5''',
      readsFrom: {_db.produits},
    ).get();
    if (lowRows.isNotEmpty) {
      final names = lowRows.map((row) => row.read<String>('nom')).join(', ');
      final exhausted = lowRows.where((row) => row.read<double>('stock_total_kg') <= .001).length;
      advices.add(BusinessAdvice(
        key: 'low-stock',
        title: exhausted > 0 ? 'Produit épuisé' : 'Stock à surveiller',
        message: exhausted > 0 ? '$exhausted produit(s) sont épuisé(s). À réapprovisionner : $names.' : 'Les produits suivants sont sous leur seuil : $names.',
        level: exhausted > 0 ? AdviceLevel.critical : AdviceLevel.warning,
      ));
    }

    final expiryLimit = now.add(const Duration(days: 3));
    final expiryRows = await _db.customSelect(
      '''SELECT p.nom, l.reference, l.date_peremption
         FROM lots_stock l
         JOIN produits p ON p.id = l.produit_id
         WHERE l.statut = 'actif'
           AND l.quantite_restante > 0
           AND l.date_peremption IS NOT NULL
           AND l.date_peremption <= ?
         ORDER BY l.date_peremption ASC LIMIT 5''',
      variables: [Variable(_epoch(expiryLimit))],
      readsFrom: {_db.lotsStock, _db.produits},
    ).get();
    if (expiryRows.isNotEmpty) {
      final expired = expiryRows.where((row) => row.read<int>('date_peremption') < _epoch(today)).length;
      final names = expiryRows.map((row) => '${row.read<String>('nom')} (${row.read<String>('reference')})').join(', ');
      advices.add(BusinessAdvice(
        key: expired > 0 ? 'expired-lots' : 'expiry-soon',
        title: expired > 0 ? 'Lot périmé à isoler' : 'Péremption proche',
        message: expired > 0
            ? '$expired lot(s) sont déjà périmé(s). Isolez-les immédiatement : $names.'
            : 'Des lots arrivent à péremption dans les 3 prochains jours. Priorisez la rotation FEFO : $names.',
        level: expired > 0 ? AdviceLevel.critical : AdviceLevel.warning,
      ));
    }

    final peak = await _db.customSelect(
      '''SELECT CAST(strftime('%H', date, 'unixepoch', 'localtime') AS INTEGER) heure,
                COUNT(*) transactions, COALESCE(SUM(total), 0.0) ca
         FROM factures
         WHERE statut IN ('payee','credit') AND date >= ?
         GROUP BY heure ORDER BY ca DESC LIMIT 1''',
      variables: [Variable(_epoch(thirtyDays))],
      readsFrom: {_db.factures},
    ).getSingleOrNull();
    if (peak != null && peak.read<int>('transactions') >= 3) {
      final hour = peak.read<int>('heure');
      if (now.hour == hour) {
        advices.add(BusinessAdvice(
          key: 'peak-hour-$hour',
          title: 'Moment décisif',
          message: 'Vous êtes dans votre plage de vente la plus active (${hour.toString().padLeft(2, '0')}h–${(hour + 1).toString().padLeft(2, '0')}h). Priorisez la disponibilité des produits et la rapidité du service.',
          level: AdviceLevel.information,
        ));
      }
    }

    final todayRow = await _db.customSelect(
      "SELECT COALESCE(SUM(total), 0.0) today_ca FROM factures WHERE statut IN ('payee','credit') AND date >= ?",
      variables: [Variable(_epoch(today))],
      readsFrom: {_db.factures},
    ).getSingle();
    final recordRow = await _db.customSelect(
      '''SELECT COALESCE(MAX(day_ca), 0.0) previous_record FROM (
           SELECT SUM(total) day_ca FROM factures
           WHERE statut IN ('payee','credit') AND date < ?
           GROUP BY strftime('%Y-%m-%d', date, 'unixepoch', 'localtime')
         )''',
      variables: [Variable(_epoch(today))],
      readsFrom: {_db.factures},
    ).getSingle();
    final todayCa = todayRow.read<double>('today_ca');
    final previousRecord = recordRow.read<double>('previous_record');
    if (todayCa > 0 && previousRecord > 0 && todayCa > previousRecord) {
      advices.add(BusinessAdvice(
        key: 'sales-record',
        title: 'Nouveau record de vente',
        message: 'Le chiffre d’affaires du jour dépasse votre meilleur résultat précédent. Félicitations, maintenez la qualité du service.',
        level: AdviceLevel.success,
      ));
    }

    final lossRow = await _db.customSelect(
      '''SELECT
          COALESCE((SELECT SUM(total) FROM factures WHERE statut IN ('payee','credit') AND date >= ?), 0.0) ventes,
          COALESCE((SELECT SUM(valeur) FROM pertes WHERE statut != 'annulee' AND date >= ?), 0.0) pertes''',
      variables: [Variable(_epoch(thirtyDays)), Variable(_epoch(thirtyDays))],
      readsFrom: {_db.factures, _db.pertes},
    ).getSingle();
    final sales = lossRow.read<double>('ventes');
    final losses = lossRow.read<double>('pertes');
    if (sales > 0 && losses / sales >= .03) {
      advices.add(const BusinessAdvice(
        key: 'loss-rate',
        title: 'Taux de perte élevé',
        message: 'Les pertes des 30 derniers jours dépassent 3 % des ventes. Vérifiez la rotation FEFO, la chaîne du froid et les causes récurrentes.',
        level: AdviceLevel.warning,
      ));
    }

    final creditRow = await _db.customSelect(
      '''SELECT COALESCE(SUM(total - paye), 0.0) reste,
                MIN(date) plus_ancienne
         FROM factures
         WHERE statut = 'credit' AND total - paye > 0.01''',
      readsFrom: {_db.factures},
    ).getSingle();
    final outstanding = creditRow.read<double>('reste');
    final oldestEpoch = (creditRow.data['plus_ancienne'] as num?)?.toInt();
    if (outstanding > 0 && oldestEpoch != null) {
      final oldest = DateTime.fromMillisecondsSinceEpoch(oldestEpoch * 1000);
      if (oldest.isBefore(today.subtract(const Duration(days: 7)))) {
        advices.add(BusinessAdvice(
          key: 'old-credit',
          title: 'Créances à relancer',
          message: 'Des ventes à crédit de plus de 7 jours restent impayées. Montant total à recouvrer : ${outstanding.toStringAsFixed(0)}.',
          level: AdviceLevel.warning,
        ));
      }
    }

    if (notifySystem) await _notifyOncePerDay(advices, now);
    return advices;
  }

  Future<void> _notifyOncePerDay(List<BusinessAdvice> advices, DateTime now) async {
    if (!await NotificationService.permissionGranted()) return;
    final preferences = await SharedPreferences.getInstance();
    final day = _dayKey(now);
    for (final advice in advices) {
      final key = 'system_advice_${advice.key}';
      if (preferences.getString(key) == day) continue;
      await NotificationService.show(advice.key.hashCode, advice.title, advice.message);
      await preferences.setString(key, day);
    }
  }

  Future<bool> shouldShowInApp(BusinessAdvice advice) async {
    final preferences = await SharedPreferences.getInstance();
    final key = 'in_app_advice_${advice.key}';
    final day = _dayKey(DateTime.now());
    if (preferences.getString(key) == day) return false;
    await preferences.setString(key, day);
    return true;
  }
}

final smartAdviceProvider = Provider<SmartAdviceService>(
  (ref) => SmartAdviceService(ref.watch(databaseProvider)),
);
