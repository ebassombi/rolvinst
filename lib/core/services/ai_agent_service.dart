import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../../data/database/database.dart';
import '../../data/database/providers.dart';
import '../../data/repositories/analytique_repository.dart';
import '../../data/repositories/stats_repository.dart';
import '../utils/formatters.dart';
import 'seoais_v4_service.dart';

/// Agent IA — analyste de données et conseiller financier.
/// Utilise Ollama sur le réseau local lorsqu'il est configuré, sinon le moteur
/// de règles 100% hors ligne reste disponible.
class AiAgentService {
  final AppDatabase db;
  AiAgentService(this.db);

  String? _ollamaUrl;
  String _ollamaModel = 'llama3';
  bool _configurationChargee = false;

  /// URL Ollama active, vide lorsque le mode local n'est pas configuré.
  String? get ollamaUrl => _ollamaUrl;

  /// Modèle Ollama actif affiché dans l'interface de chat.
  String get modeleActif => _ollamaModel;

  /// Indique si une instance Ollama est configurée.
  bool get isOnline => _ollamaUrl != null;

  static bool adresseOllamaAutorisee(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return false;
    if (uri.scheme == 'https') return true;
    if (uri.scheme != 'http') return false;
    final host = uri.host.toLowerCase();
    if (host == 'localhost' || host == '::1' || host.startsWith('127.')) {
      return true;
    }
    final octets = host.split('.').map(int.tryParse).toList();
    if (octets.length != 4 || octets.any((part) => part == null)) return false;
    final a = octets[0]!;
    final b = octets[1]!;
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 169 && b == 254);
  }

  /// Configure l'instance Ollama pour la session courante. Le HTTP en clair
  /// est accepté uniquement pour une adresse locale/privée ; toute adresse
  /// distante doit utiliser HTTPS.
  void configurerOllama({String? url, String? modele}) {
    final valeur = url?.trim();
    _ollamaUrl = valeur == null || valeur.isEmpty
        ? null
        : adresseOllamaAutorisee(valeur)
            ? valeur.replaceFirst(RegExp(r'/+$'), '')
            : null;
    final nomModele = modele?.trim();
    if (nomModele != null && nomModele.isNotEmpty) _ollamaModel = nomModele;
    _configurationChargee = true;
  }

  /// Compatibilité avec l'ancienne API publique. La clé distante n'est plus utilisée.
  @Deprecated('Utiliser configurerOllama')
  void setApiKey(String? key) {
    if (key == null || key.trim().isEmpty) configurerOllama(url: null);
  }

  /// Charge la configuration persistée sans dépendre de l'écran Paramètres.
  Future<void> chargerConfiguration() async {
    if (_configurationChargee) return;
    final rows = await db.select(db.parametres).get();
    String? lire(String cle) {
      for (final row in rows) {
        if (row.cle == cle) return row.valeur;
      }
      return null;
    }
    configurerOllama(
      url: lire('ollama_url'),
      modele: lire('ollama_model') ?? 'llama3',
    );
  }

  /// Vérifie que le serveur répond et que le modèle est disponible.
  Future<String> testerConnexion({String? url, String? modele}) async {
    final base = (url ?? _ollamaUrl)?.trim().replaceFirst(RegExp(r'/+$'), '');
    final model = (modele ?? _ollamaModel).trim();
    if (base == null || base.isEmpty) return 'Adresse Ollama manquante';
    if (!adresseOllamaAutorisee(base)) {
      return 'Adresse refusée : utilisez HTTPS ou une adresse IP locale privée.';
    }
    try {
      final response = await http
          .get(Uri.parse('$base/api/tags'))
          .timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) return 'Ollama répond avec le code ${response.statusCode}';
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final models = (data['models'] as List<dynamic>? ?? const [])
          .map((entry) => (entry as Map<String, dynamic>)['name']?.toString() ?? '')
          .toList();
      final disponible = models.any((name) => name == model || name.startsWith('$model:'));
      return disponible
          ? 'Connexion réussie — modèle $model disponible'
          : 'Connexion réussie, mais le modèle $model doit être installé';
    } catch (error) {
      return 'Connexion Ollama impossible : $error';
    }
  }

  /// Snapshot agrégé utilisé comme contexte de l'agent.
  ///
  /// Le coût est O(nombre de jours) grâce aux tables statistiques; aucune table
  /// transactionnelle de plusieurs millions de lignes n'est chargée en mémoire.
  Future<Map<String, dynamic>> snapshotFinancier({DateTime? from, DateTime? to}) async {
    final start = from ?? DateTime.now().subtract(const Duration(days: 30));
    final end = to ?? DateTime.now();
    final kpis = await StatsRepository(db).kpis(from: start, to: end);
    final stockRow = await db.customSelect(
      '''SELECT
        COALESCE((
          SELECT SUM(l.quantite_restante * COALESCE(l.cout_reel_unitaire, l.prix_unitaire))
          FROM lots_stock l
          JOIN produits p ON p.id = l.produit_id
          WHERE l.statut = 'actif'
            AND l.quantite_restante > 0
            AND p.nom NOT LIKE '[ARCHIVÉ]%'
        ), 0.0) AS valeur_stock,
        COALESCE((
          SELECT COUNT(*)
          FROM produits p
          WHERE p.nom NOT LIKE '[ARCHIVÉ]%'
            AND p.stock_total_kg <= p.seuil_alerte
            AND EXISTS (SELECT 1 FROM lots_stock h WHERE h.produit_id = p.id)
        ), 0) AS alertes,
        COALESCE((
          SELECT COUNT(DISTINCT l.produit_id)
          FROM lots_stock l
          JOIN produits p ON p.id = l.produit_id
          WHERE l.statut = 'actif'
            AND l.quantite_restante > 0
            AND l.date_peremption IS NOT NULL
            AND l.date_peremption < ?
            AND p.nom NOT LIKE '[ARCHIVÉ]%'
        ), 0) AS perimes''',
      variables: [Variable(DateTime.now().millisecondsSinceEpoch ~/ 1000)],
      readsFrom: {db.produits, db.lotsStock},
    ).getSingle();
    final benefice = kpis.beneficeFacture - kpis.depenses - kpis.pertes;

    return {
      'periode': '${Fmt.d(start)} → ${Fmt.d(end)}',
      'ventes': kpis.chiffreAffaires,
      'achats': kpis.achats,
      'pertes': kpis.pertes,
      'depenses': kpis.depenses,
      'benefice': benefice,
      'benefice_facture': kpis.beneficeFacture,
      'benefice_encaisse': kpis.beneficeEncaisse,
      'marge_pct': kpis.chiffreAffaires > 0 ? benefice / kpis.chiffreAffaires * 100 : 0.0,
      'valeur_stock': stockRow.read<double>('valeur_stock'),
      'nb_factures': kpis.factures,
      'panier_moyen': kpis.factures == 0 ? 0.0 : kpis.chiffreAffaires / kpis.factures,
      'produits_alerte_stock': stockRow.read<int>('alertes'),
      'produits_perimes': stockRow.read<int>('perimes'),
    };
  }
  /// Analyse 100% offline — règles métier + conseils financiers.
  Future<List<String>> conseilsOffline() async {
    final s = await snapshotFinancier();
    final out = <String>[];
    final marge = (s['marge_pct'] as num).toDouble();
    final benef = (s['benefice'] as num).toDouble();
    final ventes = (s['ventes'] as num).toDouble();
    final pertes = (s['pertes'] as num).toDouble();

    if (benef < 0) {
      out.add('🔴 ALERTE: bénéfice négatif (${Fmt.m(benef)}). Réduisez les dépenses non essentielles et renégociez vos prix d\'achat.');
    } else if (marge < 10) {
      out.add('🟠 Marge faible (${marge.toStringAsFixed(1)}%). Visez ≥ 20% : augmentez les prix de vente ou diminuez les pertes.');
    } else if (marge >= 30) {
      out.add('🟢 Excellente marge (${marge.toStringAsFixed(1)}%). Pensez à investir dans le stock ou ouvrir un 2ème point de vente.');
    }

    if (ventes > 0 && (pertes / ventes) > 0.05) {
      out.add('⚠️ Pertes >5% du CA (${Fmt.m(pertes)}). Vérifiez la chaîne du froid et la rotation FIFO.');
    }

    if ((s['produits_alerte_stock'] as int) > 0) {
      out.add('📦 ${s['produits_alerte_stock']} produit(s) sous seuil — passez commande aujourd\'hui pour éviter une rupture.');
    }
    if ((s['produits_perimes'] as int) > 0) {
      out.add('🧊 ${s['produits_perimes']} produit(s) périmé(s) à retirer immédiatement.');
    }
    final panier = (s['panier_moyen'] as num).toDouble();
    if (panier > 0) {
      out.add('🧾 Panier moyen: ${Fmt.m(panier)} sur ${s['nb_factures']} factures. Proposez des packs 10/15 kg pour l\'augmenter.');
    }
    if (out.isEmpty) out.add('✅ Aucune alerte. Continuez le suivi quotidien.');
    return out;
  }


  /// Point d'entrée SEOAIS v4: orchestre les agents offline sur les KPI finaux fiables.
  Future<AIInsight> insightSeoaisV4() => OrchestratorMetaCore(db).run();

  /// Pose une question à Ollama ou utilise l'analyse locale sans serveur.
  Future<String> demander(String question) async {
    await chargerConfiguration();
    final snap = await snapshotFinancier();
    if (_ollamaUrl == null) {
      final conseils = await conseilsOffline();
      return 'Mode hors-ligne — analyse basée sur vos données:\n\n'
          '• ${conseils.join("\n• ")}\n\n'
          '(Configurez Ollama dans Paramètres pour des réponses conversationnelles.)';
    }

    try {
      final response = await http
          .post(
            Uri.parse('$_ollamaUrl/api/chat'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': _ollamaModel,
              'stream': false,
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'Tu es un conseiller financier expert pour une chambre froide en Afrique centrale. '
                          'Réponds en français, de façon concise, chiffrée et actionnable. Devise: FCFA.'
                },
                {
                  'role': 'user',
                  'content': 'Données récentes: ${jsonEncode(snap)}\n\nQuestion: $question'
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final message = data['message'] as Map<String, dynamic>?;
        final contenu = message?['content']?.toString().trim();
        if (contenu != null && contenu.isNotEmpty) return contenu;
      }
      return 'Erreur Ollama (${response.statusCode}). Analyse locale:\n'
          '${(await conseilsOffline()).join("\n")}';
    } catch (_) {
      return 'Connexion Ollama impossible. Analyse locale:\n'
          '${(await conseilsOffline()).join("\n")}';
    }
  }

  /// Génère des prévisions commerciales sur sept jours avec Ollama.
  /// Retourne toujours un résultat local exploitable en cas d'indisponibilité.
  Future<PrevisionOllama> analysePredictive(ContextePredictif contexte) async {
    try {
      await chargerConfiguration();
      if (_ollamaUrl == null) return _previsionFallback(contexte);

      final response = await http
          .post(
            Uri.parse('$_ollamaUrl/api/chat'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': _ollamaModel,
              'stream': false,
              'options': {'temperature': 0.3},
              'format': 'json',
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'Tu es un analyste commercial spécialisé dans les chambres froides en Afrique centrale. '
                          'Réponds uniquement en JSON valide, en français et en FCFA.'
                },
                {
                  'role': 'user',
                  'content':
                      'Analyse les données suivantes et prévois les ventes des 7 prochains jours. '
                          'Retourne exactement les clés: resume (string), previsions_7_jours (liste de 7 strings), '
                          'recommandations (liste de 3 à 5 strings). Données: ${jsonEncode(contexte.toJson())}'
                },
              ],
            }),
          )
          .timeout(const Duration(seconds: 90));
      if (response.statusCode != 200) return _previsionFallback(contexte);

      final enveloppe = jsonDecode(response.body) as Map<String, dynamic>;
      final message = enveloppe['message'] as Map<String, dynamic>?;
      var contenu = message?['content']?.toString().trim() ?? '';
      if (contenu.startsWith('```')) {
        contenu = contenu.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
        contenu = contenu.replaceFirst(RegExp(r'\s*```$'), '');
      }
      final resultat = PrevisionOllama.fromJson(
        jsonDecode(contenu) as Map<String, dynamic>,
        modele: _ollamaModel,
      );
      if (resultat.previsions7Jours.length != 7 || resultat.recommandations.isEmpty) {
        return _previsionFallback(contexte);
      }
      return resultat;
    } catch (_) {
      return _previsionFallback(contexte);
    }
  }

  PrevisionOllama _previsionFallback(ContextePredictif contexte) {
    final duree = contexte.fin.difference(contexte.debut).inDays.abs() + 1;
    final moyenneJour = duree == 0 ? 0.0 : contexte.chiffreAffaires / duree;
    final meilleurJour = contexte.jours.isEmpty
        ? null
        : ([...contexte.jours]
              ..sort((a, b) => b.chiffreAffaires.compareTo(a.chiffreAffaires)))
            .first;
    final heureForte = contexte.horaires.isEmpty
        ? null
        : ([...contexte.horaires]
              ..sort((a, b) => b.chiffreAffaires.compareTo(a.chiffreAffaires)))
            .first;
    final produitFort = contexte.produits.isEmpty ? null : contexte.produits.first;
    final croissancePrudente = contexte.nombreFactures >= 14 ? 1.03 : 1.0;
    final jours = List.generate(7, (index) {
      final date = DateTime.now().add(Duration(days: index + 1));
      final facteurJour = meilleurJour != null && date.weekday == meilleurJour.jour ? 1.15 : 1.0;
      final montant = moyenneJour * croissancePrudente * facteurJour;
      return '${Fmt.d(date)} : environ ${Fmt.m(montant)} de chiffre d’affaires';
    });

    final recommandations = <String>[
      if (produitFort != null)
        'Sécuriser le stock de ${produitFort.nom}, premier contributeur avec ${Fmt.m(produitFort.chiffreAffaires)} de CA.',
      if (heureForte != null && heureForte.chiffreAffaires > 0)
        'Renforcer l’équipe autour de ${heureForte.heure}h, créneau historiquement le plus actif.',
      if (meilleurJour != null && meilleurJour.chiffreAffaires > 0)
        'Préparer promotions et stock avant le ${meilleurJour.libelle}, meilleur jour observé.',
      if (contexte.benefice <= 0)
        'Contrôler les prix de vente et les coûts d’achat : le bénéfice mesuré est nul ou négatif.',
      'Comparer chaque soir le chiffre d’affaires réel à la prévision pour détecter rapidement les écarts.',
      'Vérifier les stocks et dates de péremption avant chaque journée commerciale.',
      'Mettre à jour quotidiennement les ventes pour améliorer la précision des projections.',
    ].take(5).toList();

    return PrevisionOllama(
      resume: contexte.nombreFactures == 0
          ? 'Données insuffisantes : les prévisions démarreront après les premières ventes.'
          : 'Projection locale basée sur ${contexte.nombreFactures} factures et une moyenne de ${Fmt.m(moyenneJour)} par jour.',
      previsions7Jours: jours,
      recommandations: recommandations,
      genereeParOllama: false,
      modele: 'Prévision locale',
    );
  }

  /// Automatisations: tâches récurrentes que l'agent peut exécuter seul.
  Future<List<String>> executerAutomatisations() async {
    final actions = <String>[];

    // 1. Détecter péremptions dans les 3 jours et notifier
    final stock = await db.select(db.produits).get();
    final bientotPerimes = stock.where((p) =>
        p.datePeremption != null &&
        p.datePeremption!.isBefore(DateTime.now().add(const Duration(days: 3))) &&
        p.datePeremption!.isAfter(DateTime.now())).toList();
    for (final p in bientotPerimes) {
      actions.add('⏰ ${p.nom} expire le ${Fmt.d(p.datePeremption!)} — promotion conseillée');
    }

    // 2. Détecter stocks critiques
    final critiques = stock.where((p) => p.stock <= p.seuilAlerte).toList();
    for (final p in critiques) {
      actions.add('🛒 Réapprovisionner ${p.nom} (stock: ${p.stock.toStringAsFixed(1)} ${p.unite})');
    }

    // 3. Prévisions simples sur 7 derniers jours
    final last7 = DateTime.now().subtract(const Duration(days: 7));
    final factures = (await db.select(db.factures).get())
        .where((f) => f.date.isAfter(last7))
        .toList();
    final ca7 = factures.fold<double>(0, (s, f) => s + f.total);
    final caJour = ca7 / 7;
    actions.add('📈 CA moyen/jour (7j): ${Fmt.m(caJour)} → projection mensuelle ${Fmt.m(caJour * 30)}');

    if (actions.isEmpty) actions.add('✅ Aucune action automatique requise.');
    return actions;
  }
}

final aiAgentProvider = Provider<AiAgentService>((ref) {
  final db = ref.watch(databaseProvider);
  return AiAgentService(db);
});
