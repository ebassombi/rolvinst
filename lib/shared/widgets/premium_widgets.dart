import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_gradients.dart';

class PremiumCard extends StatelessWidget {
  const PremiumCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.active = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final themedChild = DefaultTextStyle.merge(
      style: const TextStyle(color: AppColors.textPrimary),
      child: IconTheme(
        data: const IconThemeData(color: AppColors.textSecondary),
        child: child,
      ),
    );
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: AppGradients.darkCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: active ? AppColors.orangeBright : AppColors.borderSoft, width: active ? 1.4 : 1),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 24, offset: const Offset(0, 14)),
          if (active) BoxShadow(color: AppColors.orangePrimary.withValues(alpha: .22), blurRadius: 26),
        ],
      ),
      child: themedChild,
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(24), child: card),
    );
  }
}

class GradientButton extends StatelessWidget {
  const GradientButton({super.key, required this.label, required this.onPressed, this.icon, this.loading = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: onPressed == null ? null : AppGradients.primary,
            color: onPressed == null ? AppColors.borderSoft : null,
            borderRadius: BorderRadius.circular(18),
            boxShadow: onPressed == null ? null : [BoxShadow(color: AppColors.orangePrimary.withValues(alpha: .25), blurRadius: 22)],
          ),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.transparent,
              foregroundColor: Colors.white,
              disabledForegroundColor: AppColors.textSecondary,
              shadowColor: Colors.transparent,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
            onPressed: loading ? null : onPressed,
            icon: loading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : Icon(icon ?? Icons.check_circle_outline),
            label: Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
        ),
      );
}

class PremiumEmptyState extends StatelessWidget {
  const PremiumEmptyState({super.key, required this.title, required this.message, this.icon = Icons.inbox_outlined});
  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => PremiumCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.amber, size: 36),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
          ],
        ),
      );
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, this.color = AppColors.info});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: .55)),
        ),
        child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
      );
}
