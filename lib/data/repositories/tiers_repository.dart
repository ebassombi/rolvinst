import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';

/// Repository clients/fournisseurs, créances, dettes et règlements.
class TiersRepository {
  final AppDatabase _db;

  TiersRepository(this._db);

  Future<T> _g<T>(String code, Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      if (e is AppException) rethrow;
      throw AppException(code, 'Erreur tiers', e);
    }
  }

  Stream<List<Client>> watchClients() =>
      (_db.select(_db.clients)..orderBy([(t) => OrderingTerm.asc(t.nom)])).watch();

  Stream<List<Fournisseur>> watchFournisseurs() =>
      (_db.select(_db.fournisseurs)
            ..orderBy([(t) => OrderingTerm.asc(t.nom)]))
          .watch();

  Future<int> createClient(ClientsCompanion c) =>
      _g('tiers.client.create', () => _db.into(_db.clients).insert(c));

  Future<int> createFournisseur(FournisseursCompanion c) => _g(
        'tiers.fourn.create',
        () => _db.into(_db.fournisseurs).insert(c),
      );

  Future<void> _ecriture({
    required String journal,
    required String compte,
    required double debit,
    required double credit,
    required String sourceType,
    required String sourceId,
    required String description,
  }) async {
    if (debit.abs() < .000001 && credit.abs() < .000001) return;
    await _db.into(_db.accountingEntries).insert(
          AccountingEntriesCompanion(
            journal: Value(journal),
            accountCode: Value(compte),
            debit: Value(debit),
            credit: Value(credit),
            sourceType: Value(sourceType),
            sourceId: Value(sourceId),
            description: Value(description),
            entryDate: Value(DateTime.now()),
          ),
        );
  }

  /// Affecte un règlement aux factures ouvertes du client, de la plus
  /// ancienne à la plus récente. Un solde n'est jamais modifié sans
  /// contrepartie documentaire.
  Future<void> enregistrerPaiementClient(
    int id,
    double montant, {
    String modePaiement = 'especes',
    String? note,
  }) =>
      _g('tiers.client.paiement', () async {
        if (montant <= 0) {
          throw const AppException(
            'tiers.montant_invalide',
            'Le montant doit être strictement positif.',
          );
        }
        await _db.transaction(() async {
          final client = await (_db.select(_db.clients)
                ..where((t) => t.id.equals(id)))
              .getSingleOrNull();
          if (client == null) {
            throw const AppException('tiers.client_absent', 'Client introuvable.');
          }
          final factures = await (_db.select(_db.factures)
                ..where((t) =>
                    t.clientId.equals(id) & t.statut.equals('annulee').not())
                ..orderBy([(t) => OrderingTerm.asc(t.date)]))
              .get();
          final dette = factures.fold<double>(
            0,
            (s, f) =>
                s +
                (f.total - f.paye)
                    .clamp(0.0, double.infinity)
                    .toDouble(),
          );
          if (dette <= .001) {
            throw const AppException(
              'tiers.aucune_creance',
              'Ce client ne possède aucune facture impayée.',
            );
          }
          if (montant > dette + .001) {
            throw AppException(
              'tiers.surpaiement',
              'Le montant dépasse la créance totale '
                  '(${dette.toStringAsFixed(0)} FCFA).',
            );
          }

          var restant = montant;
          for (final facture in factures) {
            if (restant <= .001) break;
            final impayee =
                (facture.total - facture.paye).clamp(0, double.infinity).toDouble();
            if (impayee <= .001) continue;
            final affecte = restant < impayee ? restant : impayee;
            final nouveauPaye = facture.paye + affecte;
            await (_db.update(_db.factures)
                  ..where((t) => t.id.equals(facture.id)))
                .write(
              FacturesCompanion(
                paye: Value(nouveauPaye),
                statut: Value(
                  nouveauPaye >= facture.total - .001 ? 'payee' : 'credit',
                ),
                modePaiement: Value(modePaiement),
              ),
            );
            await _db.customStatement(
              'INSERT INTO client_payments '
              '(facture_id, client_id, montant, mode_paiement, note) '
              'VALUES (?, ?, ?, ?, ?)',
              [facture.id, id, affecte, modePaiement, note],
            );
            restant -= affecte;
          }

          final facturesApres = await (_db.select(_db.factures)
                ..where((t) =>
                    t.clientId.equals(id) & t.statut.equals('annulee').not()))
              .get();
          final nouveauSolde = facturesApres.fold<double>(
            0,
            (s, f) =>
                s +
                (f.total - f.paye)
                    .clamp(0.0, double.infinity)
                    .toDouble(),
          );
          await (_db.update(_db.clients)..where((t) => t.id.equals(id))).write(
            ClientsCompanion(solde: Value(nouveauSolde)),
          );

          final sourceId = '$id:${DateTime.now().microsecondsSinceEpoch}';
          await _ecriture(
            journal: 'TRESORERIE',
            compte: '530000',
            debit: montant,
            credit: 0,
            sourceType: 'reglement_client',
            sourceId: sourceId,
            description: 'Règlement de ${client.nom}',
          );
          await _ecriture(
            journal: 'TRESORERIE',
            compte: '411000',
            debit: 0,
            credit: montant,
            sourceType: 'reglement_client',
            sourceId: sourceId,
            description: 'Apurement créance ${client.nom}',
          );
        });
      });

  /// Affecte un règlement aux bons d'achat à crédit du fournisseur.
  Future<void> enregistrerPaiementFournisseur(
    int id,
    double montant, {
    String modePaiement = 'especes',
    String? note,
  }) =>
      _g('tiers.fourn.paiement', () async {
        if (montant <= 0) {
          throw const AppException(
            'tiers.montant_invalide',
            'Le montant doit être strictement positif.',
          );
        }
        await _db.transaction(() async {
          final fournisseur = await (_db.select(_db.fournisseurs)
                ..where((t) => t.id.equals(id)))
              .getSingleOrNull();
          if (fournisseur == null) {
            throw const AppException(
              'tiers.fournisseur_absent',
              'Fournisseur introuvable.',
            );
          }
          final bons = await (_db.select(_db.bonsAchat)
                ..where((t) =>
                    t.fournisseurId.equals(id) & t.statut.equals('annule').not())
                ..orderBy([(t) => OrderingTerm.asc(t.date)]))
              .get();
          final dette = bons.fold<double>(
            0,
            (s, b) =>
                s +
                (b.total - b.paye)
                    .clamp(0.0, double.infinity)
                    .toDouble(),
          );
          if (dette <= .001) {
            throw const AppException(
              'tiers.aucune_dette',
              'Aucun bon d’achat fournisseur n’est impayé.',
            );
          }
          if (montant > dette + .001) {
            throw AppException(
              'tiers.surpaiement',
              'Le montant dépasse la dette totale '
                  '(${dette.toStringAsFixed(0)} FCFA).',
            );
          }

          var restant = montant;
          for (final bon in bons) {
            if (restant <= .001) break;
            final impayee =
                (bon.total - bon.paye).clamp(0, double.infinity).toDouble();
            if (impayee <= .001) continue;
            final affecte = restant < impayee ? restant : impayee;
            final nouveauPaye = bon.paye + affecte;
            await (_db.update(_db.bonsAchat)
                  ..where((t) => t.id.equals(bon.id)))
                .write(
              BonsAchatCompanion(
                paye: Value(nouveauPaye),
                statut: Value(
                  nouveauPaye >= bon.total - .001 ? 'recu' : 'credit',
                ),
              ),
            );
            await _db.customStatement(
              'INSERT INTO supplier_payments '
              '(bon_achat_id, fournisseur_id, montant, mode_paiement, note) '
              'VALUES (?, ?, ?, ?, ?)',
              [bon.id, id, affecte, modePaiement, note],
            );
            restant -= affecte;
          }

          final bonsApres = await (_db.select(_db.bonsAchat)
                ..where((t) =>
                    t.fournisseurId.equals(id) & t.statut.equals('annule').not()))
              .get();
          final nouveauSolde = bonsApres.fold<double>(
            0,
            (s, b) =>
                s +
                (b.total - b.paye)
                    .clamp(0.0, double.infinity)
                    .toDouble(),
          );
          await (_db.update(_db.fournisseurs)
                ..where((t) => t.id.equals(id)))
              .write(
            FournisseursCompanion(solde: Value(nouveauSolde)),
          );

          final sourceId = '$id:${DateTime.now().microsecondsSinceEpoch}';
          await _ecriture(
            journal: 'TRESORERIE',
            compte: '401000',
            debit: montant,
            credit: 0,
            sourceType: 'reglement_fournisseur',
            sourceId: sourceId,
            description: 'Apurement dette ${fournisseur.nom}',
          );
          await _ecriture(
            journal: 'TRESORERIE',
            compte: '530000',
            debit: 0,
            credit: montant,
            sourceType: 'reglement_fournisseur',
            sourceId: sourceId,
            description: 'Règlement de ${fournisseur.nom}',
          );
        });
      });

  Future<void> deleteClient(int id) => _g('tiers.client.delete', () async {
        final facture = await (_db.select(_db.factures)
              ..where((t) => t.clientId.equals(id))
              ..limit(1))
            .getSingleOrNull();
        if (facture != null) {
          throw const AppException(
            'tiers.client_utilise',
            'Ce client possède un historique et ne peut pas être supprimé.',
          );
        }
        await (_db.delete(_db.clients)..where((t) => t.id.equals(id))).go();
      });

  Future<void> deleteFournisseur(int id) =>
      _g('tiers.fourn.delete', () async {
        final bon = await (_db.select(_db.bonsAchat)
              ..where((t) => t.fournisseurId.equals(id))
              ..limit(1))
            .getSingleOrNull();
        if (bon != null) {
          throw const AppException(
            'tiers.fournisseur_utilise',
            'Ce fournisseur possède un historique et ne peut pas être supprimé.',
          );
        }
        await (_db.delete(_db.fournisseurs)
              ..where((t) => t.id.equals(id)))
            .go();
      });
}

final tiersRepositoryProvider = Provider<TiersRepository>(
  (ref) => TiersRepository(ref.watch(databaseProvider)),
);
