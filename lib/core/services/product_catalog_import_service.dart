import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/database.dart';
import '../../data/database/providers.dart';
import '../../data/repositories/produit_repository.dart';

class CatalogImportResult {
  const CatalogImportResult({required this.created, required this.updated, required this.ignored});
  final int created;
  final int updated;
  final int ignored;

  int get total => created + updated + ignored;
}

/// Importe uniquement le catalogue commercial. Aucun lot et aucune quantité
/// de stock ne sont créés par cette opération.
class ProductCatalogImportService {
  ProductCatalogImportService(this._db);
  final AppDatabase _db;

  Future<CatalogImportResult> importBytes(Uint8List bytes) async {
    final text = utf8.decode(bytes, allowMalformed: false);
    final decoded = jsonDecode(text);
    final rawItems = decoded is List
        ? decoded
        : decoded is Map<String, dynamic> && decoded['produits'] is List
            ? decoded['produits'] as List
            : throw const FormatException('Le JSON doit être une liste ou contenir une clé "produits".');

    var created = 0;
    var updated = 0;
    var ignored = 0;

    await _db.transaction(() async {
      for (var index = 0; index < rawItems.length; index++) {
        final item = rawItems[index];
        final map = item is String
            ? <String, dynamic>{'nom': item}
            : item is Map
                ? Map<String, dynamic>.from(item)
                : <String, dynamic>{};
        final name = (map['nom'] ?? map['name'] ?? '').toString().trim();
        if (name.isEmpty) {
          ignored++;
          continue;
        }
        final explicitCode = (map['code'] ?? '').toString().trim();
        final code = explicitCode.isEmpty ? _catalogCode(name, index) : explicitCode;
        final existing = await (_db.select(_db.produits)
              ..where((row) => row.code.equals(code) | row.nom.equals(name)))
            .getSingleOrNull();
        final hasCategory = map.containsKey('categorie');
        final hasFormat = map.containsKey('format_carton_kg') || map.containsKey('poids_par_carton');
        final hasPriceKg = map.containsKey('prix_vente_kg') || map.containsKey('prix_vente');
        final hasPriceCarton = map.containsKey('prix_vente_carton');
        final hasAlert = map.containsKey('seuil_alerte_kg');
        final format = hasFormat
            ? _positive(map['format_carton_kg'] ?? map['poids_par_carton'], fallback: 15)
            : (existing?.poidsParCarton ?? 15);
        final priceKg = _positive(map['prix_vente_kg'] ?? map['prix_vente']);
        final priceCarton = _positive(map['prix_vente_carton']);
        final price10 = format.round() == 10 && priceCarton > 0 ? priceCarton : null;
        final price15 = format.round() == 15 && priceCarton > 0 ? priceCarton : null;
        final alert = _positive(map['seuil_alerte_kg'], fallback: format * 2);
        if (existing == null) {
          await ProduitRepository(_db).create(
            ProduitsCompanion(
              code: Value(code),
              nom: Value(name),
              categorie: Value(_nullableText(map['categorie'])),
              prixVente: Value(priceKg),
              prix10kg: Value(price10),
              prix15kg: Value(price15),
              poidsParCarton: Value(format),
              seuilAlerte: Value(alert),
              stock: const Value(0),
              stockKg: const Value(0),
              stockCartons: const Value(0),
              stockTotalKg: const Value(0),
              prixAchat: const Value(0),
              cumpUnitaire: const Value(0),
            ),
          );
          created++;
        } else {
          await ProduitRepository(_db).update(
            existing.id,
            ProduitsCompanion(
              nom: Value(name),
              categorie: hasCategory ? Value(_nullableText(map['categorie'])) : const Value.absent(),
              prixVente: hasPriceKg ? Value(priceKg) : const Value.absent(),
              prix10kg: hasPriceCarton && format.round() == 10 ? Value(price10) : const Value.absent(),
              prix15kg: hasPriceCarton && format.round() == 15 ? Value(price15) : const Value.absent(),
              poidsParCarton: hasFormat ? Value(format) : const Value.absent(),
              seuilAlerte: hasAlert ? Value(alert) : const Value.absent(),
            ),
          );
          updated++;
        }
      }
    });
    return CatalogImportResult(created: created, updated: updated, ignored: ignored);
  }

  String _catalogCode(String name, int index) {
    final normalized = name
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final prefix = normalized.isEmpty ? 'PRODUIT' : normalized.substring(0, normalized.length > 18 ? 18 : normalized.length);
    return 'CAT-$prefix-${DateTime.now().microsecondsSinceEpoch}-$index';
  }

  double _positive(dynamic value, {double fallback = 0}) {
    final parsed = value is num ? value.toDouble() : double.tryParse('$value');
    return parsed != null && parsed >= 0 ? parsed : fallback;
  }

  String? _nullableText(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }
}

final productCatalogImportProvider = Provider<ProductCatalogImportService>(
  (ref) => ProductCatalogImportService(ref.watch(databaseProvider)),
);
