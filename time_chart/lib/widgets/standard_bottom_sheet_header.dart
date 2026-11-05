import 'package:flutter/material.dart';

/// Standard, polished Bottom Sheet Header matching the TimeChart design system.
/// Features a drag handle, tinted container bar, rounded icon tile,
/// bold title with descriptive subtitle, and close button.
class StandardBottomSheetHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? leading;
  final Widget? trailing;
  final Widget? badge;
  final Color? iconColor;
  final Color? iconBackgroundColor;
  final Color? backgroundColor;
  final EdgeInsetsGeometry padding;
  final bool showDragHandle;
  final bool showCloseButton;
  final bool showDivider;
  final VoidCallback? onClose;

  const StandardBottomSheetHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.trailing,
    this.badge,
    this.iconColor,
    this.iconBackgroundColor,
    this.backgroundColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    this.showDragHandle = true,
    this.showCloseButton = true,
    this.showDivider = false,
    this.onClose,
  });

  /// Factory helper that outputs a Sliver-compatible widget for use in [CustomScrollView].
  static Widget sliver({
    Key? key,
    required String title,
    String? subtitle,
    IconData? icon,
    Widget? leading,
    Widget? trailing,
    Widget? badge,
    Color? iconColor,
    Color? iconBackgroundColor,
    Color? backgroundColor,
    EdgeInsetsGeometry padding =
        const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    bool showDragHandle = true,
    bool showCloseButton = true,
    bool showDivider = false,
    VoidCallback? onClose,
  }) {
    return SliverToBoxAdapter(
      key: key,
      child: StandardBottomSheetHeader(
        title: title,
        subtitle: subtitle,
        icon: icon,
        leading: leading,
        trailing: trailing,
        badge: badge,
        iconColor: iconColor,
        iconBackgroundColor: iconBackgroundColor,
        backgroundColor: backgroundColor,
        padding: padding,
        showDragHandle: showDragHandle,
        showCloseButton: showCloseButton,
        showDivider: showDivider,
        onClose: onClose,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final effectiveBgColor =
        backgroundColor ?? colorScheme.surfaceContainerHighest;
    final effectiveIconBgColor =
        iconBackgroundColor ?? colorScheme.primaryContainer;
    final effectiveIconColor = iconColor ?? colorScheme.primary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── 1. Top Drag Handle ──
        if (showDragHandle)
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

        // ── 2. Distinct Tinted Header Container ──
        Container(
          color: effectiveBgColor,
          padding: padding,
          child: Row(
            children: [
              // Left icon / leading
              if (leading != null)
                leading!
              else if (icon != null)
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: effectiveIconBgColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    color: effectiveIconColor,
                    size: 20,
                  ),
                ),

              if (leading != null || icon != null) const SizedBox(width: 12),

              // Title and Subtitle column
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          badge!,
                        ],
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Right action / close button
              if (trailing != null)
                trailing!
              else if (showCloseButton)
                IconButton(
                  icon: Icon(
                    Icons.close,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                ),
            ],
          ),
        ),

        // ── 3. Optional Divider ──
        if (showDivider)
          Divider(
            height: 1,
            color: colorScheme.outlineVariant,
          ),
      ],
    );
  }
}
