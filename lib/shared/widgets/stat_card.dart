import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final Color labelColor;
  final IconData? icon;

  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    required this.labelColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: dark ? AppTheme.surfaceDark : Colors.white,
        gradient: dark ? AppTheme.kpiGradient : const LinearGradient(colors: [Color(0xFFEAF2FD), Colors.white]),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: dark ? AppTheme.surfaceDark2 : AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.orangeVivid.withValues(alpha: dark ? .18 : .12), blurRadius: 28, offset: const Offset(0, 14))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          if (icon != null) _IconBubble(icon: icon!, color: labelColor),
          if (icon != null) const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(color: labelColor, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .6))),
        ]),
        const SizedBox(height: 12),
        Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900, fontSize: 30)),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: dark ? AppTheme.text300 : AppTheme.text500, fontWeight: FontWeight.w600)),
        ],
      ]),
    );
  }
}

class _IconBubble extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _IconBubble({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: color.withValues(alpha: .16), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: color, size: 19),
      );
}
