import '../services/pdf_service.dart';
import 'printer_config.dart';

/// Impression A4 classique via le service PDF existant.
class PdfPrinterService {
  Future<void> printSale({
    required String numero,
    required String entreprise,
    required String telephone,
    required String client,
    required DateTime date,
    required List<PrinterReceiptLine> lignes,
    required double total,
    String? adresse,
    String? qrCodeData,
  }) async {
    await PdfService.imprimerFacture(
      numero: numero,
      client: client,
      lignes: lignes
          .map(
            (ligne) => {
              'nom': ligne.nom,
              'qte': ligne.quantite,
              'pu': ligne.prixUnitaire,
              'total': ligne.total,
            },
          )
          .toList(),
      total: total,
    );
  }
}
