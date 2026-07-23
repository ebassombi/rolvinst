class CodeGen {
  static String produit(int n) => 'PRD-${n.toString().padLeft(4, '0')}';
  static String facture(int n) => 'FAC-${DateTime.now().year}-${n.toString().padLeft(5, '0')}';
  static String achat(int n) => 'BA-${DateTime.now().year}-${n.toString().padLeft(5, '0')}';
}
