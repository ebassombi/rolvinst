import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Pastille circulaire colorée contenant une icône, utilisée devant chaque
/// ligne de champ dans les maquettes (Fournisseur, Produit, Quantité, ...).
class FieldIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  const FieldIcon(this.icon, {super.key, this.color = AppTheme.primary});

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: color, size: 20),
      );
}

/// Conteneur de ligne standard (fond blanc, coins arrondis, ombre légère)
/// repris sur tous les écrans des maquettes.
class FieldCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  const FieldCard({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 4), this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      padding: padding,
      child: child,
    );
    if (onTap == null) return content;
    return InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: content);
  }
}

/// Ligne « icône + libellé + valeur/chevron », ex: Fournisseur, Produit,
/// Format du carton.
class SelectorRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;
  final Color iconColor;
  const SelectorRow({super.key, required this.icon, required this.label, required this.value, this.onTap, this.iconColor = AppTheme.primary});

  @override
  Widget build(BuildContext context) => FieldCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(children: [
          FieldIcon(icon, color: iconColor),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 13)),
              const SizedBox(height: 2),
              Text(value, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface), overflow: TextOverflow.ellipsis),
            ]),
          ),
          const Icon(Icons.chevron_right, color: AppTheme.textMuted),
        ]),
      );
}

/// Ligne numérique avec stepper -/+ ET saisie directe du nombre en tapant
/// dessus (la valeur est affichée dans une pastille bleue bien visible).
class StepperRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final ValueChanged<double>? onSaisieDirecte;
  const StepperRow({super.key, required this.icon, required this.label, required this.value, required this.onDecrement, required this.onIncrement, this.onSaisieDirecte});

  Future<void> _saisirValeur(BuildContext context) async {
    if (onSaisieDirecte == null) return;
    final ctrl = TextEditingController(text: value);
    final saisie = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppTheme.primary),
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.replaceAll(',', '.'))), child: const Text('OK')),
        ],
      ),
    );
    if (saisie != null && saisie >= 0) onSaisieDirecte!(saisie);
  }

  @override
  Widget build(BuildContext context) => FieldCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(children: [
          FieldIcon(icon),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 15))),
          _round(context, Icons.remove, onDecrement),
          InkWell(
            onTap: onSaisieDirecte == null ? null : () => _saisirValeur(context),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              constraints: const BoxConstraints(minWidth: 60),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Text(value, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppTheme.primary)),
            ),
          ),
          _round(context, Icons.add, onIncrement),
        ]),
      );

  Widget _round(BuildContext context, IconData icon, VoidCallback? onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: onTap == null ? .05 : .16), shape: BoxShape.circle),
          child: Icon(icon, size: 18, color: onTap == null ? AppTheme.textMuted : AppTheme.primary),
        ),
      );
}

/// Ligne « icône + libellé + champ de saisie montant (FCFA) », ex: Prix
/// d'achat du carton, Prix de vente du kilo.
class AmountFieldRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  const AmountFieldRow({super.key, required this.icon, required this.label, required this.controller, this.onChanged, this.enabled = true});

  @override
  Widget build(BuildContext context) => FieldCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Row(children: [
          FieldIcon(icon),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 14))),
          SizedBox(
            width: 120,
            child: TextField(
              controller: controller,
              enabled: enabled,
              onChanged: onChanged,
              textAlign: TextAlign.right,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Theme.of(context).colorScheme.onSurface),
              decoration: const InputDecoration(border: InputBorder.none, isDense: true, hintText: '0', suffixText: 'FCFA', suffixStyle: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
            ),
          ),
        ]),
      );
}

/// Pastille récapitulative (ex: Total achat, Kg ajoutés, Lot).
class SummaryPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const SummaryPill({super.key, required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: theme.colorScheme.outline)),
          child: Column(children: [
            Icon(icon, color: AppTheme.primary, size: 18),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11), textAlign: TextAlign.center),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13), textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
          ]),
        ),
      );
}

}
