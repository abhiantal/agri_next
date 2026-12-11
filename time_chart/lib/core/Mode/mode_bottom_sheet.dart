// lib/core/Mode/mode_bottom_sheet.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/core/Mode/navigation_bar_type.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class ModeBottomSheet extends StatefulWidget {
  const ModeBottomSheet({super.key});

  @override
  State<ModeBottomSheet> createState() => _ModeBottomSheetState();

  // Static method to easily show the bottom sheet
  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (context) => const ModeBottomSheet(),
    );
  }
}

class _ModeBottomSheetState extends State<ModeBottomSheet> {
  Timer? _selectTimer;

  @override
  void dispose() {
    _selectTimer?.cancel();
    super.dispose();
  }

  // Closes the bottom sheet after a short delay and navigates
  void _selectAndPop(NavigationBarType type) {
    _selectTimer?.cancel();
    _selectTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      if (type == NavigationBarType.personal) {
        context.goNamed('personalNav');
      } else {
        context.goNamed('socialNav');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    final settingsProvider = context.watch<SettingsProvider>();

    return DraggableScrollableSheet(
      initialChildSize: 0.58,
      minChildSize: 0.35,
      maxChildSize: 0.85,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    StandardBottomSheetHeader.sliver(
                      title: 'Select App Mode',
                      subtitle: 'Choose your primary experience',
                      icon: Icons.tune_rounded,
                      showDragHandle: true,
                    ),

                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildNavigationSelector(
                              context,
                              settingsProvider,
                              isDark,
                            ),
                            const SizedBox(height: 16),
                            _buildInfoCard(context, isDark),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavigationSelector(
    BuildContext context,
    SettingsProvider provider,
    bool isDark,
  ) {
    return Column(
      children: NavigationBarType.values.map((type) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: _buildOptionCard(
            context: context,
            isSelected: provider.navigationBarType == type,
            isDark: isDark,
            icon: type.icon,
            title: type.displayName,
            description: type.description,
            gradient: LinearGradient(
              colors: [
                type.getPrimaryColor(isDark).withValues(alpha: 0.8),
                type.getPrimaryColor(isDark),
              ],
            ),
            onTap: () {
              provider.setNavigationBarType(type);
              _selectAndPop(type);
            },
          ),
        );
      }).toList(),
    );
  }

  Widget _buildOptionCard({
    required BuildContext context,
    required bool isSelected,
    required bool isDark,
    required IconData icon,
    required String title,
    required String description,
    required Gradient gradient,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        splashColor: theme.colorScheme.primary.withValues(alpha: 0.1),
        highlightColor: theme.colorScheme.primary.withValues(alpha: 0.1),
        child: AnimatedContainer(
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isSelected
                ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : theme.colorScheme.surface),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? theme.colorScheme.primary
                  : (isDark
                        ? Colors.white10
                        : theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.3,
                          )),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.15),
                      blurRadius: 10,
                      spreadRadius: 1,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: isSelected ? gradient : null,
                  color: isSelected
                      ? null
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : theme.colorScheme.surfaceContainerHighest),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: isSelected
                      ? Colors.white
                      : theme.colorScheme.onSurface,
                  size: 24,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? Colors.white60
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              AnimatedScale(
                scale: isSelected ? 1.0 : 0.0,
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 350),
                curve: Curves.elasticOut,
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : theme.colorScheme.tertiaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white10
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.help_outline_rounded,
            color: isDark
                ? Colors.white70
                : theme.colorScheme.onTertiaryContainer,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Your selected mode is saved automatically for future sessions.',
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? Colors.white70
                    : theme.colorScheme.onTertiaryContainer.withValues(
                        alpha: 0.9,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
