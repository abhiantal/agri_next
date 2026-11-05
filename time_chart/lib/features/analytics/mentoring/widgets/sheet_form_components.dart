// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/sheet_form_components.dart
// Reusable form sub-components for Mentoring Bottom Sheets
// ============================================================

import 'package:flutter/material.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

import '../models/mentorship_model.dart';
import 'mentoring_utils.dart';
import '../bottom_sheet/duration_selector_bottom_sheet.dart';
import '../bottom_sheet/relationship_selector_bottom_sheet.dart';

/// Top drag handle bar for bottom sheets
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12, bottom: 8),
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: Theme.of(
          context,
        ).colorScheme.outline.withAlpha((255 * 0.3).toInt()),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Interactive selector box for relationship type
class SheetRelationshipSelector extends StatelessWidget {
  final RelationshipType selectedType;
  final String? customLabel;
  final void Function(RelationshipType type, String? customLabel) onChanged;

  const SheetRelationshipSelector({
    super.key,
    required this.selectedType,
    this.customLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: InkWell(
        onTap: () async {
          final result = await RelationshipSelectorBottomSheet.show(
            context,
            selectedType: selectedType,
            customLabel: customLabel,
          );
          if (result != null) {
            onChanged(result.$1, result.$2);
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withAlpha(
              (255 * 0.5).toInt(),
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withAlpha((255 * 0.2).toInt()),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: MentoringColors.getRelationshipColor(
                    selectedType,
                  ).withAlpha((255 * 0.1).toInt()),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    selectedType.emoji,
                    style: const TextStyle(fontSize: 22),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customLabel ?? selectedType.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${selectedType.mentorLabel} → ${selectedType.ownerLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Selector widget for access duration (supports compact horizontal chips or full card)
class SheetDurationSelector extends StatelessWidget {
  final AccessDuration selectedDuration;
  final ValueChanged<AccessDuration> onChanged;
  final bool compact;

  const SheetDurationSelector({
    super.key,
    required this.selectedDuration,
    required this.onChanged,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (compact) {
      return SizedBox(
        height: 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: AccessDuration.values.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final duration = AccessDuration.values[index];
            final isSelected = selectedDuration == duration;

            return Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => onChanged(duration),
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.outline.withAlpha((255 * 0.2).toInt()),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        duration.emoji,
                        style: const TextStyle(fontSize: 14),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          duration.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: isSelected
                                ? colorScheme.onPrimary
                                : colorScheme.onSurface,
                            fontWeight: isSelected
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: InkWell(
        onTap: () async {
          final result = await DurationSelectorBottomSheet.show(
            context,
            selectedDuration: selectedDuration,
          );
          if (result != null) {
            onChanged(result);
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withAlpha(
              (255 * 0.5).toInt(),
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withAlpha((255 * 0.2).toInt()),
            ),
          ),
          child: Row(
            children: [
              Text(
                selectedDuration.emoji,
                style: const TextStyle(fontSize: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selectedDuration.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      selectedDuration.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive preview chips for allowed screens
class SheetScreenPreviewChips extends StatelessWidget {
  final List<AccessibleScreen> screens;
  final VoidCallback onTap;

  const SheetScreenPreviewChips({
    super.key,
    required this.screens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final hasAll =
        screens.length == AccessibleScreen.values.length &&
        AccessibleScreen.values.every((s) => screens.contains(s));
    final displayScreens = hasAll
        ? [AccessibleScreen.values.first]
        : screens.take(4).toList();
    final remainingCount = hasAll ? 0 : screens.length - 4;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withAlpha(
              (255 * 0.3).toInt(),
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withAlpha((255 * 0.1).toInt()),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...displayScreens.map(
                      (screen) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: hasAll
                              ? colorScheme.primary.withAlpha(
                                  (255 * 0.1).toInt(),
                                )
                              : colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: hasAll
                                ? colorScheme.primary.withAlpha(
                                    (255 * 0.3).toInt(),
                                  )
                                : colorScheme.outline.withAlpha(
                                    (255 * 0.2).toInt(),
                                  ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              screen.icon,
                              size: 14,
                              color: hasAll
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                hasAll ? 'All Screens' : screen.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: hasAll
                                      ? colorScheme.primary
                                      : colorScheme.onSurface,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (remainingCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.secondaryContainer.withAlpha(
                            (255 * 0.5).toInt(),
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '+$remainingCount more',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.edit, size: 18, color: colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive preview chips for allowed permissions
class SheetPermissionPreviewChips extends StatelessWidget {
  final MentorshipPermissions permissions;
  final VoidCallback onTap;

  const SheetPermissionPreviewChips({
    super.key,
    required this.permissions,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final enabledItems = <(IconData, String)>[];
    if (permissions.showPoints) enabledItems.add((Icons.stars, 'Points'));
    if (permissions.showStreak) {
      enabledItems.add((Icons.local_fire_department, 'Streak'));
    }
    if (permissions.showRank) enabledItems.add((Icons.leaderboard, 'Rank'));
    if (permissions.showTasks) enabledItems.add((Icons.task_alt, 'Tasks'));
    if (permissions.showGoals) enabledItems.add((Icons.flag, 'Goals'));
    if (permissions.showMood) enabledItems.add((Icons.mood, 'Mood'));

    final displayItems = enabledItems.take(4).toList();
    final remainingCount = enabledItems.length - 4;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withAlpha(
              (255 * 0.3).toInt(),
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withAlpha((255 * 0.1).toInt()),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: displayItems.isEmpty
                    ? Text(
                        'Tap to configure',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      )
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ...displayItems.map(
                            (item) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    item.$1,
                                    size: 14,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      item.$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colorScheme.onSurface,
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (remainingCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.secondaryContainer.withAlpha(
                                  (255 * 0.5).toInt(),
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '+$remainingCount more',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.secondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.edit, size: 18, color: colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Primary submission button with gradient and loading support
class SheetSubmitButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isLoading;
  final bool isEnabled;
  final VoidCallback onPressed;
  final List<Color>? gradient;

  const SheetSubmitButton({
    super.key,
    required this.label,
    required this.icon,
    required this.isLoading,
    required this.isEnabled,
    required this.onPressed,
    this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: double.infinity,
      height: 52,
      decoration: BoxDecoration(
        gradient: isEnabled && !isLoading
            ? LinearGradient(
                colors:
                    gradient ??
                    [
                      colorScheme.primary,
                      colorScheme.primary.withAlpha((255 * 0.8).toInt()),
                    ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        color: isEnabled ? null : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        boxShadow: isEnabled && !isLoading
            ? [
                BoxShadow(
                  color: (gradient?.first ?? colorScheme.primary).withAlpha(
                    (255 * 0.3).toInt(),
                  ),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isEnabled && !isLoading ? onPressed : null,
          borderRadius: BorderRadius.circular(14),
          child: Center(
            child: isLoading
                ? SizedBox(
                    width: 24,
                    height: 24,
                    child: FuturisticLoadingIndicator(
                      strokeWidth: 2.5,
                      color: isEnabled
                          ? Colors.white
                          : colorScheme.onSurfaceVariant,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        color: isEnabled
                            ? Colors.white
                            : colorScheme.onSurfaceVariant,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isEnabled
                                ? Colors.white
                                : colorScheme.onSurfaceVariant,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
