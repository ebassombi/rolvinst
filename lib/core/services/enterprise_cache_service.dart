import 'dart:async';
import 'dart:developer' as developer;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';

/// Cache en lecture seule avec invalidation pilotée par les flux Drift.
class EnterpriseCacheService {
  final AppDatabase _db;
  StreamSubscription<List<Produit>>? _produitsSubscription;
  StreamSubscription<List<Fournisseur>>? _fournisseursSubscription;
  StreamSubscription<List<Parametre>>? _parametresSubscription;
  final List<StreamSubscription<dynamic>> _moduleSubscriptions = [];

  List<Produit> _produits = const [];
  List<Fournisseur> _fournisseurs = const [];
  Map<String, String> _parametres = const {};
  Map<int, Produit> _produitsParId = const {};
  final Map<String, Object> _modules = <String, Object>{};

  EnterpriseCacheService(this._db);

  List<Produit> get produits => List.unmodifiable(_produits);
  List<Fournisseur> get fournisseurs => List.unmodifiable(_fournisseurs);
  Map<String, String> get parametres => Map.unmodifiable(_parametres);
  Produit? produit(int id) => _produitsParId[id];
  T? module<T extends Object>(String key) => _modules[key] as T?;

  Future<void> demarrer() async {
    await fermer();
    _produitsSubscription = (_db.select(_db.produits)
          ..orderBy([(row) => OrderingTerm.asc(row.nom)]))
        .watch()
        .listen((rows) {
      _produits = List.unmodifiable(rows);
      _produitsParId = Map.unmodifiable({for (final row in rows) row.id: row});
    });
    _fournisseursSubscription = _db.select(_db.fournisseurs).watch().listen(
          (rows) => _fournisseurs = List.unmodifiable(rows),
        );
    _parametresSubscription = _db.select(_db.parametres).watch().listen(
          (rows) => _parametres = Map.unmodifiable({for (final row in rows) row.cle: row.valeur}),
        );
    _watchModule('clients', _db.select(_db.clients).watch());
    _watchModule('factures', _db.select(_db.factures).watch());
    _watchModule('lots', _db.select(_db.lotsStock).watch());
    _watchModule('depenses', _db.select(_db.depenses).watch());
    _watchModule('pertes', _db.select(_db.pertes).watch());
    _watchModule('achats', _db.select(_db.bonsAchat).watch());
  }

  void _watchModule<T extends Object>(String key, Stream<T> stream) {
    _moduleSubscriptions.add(stream.listen((value) => _modules[key] = value));
  }

  Future<void> fermer() async {
    await _produitsSubscription?.cancel();
    await _fournisseursSubscription?.cancel();
    await _parametresSubscription?.cancel();
    for (final subscription in _moduleSubscriptions) {
      await subscription.cancel();
    }
    _moduleSubscriptions.clear();
    _modules.clear();
  }
}

final enterpriseCacheProvider = Provider<EnterpriseCacheService>((ref) {
  final cache = EnterpriseCacheService(ref.watch(databaseProvider));
  unawaited(
    cache.demarrer().catchError((Object error, StackTrace stackTrace) {
      developer.log(
        'Échec de l’initialisation du cache',
        name: 'coldroom.enterprise',
        error: error,
        stackTrace: stackTrace,
      );
    }),
  );
  ref.onDispose(() => unawaited(cache.fermer()));
  return cache;
});
