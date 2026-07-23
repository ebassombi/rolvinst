import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exceptions/app_exception.dart';
import '../database/database.dart';
import '../database/providers.dart';
import 'stats_repository.dart';
import 'lot_repository.dart';

/// Performance commerciale consolidée d'un produit.
class ProduitAnalytique {
  final int produitId;
  final String nom;
  final double quantite;
  final double chiffreAffaires;
  final double benefice;
  final bool coutDisponible;
  final double chiffreAffairesSansCout;

  const ProduitAnalytique({
    required this.produitId,
    required this.nom,
    required this.quantite,
    required this.chiffreAffaires,
    required this.benefice,
    required this.coutDisponible,
    this.chiffreAffairesSansCout = 0,
  });

  double get margePct =>
      !coutDisponible || chiffreAffaires == 0 ? 0 : benefice / chiffreAffaires * 100;
}

/// Ventes regroupées par heure de la journée.
class VenteHoraire {
  final int heure;
  final double chiffreAffaires;
  final int factures;
  final String produitStar;

  const VenteHoraire({
    required this.heure,
    required this.chiffreAffaires,
    required this.factures,
    required this.produitStar,
  });
}

/// Ventes regroupées par jour de semaine (1 = lundi, 7 = dimanche).
class VenteJourSemaine {
  final int jour;
  final String libelle;
  final double chiffreAffaires;
  final int factures;

  const VenteJourSemaine({
    required this.jour,
    required this.libelle,
    required this.chiffreAffaires,
    required this.factures,
  });
}

/// Classements commerciaux utilisés par l'onglet Top / Flop.
class ClassementAnalytique {
  final List<ProduitAnalytique> topChiffreAffaires;
  final List<ProduitAnalytique> topQuantite;
  final List<ProduitAnalytique> topBenefice;
  final List<ProduitAnalytique> flopChiffreAffaires;

  const ClassementAnalytique({
    required this.topChiffreAffaires,
    required this.topQuantite,
    required this.topBenefice,
    required this.flopChiffreAffaires,
  });

  const ClassementAnalytique.empty()
      : topChiffreAffaires = const [],
        topQuantite = const [],
        topBenefice = const [],
        flopChiffreAffaires = const [];
}

/// Données compactes transmises au moteur prédictif.
class ContextePredictif {
  final DateTime debut;
  final DateTime fin;
  final double chiffreAffaires;
  final double benefice;
  final int nombreFactures;
  final List<ProduitAnalytique> produits;
  final List<VenteHoraire> horaires;
  final List<VenteJourSemaine> jours;

  const ContextePredictif({
    required this.debut,
    required this.fin,
    required this.chiffreAffaires,
    required this.benefice,
    required this.nombreFactures,
    required this.produits,
    required this.horaires,
    required this.jours,
  });

  Map<String, dynamic> toJson() => {
        'periode': {'debut': debut.toIso8601String(), 'fin': fin.toIso8601String()},
        'chiffre_affaires': chiffreAffaires,
        'benefice': benefice,
        'nombre_factures': nombreFactures,
        'produits': produits
            .take(10)
            .map((produit) => {
                  'nom': produit.nom,
                  'quantite': produit.quantite,
                  'ca': produit.chiffreAffaires,
                  'benefice': produit.coutDisponible ? produit.benefice : null,
                  'cout_disponible': produit.coutDisponible,
                  'ca_sans_cout': produit.chiffreAffairesSansCout,
                  'marge_pct': produit.coutDisponible ? produit.margePct : null,
                })
            .toList(),
        'horaires': horaires
            .where((horaire) => horaire.chiffreAffaires > 0)
            .map((horaire) => {
                  'heure': horaire.heure,
                  'ca': horaire.chiffreAffaires,
                  'factures': horaire.factures,
                  'produit_star': horaire.produitStar,
                })
            .toList(),
        'jours': jours
            .map((jour) => {
                  'jour': jour.libelle,
                  'ca': jour.chiffreAffaires,
                  'factures': jour.factures,
                })
            .toList(),
      };
}

/// Résultat toujours exploitable d'une analyse prédictive Ollama ou locale.
class PrevisionOllama {
  final String resume;
  final List<String> previsions7Jours;
  final List<String> recommandations;
  final bool genereeParOllama;
  final String modele;

  const PrevisionOllama({
    required this.resume,
    required this.previsions7Jours,
    required this.recommandations,
    required this.genereeParOllama,
    required this.modele,
  });

  factory PrevisionOllama.fromJson(Map<String, dynamic> json, {required String modele}) {
    List<String> liste(String cle) =>
        (json[cle] as List<dynamic>? ?? const []).map((item) => item.toString()).toList();

    return PrevisionOllama(
      resume: json['resume']?.toString().trim().isNotEmpty == true
          ? json['resume'].toString().trim()
          : 'Prévision générée à partir des ventes récentes.',
      previsions7Jours: liste('previsions_7_jours'),
      recommandations: liste('recommandations'),
      genereeParOllama: true,
      modele: modele,
    );
  }
}

class RentabiliteLot {
  final int lotId;
  final String reference;
  final String palier;
  final double quantite;
  final double benefice;

  const RentabiliteLot({required this.lotId, required this.reference, required this.palier, required this.quantite, required this.benefice});
}

/// Repository de lecture seule pour l'intelligence commerciale.
class AnalytiqueRepository {
  final AppDatabase _db;
  AnalytiqueRepository(this._db);

  Future<T> _guard<T>(String code, Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      throw AppException(code, 'Erreur analytique', error);
    }
  }

  DateTime _debut(DateTime? from) => from ?? DateTime.now().subtract(const Duration(days: 90));
  DateTime _fin(DateTime? to) => to ?? DateTime.now();

  int _seconds(DateTime value) => value.millisecondsSinceEpoch ~/ 1000;

  List<Variable<Object>> _periode(DateTime debut, DateTime fin) => [
        Variable<Object>(_seconds(debut)),
        Variable<Object>(_seconds(fin)),
      ];

  /// Agrège en SQL et borne le résultat aux 50 produits les plus actifs.
  Future<List<ProduitAnalytique>> ventesParProduit({DateTime? from, DateTime? to}) =>
      _guard('analytique.produits', () async {
        final debut = _debut(from);
        final fin = _fin(to);
        final rows = await _db.customSelect(
          '''SELECT lf.produit_id, MAX(lf.produit_nom) nom,
            SUM(lf.quantite) quantite,
            SUM(lf.prix_unitaire * lf.quantite) ca,
            SUM(lf.marge_brute) benefice,
            MIN(CASE WHEN lf.prix_achat > 0 THEN 1 ELSE 0 END) cout_disponible,
            SUM(CASE WHEN lf.prix_achat <= 0 THEN lf.prix_unitaire * lf.quantite ELSE 0 END) ca_sans_cout
          FROM lignes_facture lf JOIN factures f ON f.id = lf.facture_id
          WHERE f.statut IN ('payee', 'credit') AND f.date BETWEEN ? AND ?
          GROUP BY lf.produit_id ORDER BY ca DESC LIMIT 50''',
          variables: _periode(debut, fin),
          readsFrom: {_db.factures, _db.lignesFacture},
        ).get();
        return rows.map((row) => ProduitAnalytique(
          produitId: row.read<int>('produit_id'),
          nom: row.read<String>('nom'),
          quantite: row.read<double>('quantite'),
          chiffreAffaires: row.read<double>('ca'),
          benefice: row.read<double>('benefice'),
          coutDisponible: row.read<int>('cout_disponible') == 1,
          chiffreAffairesSansCout: row.read<double>('ca_sans_cout'),
        )).toList(growable: false);
      });

  Future<double> _benefice(String statuts, {DateTime? from, DateTime? to}) async {
    final debut = _debut(from);
    final fin = _fin(to);
    final row = await _db.customSelect(
      '''SELECT COALESCE(SUM(lf.marge_brute), 0.0) total
      FROM lignes_facture lf JOIN factures f ON f.id = lf.facture_id
      WHERE f.statut IN ($statuts) AND f.date BETWEEN ? AND ?''',
      variables: _periode(debut, fin),
      readsFrom: {_db.factures, _db.lignesFacture},
    ).getSingle();
    return row.read<double>('total');
  }

  /// Bénéfice réellement encaissé des factures payées uniquement.
  Future<double> beneficeEncaisse({DateTime? from, DateTime? to}) =>
      _guard('analytique.benefice_encaisse', () =>
        _benefice("'payee'", from: from, to: to));

  /// Bénéfice théorique de toutes les factures enregistrées (payées + crédit).
  Future<double> beneficeFacture({DateTime? from, DateTime? to}) =>
      _guard('analytique.benefice_facture', () =>
        _benefice("'payee', 'credit'", from: from, to: to));

  /// Agrège les ventes par heure et choisit le produit star via une fenêtre SQL.
  Future<List<VenteHoraire>> ventesParHeure({DateTime? from, DateTime? to}) =>
      _guard('analytique.horaires', () async {
        final debut = _debut(from);
        final fin = _fin(to);
        final rows = await _db.customSelect(
          '''WITH produits AS (
            SELECT CAST(strftime('%H', f.date, 'unixepoch', 'localtime') AS INTEGER) heure,
              lf.produit_nom, SUM(lf.prix_unitaire * lf.quantite) produit_ca
            FROM factures f JOIN lignes_facture lf ON lf.facture_id = f.id
            WHERE f.statut IN ('payee', 'credit') AND f.date BETWEEN ? AND ?
            GROUP BY heure, lf.produit_nom
          ), classes AS (
            SELECT *, ROW_NUMBER() OVER (PARTITION BY heure ORDER BY produit_ca DESC) rang
            FROM produits
          ), totaux AS (
            SELECT CAST(strftime('%H', date, 'unixepoch', 'localtime') AS INTEGER) heure,
              SUM(total) ca, COUNT(*) factures FROM factures
            WHERE statut IN ('payee', 'credit') AND date BETWEEN ? AND ? GROUP BY heure
          )
          SELECT totaux.heure, totaux.ca, totaux.factures, classes.produit_nom
          FROM totaux LEFT JOIN classes ON classes.heure = totaux.heure AND classes.rang = 1
          ORDER BY totaux.heure''',
          variables: [..._periode(debut, fin), ..._periode(debut, fin)],
          readsFrom: {_db.factures, _db.lignesFacture},
        ).get();
        final byHour = {for (final row in rows) row.read<int>('heure'): row};
        return List.generate(24, (heure) {
          final row = byHour[heure];
          return VenteHoraire(
            heure: heure,
            chiffreAffaires: row?.read<double>('ca') ?? 0,
            factures: row?.read<int>('factures') ?? 0,
            produitStar: row?.readNullable<String>('produit_nom') ?? 'Aucune vente',
          );
        });
      });

  /// Agrège les factures par jour de semaine directement dans SQLite.
  Future<List<VenteJourSemaine>> ventesParJour({DateTime? from, DateTime? to}) =>
      _guard('analytique.jours', () async {
        final debut = _debut(from);
        final fin = _fin(to);
        final rows = await _db.customSelect(
          '''SELECT CAST(strftime('%w', date, 'unixepoch', 'localtime') AS INTEGER) jour_sql,
            SUM(total) ca, COUNT(*) factures FROM factures
          WHERE statut IN ('payee', 'credit') AND date BETWEEN ? AND ? GROUP BY jour_sql''',
          variables: _periode(debut, fin),
          readsFrom: {_db.factures},
        ).get();
        final values = {for (final row in rows) row.read<int>('jour_sql'): row};
        const noms = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];
        return List.generate(7, (index) {
          final sqliteDay = index == 6 ? 0 : index + 1;
          final row = values[sqliteDay];
          return VenteJourSemaine(
            jour: index + 1,
            libelle: noms[index],
            chiffreAffaires: row?.read<double>('ca') ?? 0,
            factures: row?.read<int>('factures') ?? 0,
          );
        });
      });

  Future<ClassementAnalytique> classements({DateTime? from, DateTime? to}) =>
      _guard('analytique.classements', () async {
        final produits = await ventesParProduit(from: from, to: to);
        List<ProduitAnalytique> trier(int Function(ProduitAnalytique, ProduitAnalytique) compare) {
          final copie = [...produits]..sort(compare);
          return copie.take(3).toList();
        }
        final avecVentes = produits.where((produit) => produit.chiffreAffaires > 0).toList()
          ..sort((a, b) => a.chiffreAffaires.compareTo(b.chiffreAffaires));
        return ClassementAnalytique(
          topChiffreAffaires: trier((a, b) => b.chiffreAffaires.compareTo(a.chiffreAffaires)),
          topQuantite: trier((a, b) => b.quantite.compareTo(a.quantite)),
          topBenefice: ([...produits.where((produit) => produit.coutDisponible)]
                ..sort((a, b) => b.benefice.compareTo(a.benefice))).take(3).toList(),
          flopChiffreAffaires: avecVentes.take(3).toList(),
        );
      });

  Future<List<RentabiliteLot>> rentabiliteParLot() =>
      _guard('analytique.lots', () async {
        // Recalculée directement depuis lignes_facture (qui porte déjà
        // lotId, codeLot et marge_brute figée correctement au moment de la
        // vente) plutôt que depuis consommations_lots, qui mélangeait une
        // quantité en kg avec un prix au carton pour le palier gros — et ne
        // filtrait pas les factures annulées (section 17).
        final rows = await _db.customSelect('''
          SELECT l.lot_id, l.code_lot AS reference, l.type_vente AS palier,
                 SUM(l.quantite_stock_kg) AS quantite,
                 SUM(l.marge_brute) AS benefice
          FROM lignes_facture l
          INNER JOIN factures f ON f.id = l.facture_id
          WHERE f.statut != 'annulee' AND l.lot_id IS NOT NULL
          GROUP BY l.lot_id, l.code_lot, l.type_vente
          ORDER BY benefice DESC
        ''', readsFrom: {_db.lignesFacture, _db.factures}).get();
        return rows.map((row) => RentabiliteLot(
          lotId: row.read<int>('lot_id'),
          reference: row.read<String?>('reference') ?? '—',
          palier: row.read<String?>('palier') ?? palierDetail,
          quantite: row.read<double>('quantite'),
          benefice: row.read<double>('benefice'),
        )).toList();
      });

  Future<ContextePredictif> contextePredictif({DateTime? from, DateTime? to}) =>
      _guard('analytique.predictif', () async {
        final debut = _debut(from);
        final fin = _fin(to);
        final produits = await ventesParProduit(from: debut, to: fin);
        final horaires = await ventesParHeure(from: debut, to: fin);
        final jours = await ventesParJour(from: debut, to: fin);
        final kpis = await StatsRepository(_db).kpis(from: debut, to: fin);
        return ContextePredictif(
          debut: debut,
          fin: fin,
          chiffreAffaires: kpis.chiffreAffaires,
          benefice: kpis.beneficeFacture,
          nombreFactures: kpis.factures,
          produits: produits,
          horaires: horaires,
          jours: jours,
        );
      });
}

final analytiqueRepositoryProvider = Provider<AnalytiqueRepository>(
  (ref) => AnalytiqueRepository(ref.watch(databaseProvider)),
);
