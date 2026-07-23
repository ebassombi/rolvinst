import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/theme/app_theme.dart';
import '../utils/formatters.dart';
import '../../data/repositories/analytique_repository.dart';
import '../../data/database/database.dart';

class PdfService {
  static Future<void> imprimerFacture({
    required String numero,
    required String client,
    required List<Map<String, dynamic>> lignes,
    required double total,
  }) async {
    await Printing.layoutPdf(onLayout: (_) => _factureBytes(
          numero: numero,
          client: client,
          lignes: lignes,
          total: total,
        ));
  }

  static Future<void> partagerFacture({
    required String numero,
    required String client,
    required List<Map<String, dynamic>> lignes,
    required double total,
  }) async {
    final bytes = await _factureBytes(
      numero: numero,
      client: client,
      lignes: lignes,
      total: total,
    );
    await Printing.sharePdf(bytes: bytes, filename: 'facture-$numero.pdf');
  }

  static Future<void> imprimerRapport(String titre, List<List<String>> rows) async {
    await Printing.layoutPdf(onLayout: (_) => _rapportBytes(
          titre: titre,
          rows: rows,
        ));
  }

  static Future<void> partagerRapport(
    String titre,
    List<List<String>> rows, {
    String fichier = 'document-comptable.pdf',
  }) async {
    final bytes = await _rapportBytes(titre: titre, rows: rows);
    await Printing.sharePdf(bytes: bytes, filename: fichier);
  }

  static Future<void> imprimerStockLots({
    required List<LotsStockData> lots,
    required Map<int, Produit> produits,
  }) async {
    await Printing.layoutPdf(onLayout: (_) => _stockLotsBytes(lots: lots, produits: produits));
  }

  static Future<void> partagerStockLots({
    required List<LotsStockData> lots,
    required Map<int, Produit> produits,
  }) async {
    final bytes = await _stockLotsBytes(lots: lots, produits: produits);
    await Printing.sharePdf(bytes: bytes, filename: 'stock-lots-${DateTime.now().millisecondsSinceEpoch}.pdf');
  }


  static Future<void> imprimerTableauBordAnalytique({
    required List<ProduitAnalytique> produits,
    required List<VenteHoraire> horaires,
    required List<VenteJourSemaine> jours,
    required ClassementAnalytique classements,
    ContextePredictif? contexte,
    PrevisionOllama? prediction,
  }) async {
    await Printing.layoutPdf(
      onLayout: (_) => _tableauBordAnalytiqueBytes(
        produits: produits,
        horaires: horaires,
        jours: jours,
        classements: classements,
        contexte: contexte,
        prediction: prediction,
      ),
    );
  }



  static Future<Uint8List> _factureBytes({
    required String numero,
    required String client,
    required List<Map<String, dynamic>> lignes,
    required double total,
  }) async {
    final logo = await _chargerLogo();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageTheme: _pageTheme(),
        build: (context) => [
          _header(logo, 'Facture / Commande', 'Facture $numero'),
          pw.SizedBox(height: 12),
          pw.Text('Client: $client'),
          pw.Text('Date: ${Fmt.dt(DateTime.now())}'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const ['Produit', 'Qté', 'P.U.', 'Total'],
            data: lignes
                .map((ligne) => [
                      ligne['nom'].toString(),
                      '${ligne['qte']}',
                      Fmt.m(ligne['pu'] as num),
                      Fmt.m(ligne['total'] as num),
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 14),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'TOTAL: ${Fmt.m(total)}',
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: _pdfColor(AppTheme.primaryDark),
              ),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<Uint8List> _rapportBytes({
    required String titre,
    required List<List<String>> rows,
  }) async {
    final logo = await _chargerLogo();
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageTheme: _pageTheme(),
        build: (context) => [
          _header(logo, 'ColdRoom ERP Pro', titre),
          pw.SizedBox(height: 12),
          pw.Container(
            color: PdfColors.white,
            child: pw.TableHelper.fromTextArray(
              data: rows.isEmpty ? const <List<String>>[['Aucune donnée', '—']] : rows,
              cellStyle: const pw.TextStyle(
                color: PdfColors.black,
                fontSize: 10,
              ),
              oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 7,
              ),
              border: pw.TableBorder.all(
                color: PdfColors.grey400,
                width: .5,
              ),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }


  static Future<Uint8List> _stockLotsBytes({
    required List<LotsStockData> lots,
    required Map<int, Produit> produits,
  }) async {
    final logo = await _chargerLogo();
    final doc = pw.Document();
    final totalKg = lots.fold<double>(0, (sum, lot) => sum + lot.quantiteRestante);
    final totalValue = lots.fold<double>(0, (sum, lot) => sum + lot.quantiteRestante * (lot.coutReelUnitaire ?? lot.prixUnitaire));
    doc.addPage(
      pw.MultiPage(
        pageTheme: _pageTheme(),
        build: (context) => [
          _header(logo, 'État du stock par lot', 'Généré le ${Fmt.dt(DateTime.now())}'),
          pw.SizedBox(height: 12),
          pw.Row(children: [
            pw.Expanded(child: pw.Text('Lots actifs : ${lots.length}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.black))),
            pw.Expanded(child: pw.Text('Quantité : ${totalKg.toStringAsFixed(2)} kg', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.black))),
            pw.Expanded(child: pw.Text('Valeur : ${Fmt.m(totalValue)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.black))),
          ]),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const ['Produit', 'Lot', 'Format', 'Cartons', 'Quantité', 'Coût/kg', 'Prix carton', 'Prix/kg', 'Entrée', 'Péremption'],
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 8),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.blue800),
            cellStyle: const pw.TextStyle(color: PdfColors.black, fontSize: 7.5),
            border: pw.TableBorder.all(color: PdfColors.grey400, width: .4),
            data: lots.map((lot) {
              final product = produits[lot.produitId];
              return [
                product?.nom ?? 'Produit #${lot.produitId}',
                lot.reference,
                '${(lot.formatPackKg ?? 0).toStringAsFixed(1)} kg',
                (lot.nbCartonsRestant ?? 0).toStringAsFixed(0),
                '${lot.quantiteRestante.toStringAsFixed(2)} kg',
                Fmt.m(lot.coutReelUnitaire ?? lot.prixUnitaire),
                Fmt.m(lot.prixGrosPack ?? 0),
                Fmt.m(lot.prixDetailKg ?? 0),
                Fmt.d(lot.dateEntree),
                lot.datePeremption == null ? '—' : Fmt.d(lot.datePeremption!),
              ];
            }).toList(growable: false),
          ),
        ],
      ),
    );
    return doc.save();
  }


  static Future<Uint8List> _tableauBordAnalytiqueBytes({
    required List<ProduitAnalytique> produits,
    required List<VenteHoraire> horaires,
    required List<VenteJourSemaine> jours,
    required ClassementAnalytique classements,
    ContextePredictif? contexte,
    PrevisionOllama? prediction,
  }) async {
    final logo = await _chargerLogo();
    final doc = pw.Document();
    final totalCa = produits.fold<double>(0, (s, p) => s + p.chiffreAffaires);
    final totalBenefice = produits.where((p) => p.coutDisponible).fold<double>(0, (s, p) => s + p.benefice);
    final totalQuantite = produits.fold<double>(0, (s, p) => s + p.quantite);
    final marge = totalCa == 0 ? 0.0 : totalBenefice / totalCa * 100;
    final topProduits = produits.take(8).toList();
    final meilleuresHeures = [...horaires]..sort((a, b) => b.chiffreAffaires.compareTo(a.chiffreAffaires));
    final meilleursJours = [...jours]..sort((a, b) => b.chiffreAffaires.compareTo(a.chiffreAffaires));

    doc.addPage(
      pw.MultiPage(
        pageTheme: _pageTheme(),
        build: (context) => [
          _heroDashboardHeader(logo),
          pw.SizedBox(height: 14),
          pw.Row(children: [
            _kpiCard('Chiffre d’affaires', Fmt.m(totalCa), PdfColors.blue800),
            pw.SizedBox(width: 8),
            _kpiCard('Bénéfice brut', Fmt.m(totalBenefice), PdfColors.green700),
            pw.SizedBox(width: 8),
            _kpiCard('Marge', '${marge.toStringAsFixed(1)} %', marge >= 20 ? PdfColors.green700 : PdfColors.orange700),
            pw.SizedBox(width: 8),
            _kpiCard('Volume vendu', '${totalQuantite.toStringAsFixed(1)} kg', PdfColors.indigo700),
          ]),
          pw.SizedBox(height: 16),
          _sectionTitle('Lecture data analyste'),
          pw.Text(
            _executiveSummary(totalCa, totalBenefice, marge, topProduits, meilleuresHeures, meilleursJours),
            style: const pw.TextStyle(fontSize: 10.5, lineSpacing: 3),
          ),
          pw.SizedBox(height: 14),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: _topProductsTable(topProduits)),
            pw.SizedBox(width: 12),
            pw.Expanded(child: _rankingTable('Meilleurs créneaux', const ['Heure', 'CA', 'Factures'], meilleuresHeures.take(6).map((h) => ['${h.heure}h', Fmt.m(h.chiffreAffaires), '${h.factures}']).toList())),
          ]),
          pw.SizedBox(height: 14),
          pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Expanded(child: _rankingTable('Top bénéfice', const ['Produit', 'Bénéfice'], classements.topBenefice.map((p) => [p.nom, Fmt.m(p.benefice)]).toList())),
            pw.SizedBox(width: 12),
            pw.Expanded(child: _rankingTable('Jours les plus forts', const ['Jour', 'CA', 'Factures'], meilleursJours.map((j) => [j.libelle, Fmt.m(j.chiffreAffaires), '${j.factures}']).toList())),
          ]),
          pw.SizedBox(height: 16),
          _sectionTitle('Analyse IA & recommandations'),
          if (prediction == null)
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: _softBox(PdfColors.grey100, PdfColors.grey400),
              child: pw.Text('Aucune prédiction IA générée au moment de l’export. Lancez l’analyse IA pour enrichir ce tableau de bord avec prévisions et recommandations.'),
            )
          else ...[
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: _softBox(PdfColors.blue50, PdfColors.blue300),
              child: pw.Text(prediction.resume, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
            ),
            pw.SizedBox(height: 8),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Expanded(child: _bulletPanel('Prévisions 7 jours', prediction.previsions7Jours)),
              pw.SizedBox(width: 12),
              pw.Expanded(child: _bulletPanel('Actions recommandées', prediction.recommandations)),
            ]),
          ],
          if (contexte != null) ...[
            pw.SizedBox(height: 14),
            pw.Text('Période analysée : ${Fmt.d(contexte.debut)} → ${Fmt.d(contexte.fin)} • Export généré le ${Fmt.dt(DateTime.now())}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ],
        ],
      ),
    );
    return doc.save();
  }


  static pw.PageTheme _pageTheme() => pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        theme: pw.ThemeData.withFont(
          base: pw.Font.helvetica(),
          bold: pw.Font.helveticaBold(),
          italic: pw.Font.helveticaOblique(),
          boldItalic: pw.Font.helveticaBoldOblique(),
        ),
        buildBackground: (context) => pw.FullPage(
          ignoreMargins: true,
          child: pw.Container(color: PdfColors.white),
        ),
      );

  static pw.Widget _heroDashboardHeader(pw.MemoryImage? logo) => pw.Container(
        padding: const pw.EdgeInsets.all(18),
        decoration: pw.BoxDecoration(
          color: PdfColors.blue900,
          borderRadius: pw.BorderRadius.circular(18),
        ),
        child: pw.Row(children: [
          if (logo != null) pw.Container(width: 52, height: 52, margin: const pw.EdgeInsets.only(right: 14), child: pw.Image(logo)) else pw.Container(width: 52, height: 52, margin: const pw.EdgeInsets.only(right: 14), decoration: const pw.BoxDecoration(color: PdfColors.white, shape: pw.BoxShape.circle), alignment: pw.Alignment.center, child: pw.Text('CR', style: pw.TextStyle(color: PdfColors.blue900, fontWeight: pw.FontWeight.bold))),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Tableau de bord Analytique & IA', style: pw.TextStyle(color: PdfColors.white, fontSize: 21, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 3),
            pw.Text('Synthèse exécutive • performance commerciale • prédictions • décisions terrain', style: const pw.TextStyle(color: PdfColors.blue100, fontSize: 10.5)),
          ])),
          pw.Text('ColdRoom ERP Pro', style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold)),
        ]),
      );

  static pw.Widget _kpiCard(String label, String value, PdfColor color) => pw.Expanded(child: pw.Container(
        padding: const pw.EdgeInsets.all(11),
        decoration: _softBox(PdfColors.white, PdfColors.grey300),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
          pw.SizedBox(height: 4),
          pw.Text(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: color)),
        ]),
      ));

  static pw.Widget _sectionTitle(String title) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Text(title, style: pw.TextStyle(fontSize: 13.5, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
      );

  static pw.BoxDecoration _softBox(PdfColor color, PdfColor border) => pw.BoxDecoration(
        color: color,
        borderRadius: pw.BorderRadius.circular(12),
        border: pw.Border.all(color: border, width: .7),
      );

  static String _executiveSummary(double ca, double benefice, double marge, List<ProduitAnalytique> top, List<VenteHoraire> heures, List<VenteJourSemaine> jours) {
    final leader = top.isEmpty ? 'aucun produit leader' : top.first.nom;
    final heure = heures.isEmpty ? 'créneau non détecté' : '${heures.first.heure}h';
    final jour = jours.isEmpty ? 'jour non détecté' : jours.first.libelle;
    return 'Le portefeuille génère ${Fmt.m(ca)} de chiffre d’affaires avec ${Fmt.m(benefice)} de bénéfice brut, soit une marge de ${marge.toStringAsFixed(1)} %. Le produit moteur est $leader. Le meilleur créneau observé est $heure et le jour le plus performant est $jour. Priorité data analyste : sécuriser le stock des produits leaders, surveiller les ruptures par lot et concentrer les actions commerciales sur les créneaux à plus forte conversion.';
  }

  static pw.Widget _topProductsTable(List<ProduitAnalytique> produits) => _rankingTable(
        'Top produits',
        const ['Produit', 'CA', 'Marge'],
        produits.map((p) => [p.nom, Fmt.m(p.chiffreAffaires), p.coutDisponible ? '${p.margePct.toStringAsFixed(1)} %' : '—']).toList(),
      );

  static pw.Widget _rankingTable(String title, List<String> headers, List<List<String>> rows) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        _sectionTitle(title),
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows.isEmpty ? [List.filled(headers.length, '—')] : rows,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.blue800),
          cellStyle: const pw.TextStyle(fontSize: 8.5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          border: pw.TableBorder.all(color: PdfColors.grey300, width: .4),
        ),
      ]);

  static pw.Widget _bulletPanel(String title, List<String> items) => pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: _softBox(PdfColors.grey50, PdfColors.grey300),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text(title, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.blue900)),
          pw.SizedBox(height: 5),
          ...(items.isEmpty ? const ['Aucune donnée disponible.'] : items).map((item) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 4), child: pw.Text('• $item', style: const pw.TextStyle(fontSize: 9)))),
        ]),
      );


  static pw.Widget _header(pw.MemoryImage? logo, String titre, String sousTitre) {
    final titleColor = _pdfColor(AppTheme.primaryDark);
    final accentColor = _pdfColor(AppTheme.primary);
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: _pdfColor(AppTheme.bgLight),
        borderRadius: pw.BorderRadius.circular(14),
        border: pw.Border.all(color: accentColor, width: 1.2),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (logo != null)
            pw.Container(
              width: 56,
              height: 56,
              margin: const pw.EdgeInsets.only(right: 12),
              child: pw.Image(logo, fit: pw.BoxFit.contain),
            )
          else
            pw.Container(
              width: 56,
              height: 56,
              margin: const pw.EdgeInsets.only(right: 12),
              decoration: pw.BoxDecoration(
                color: accentColor,
                shape: pw.BoxShape.circle,
              ),
              alignment: pw.Alignment.center,
              child: pw.Text(
                'CR',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  titre,
                  style: pw.TextStyle(
                    fontSize: 18,
                    fontWeight: pw.FontWeight.bold,
                    color: titleColor,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  sousTitre,
                  style: pw.TextStyle(
                    fontSize: 12,
                    color: _pdfColor(AppTheme.primary),
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Résistance Technologie • ColdRoom ERP Pro',
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<pw.MemoryImage?> _chargerLogo() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File(p.join(dir.path, 'logo_etablissement.png'));
      if (!await file.exists()) return null;
      return pw.MemoryImage(await file.readAsBytes());
    } catch (_) {
      return null;
    }
  }

  static PdfColor _pdfColor(Color color) => PdfColor.fromInt(color.value);
}
