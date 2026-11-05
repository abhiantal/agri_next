// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/screen_selector_bottom_sheet.dart
// Bottom sheet for selecting accessible screens in mentorship
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../subscription/services/entitlement_guard.dart';
import '../models/mentorship_model.dart';

/// Bottom sheet modal to select allowed screens
class ScreenSelectorBottomSheet extends StatefulWidget {
  final List<AccessibleScreen> selectedScreens;
  final bool allowMultiple;

  const ScreenSelectorBottomSheet({
    super.key,
    required this.selectedScreens,
    this.allowMultiple = true,
  });

  /// Displays the screen selector bottom sheet
  static Future<List<AccessibleScreen>?> show(
    BuildContext context, {
    required List<AccessibleScreen> selectedScreens,
    bool allowMultiple = true,
  }) {
    return showModalBottomSheet<List<AccessibleScreen>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => ScreenSelectorBottomSheet(
        selectedScreens: selectedScreens,
        allowMultiple: allowMultiple,
      ),
    );
  }

  @override
  State<ScreenSelectorBottomSheet> createState() =>
      _ScreenSelectorBottomSheetState();
}

/// Backward compatibility alias
typedef ScreenSelectorMenu = ScreenSelectorBottomSheet;

class _ScreenSelectorBottomSheetState extends State<ScreenSelectorBottomSheet> {
  late List<AccessibleScreen> _selectedScreens;

  bool get _isAllSelected =>
      _selectedScreens.length == AccessibleScreen.values.length;

  @override
  void initState() {
    super.initState();
    _selectedScreens = List.from(widget.selectedScreens);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final screenOptions = AccessibleScreen.values;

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
                  // Drag Handle on black background
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 8),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.outline.withAlpha(
                          (255 * 0.3).toInt(),
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header (Grey elevated container)
                  Container(
                    color: colorScheme.surfaceContainer,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.phone_android,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Select Screens',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Select which metrics and screens to share',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(
                            Icons.close,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: colorScheme.outline.withValues(alpha: 0.15),
                  ),

                  // All Screens Toggle
                  _buildAllScreensToggle(theme, colorScheme),

                  const Divider(height: 1),

                  // Screen List
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: screenOptions.length,
                      itemBuilder: (context, index) {
                        final screen = screenOptions[index];
                        final isSelected = _selectedScreens.contains(screen);
                        final ent = EntitlementGuard.getEntitlements(context);
                        final isLocked =
                            !screen.isOverview &&
                            !ent.hasMentorshipDetailScreens;

                        return _ScreenOptionTile(
                          screen: screen,
                          isSelected: isSelected,
                          isDisabled: false,
                          isLocked: isLocked,
                          onChanged: (selected) {
                            if (selected && isLocked) {
                              EntitlementGuard.canAccessMentorshipDetailScreen(
                                context: context,
                                screen: screen,
                              );
                              return;
                            }
                            if (selected &&
                                !EntitlementGuard.canAccessMentorshipDetailScreen(
                                  context: context,
                                  screen: screen,
                                )) {
                              return;
                            }
                            setState(() {
                              if (selected) {
                                if (!_selectedScreens.contains(screen)) {
                                  _selectedScreens.add(screen);
                                }
                              } else {
                                _selectedScreens.remove(screen);
                              }
                            });
                            HapticFeedback.selectionClick();
                          },
                        );
                      },
                    ),
                  ),

                  const Divider(height: 1),

                  // Actions
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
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
                            onPressed: _selectedScreens.isNotEmpty
                                ? () => Navigator.pop(context, _selectedScreens)
                                : null,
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
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAllScreensToggle(ThemeData theme, ColorScheme colorScheme) {
    final isAll = _isAllSelected;

    void toggleAll(bool selectAll) {
      if (selectAll) {
        final ent = EntitlementGuard.getEntitlements(context);
        if (!ent.hasMentorshipDetailScreens) {
          EntitlementGuard.canAccessMentorshipDetailScreen(
            context: context,
            screen: AccessibleScreen.activeItems,
          );
          return;
        }
        setState(() {
          _selectedScreens = List.from(AccessibleScreen.values);
        });
      } else {
        setState(() {
          _selectedScreens = [];
        });
      }
      HapticFeedback.selectionClick();
    }

    return InkWell(
      onTap: () => toggleAll(!isAll),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        color: isAll
            ? colorScheme.primaryContainer.withAlpha((255 * 0.25).toInt())
            : null,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isAll
                    ? colorScheme.primary
                    : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.apps,
                color: isAll
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
                size: 20,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'All Screens',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Builder(
                        builder: (context) {
                          final ent = EntitlementGuard.getEntitlements(context);
                          if (ent.hasMentorshipDetailScreens) {
                            return const SizedBox.shrink();
                          }
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFCD7F32,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(
                                  0xFFCD7F32,
                                ).withValues(alpha: 0.5),
                                width: 0.8,
                              ),
                            ),
                            child: const Text(
                              'PRO',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFCD7F32),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  Text(
                    'Full access to all 10 screens',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Checkbox(
              value: isAll,
              onChanged: (value) => toggleAll(value ?? false),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScreenOptionTile extends StatelessWidget {
  final AccessibleScreen screen;
  final bool isSelected;
  final bool isDisabled;
  final bool isLocked;
  final ValueChanged<bool> onChanged;

  const _ScreenOptionTile({
    required this.screen,
    required this.isSelected,
    required this.isDisabled,
    this.isLocked = false,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      onTap: isDisabled ? null : () => onChanged(!isSelected),
      child: Opacity(
        opacity: isDisabled ? 0.5 : 1.0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colorScheme.primary.withAlpha((255 * 0.1).toInt())
                      : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  screen.icon,
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                  size: 20,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            screen.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        if (isLocked) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFCD7F32,
                              ).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(
                                  0xFFCD7F32,
                                ).withValues(alpha: 0.5),
                                width: 0.8,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.lock_rounded,
                                  size: 10,
                                  color: Color(0xFFCD7F32),
                                ),
                                SizedBox(width: 2),
                                Text(
                                  'PRO',
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFCD7F32),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      screen.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Checkbox(
                value: isSelected,
                onChanged: isDisabled ? null : (v) => onChanged(v ?? false),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
