// ============================================================
// FILE: lib/features/personal/shared_widgets/helper_widgets/futuristic_detail_card.dart
// Futuristic, clean, read-only detail cards & meta chips for detail screens.
// Replaces clunky form text fields with modern, high-tech HUD cards.
// ============================================================

import 'package:flutter/material.dart';

/// An ultra-clean, futuristic glassmorphic card for displaying notes, objectives,
/// descriptions, AI insights, and bulleted takeaways in detail screens.
class FuturisticDetailCard extends StatelessWidget {
  final String label;
  final String? content;
  final List<String>? items;
  final IconData icon;
  final Color accent;
  final Widget? trailing;
  final EdgeInsetsGeometry? margin;
  final bool isSelectable;

  const FuturisticDetailCard({
    super.key,
    required this.label,
    this.content,
    this.items,
    required this.icon,
    required this.accent,
    this.trailing,
    this.margin,
    this.isSelectable = true,
  });

  @override
  Widget build(BuildContext context) {
    final validContent = (content != null && content!.trim().isNotEmpty);
    final validItems = (items != null && items!.isNotEmpty);

    if (!validContent && !validItems) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    return Container(
      margin: margin ?? const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF141E33).withValues(alpha: 0.82)
            : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.35 : 0.22),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.08 : 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header Bar ─────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 15, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: accent,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),

          // ── Content ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: validItems
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: items!
                        .map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 6,
                                    right: 8,
                                  ),
                                  child: Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: accent,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: isSelectable
                                      ? SelectableText(
                                          item.replaceAll(
                                            RegExp(r'^[•\-\*]\s*'),
                                            '',
                                          ),
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.45,
                                            fontWeight: FontWeight.w500,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        )
                                      : Text(
                                          item.replaceAll(
                                            RegExp(r'^[•\-\*]\s*'),
                                            '',
                                          ),
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.45,
                                            fontWeight: FontWeight.w500,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  )
                : (isSelectable
                      ? SelectableText(
                          content!,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        )
                      : Text(
                          content!,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.45,
                            fontWeight: FontWeight.w500,
                            color: theme.colorScheme.onSurface,
                          ),
                        )),
          ),
        ],
      ),
    );
  }
}

/// A futuristic HUD chip for metadata readouts (e.g., Dates, Venue, Categories).
class FuturisticMetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  const FuturisticMetaChip({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    final chip = Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? color.withValues(alpha: 0.08)
            : color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.28 : 0.20),
          width: 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 14, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: chip,
      );
    }
    return chip;
  }
}
