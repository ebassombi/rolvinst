import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database_maintenance_service.dart';
import 'enterprise_cache_service.dart';
import 'smart_advice_service.dart';
import '../../data/repositories/stats_repository.dart';

/// Orchestre les tâches légères en arrière-plan sans bloquer le premier écran.
class EnterpriseLifecycleService {
  final DatabaseMaintenanceService _maintenance;
  final StatsRepository _stats;
  final SmartAdviceService _advice;
  Timer? _checkpointTimer;
  Timer? _adviceTimer;

  EnterpriseLifecycleService(this._maintenance, this._stats, this._advice);

  void demarrer() {
    _lancerEnArrierePlan(
      _stats.assurerInitialisees(),
      operation: 'initialisation des statistiques',
    );
    _checkpointTimer ??= Timer.periodic(
      const Duration(minutes: 15),
      (_) => _lancerEnArrierePlan(
        _maintenance.checkpointIntelligent(),
        operation: 'checkpoint WAL',
      ),
    );
    _lancerEnArrierePlan(
      _advice.evaluate(),
      operation: 'analyse des conseils métier',
    );
    _adviceTimer ??= Timer.periodic(
      const Duration(minutes: 15),
      (_) => _lancerEnArrierePlan(
        _advice.evaluate(),
        operation: 'analyse périodique des conseils métier',
      ),
    );
  }

  void _lancerEnArrierePlan<T>(Future<T> future, {required String operation}) {
    unawaited(() async {
      try {
        await future;
      } catch (error, stackTrace) {
        developer.log(
          'Échec de $operation',
          name: 'coldroom.enterprise',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }());
  }

  void fermer() {
    _checkpointTimer?.cancel();
    _adviceTimer?.cancel();
  }
}

final enterpriseLifecycleProvider = Provider<EnterpriseLifecycleService>((ref) {
  ref.watch(enterpriseCacheProvider);
  final service = EnterpriseLifecycleService(
    ref.watch(databaseMaintenanceProvider),
    ref.watch(statsRepositoryProvider),
    ref.watch(smartAdviceProvider),
  );
  service.demarrer();
  ref.onDispose(service.fermer);
  return service;
});
