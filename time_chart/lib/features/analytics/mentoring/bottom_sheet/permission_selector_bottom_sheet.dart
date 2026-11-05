// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/permission_selector_bottom_sheet.dart
// Bottom sheet menu for selecting visible details and permissions
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

import '../../../../subscription/services/entitlement_guard.dart';
import '../models/mentorship_model.dart';

/// Bottom sheet menu for selecting what details to show
class PermissionSelectorBottomSheet extends StatefulWidget {
  final MentorshipPermissions currentPermissions;
  final RelationshipType? relationshipType;

  const PermissionSelectorBottomSheet({
    super.key,
    required this.currentPermissions,
    this.relationshipType,
  });

  /// Displays the permission selector bottom sheet
  static Future<MentorshipPermissions?> show(
    BuildContext context, {
    required MentorshipPermissions currentPermissions,
    RelationshipType? relationshipType,
  }) {
    if (!EntitlementGuard.canCustomizeMentorshipPermissions(context: context)) {
      return Future.value(null);
    }

    return showModalBottomSheet<MentorshipPermissions>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => PermissionSelectorBottomSheet(
        currentPermissions: currentPermissions,
        relationshipType: relationshipType,
      ),
    );
  }

  @override
  State<PermissionSelectorBottomSheet> createState() =>
      _PermissionSelectorBottomSheetState();
}

/// Backward compatibility alias
typedef PermissionSelectorMenu = PermissionSelectorBottomSheet;

class _PermissionSelectorBottomSheetState
    extends State<PermissionSelectorBottomSheet> {
  late MentorshipPermissions _permissions;

  @override
  void initState() {
    super.initState();
    _permissions = widget.currentPermissions;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Visible Details',
                    subtitle: 'Choose what they can see',
                    icon: Icons.visibility,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Quick Presets on black body
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                    child: Row(
                      children: [
                        _PresetChip(
                          label: 'Full',
                          isSelected: _permissions.isAll,
                          onTap: () {
                            setState(
                              () => _permissions = MentorshipPermissions.all(),
                            );
                            HapticFeedback.selectionClick();
                          },
                        ),
                        const SizedBox(width: 8),
                        _PresetChip(
                          label: 'Basic',
                          isSelected: _permissions.isMinimal,
                          onTap: () {
                            setState(
                              () => _permissions =
                                  MentorshipPermissions.minimal(),
                            );
                            HapticFeedback.selectionClick();
                          },
                        ),
                        if (widget.relationshipType != null) ...[
                          const SizedBox(width: 8),
                          _PresetChip(
                            label: 'Default',
                            isSelected: false,
                            onTap: () {
                              setState(
                                () => _permissions =
                                    MentorshipPermissions.forRelationship(
                                      widget.relationshipType!,
                                    ),
                              );
                              HapticFeedback.selectionClick();
                            },
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Permission Categories
                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Stats & Scores
                          _buildCategoryHeader(theme, 'Stats & Scores'),
                          _PermissionToggle(
                            icon: Icons.stars,
                            title: 'Points & Total Score',
                            value: _permissions.showPoints,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showPoints: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.local_fire_department,
                            title: 'Current Streak',
                            value: _permissions.showStreak,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showStreak: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.leaderboard,
                            title: 'Leaderboard Rank',
                            value: _permissions.showRank,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showRank: v,
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Tasks & Goals
                          _buildCategoryHeader(theme, 'Tasks & Goals'),
                          _PermissionToggle(
                            icon: Icons.task_alt,
                            title: 'Task Names',
                            value: _permissions.showTasks,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showTasks: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.checklist,
                            title: 'Task Details',
                            subtitle: 'Due dates, progress, etc.',
                            value: _permissions.showTaskDetails,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showTaskDetails: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.flag,
                            title: 'Goal Names',
                            value: _permissions.showGoals,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showGoals: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.track_changes,
                            title: 'Goal Details',
                            subtitle: 'Progress, deadlines, etc.',
                            value: _permissions.showGoalDetails,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showGoalDetails: v,
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Personal Data
                          _buildCategoryHeader(theme, 'Personal Data'),
                          _PermissionToggle(
                            icon: Icons.mood,
                            title: 'Mood Data',
                            value: _permissions.showMood,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showMood: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.book,
                            title: 'Diary Entries',
                            value: _permissions.showDiary,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showDiary: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.emoji_events,
                            title: 'Rewards Earned',
                            value: _permissions.showRewards,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showRewards: v,
                              ),
                            ),
                          ),
                          _PermissionToggle(
                            icon: Icons.trending_up,
                            title: 'Overall Progress',
                            value: _permissions.showProgress,
                            onChanged: (v) => setState(
                              () => _permissions = _permissions.copyWith(
                                showProgress: v,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const Divider(height: 1),

                  // Summary & Actions
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        // Summary
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.help_outline_rounded,
                                size: 18,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${_permissions.enabledCount} of 11 details visible',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Buttons
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(context),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: FilledButton(
                                onPressed: () =>
                                    Navigator.pop(context, _permissions),
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text('Apply'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCategoryHeader(ThemeData theme, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _PermissionToggle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PermissionToggle({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      onTap: () {
        onChanged(!value);
        HapticFeedback.selectionClick();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: value ? colorScheme.primary : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _PresetChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outline.withAlpha((255 * 0.3).toInt()),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSelected
                  ? colorScheme.onPrimary
                  : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
