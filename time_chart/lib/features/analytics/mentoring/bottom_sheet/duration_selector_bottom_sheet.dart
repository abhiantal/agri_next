// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/duration_selector_bottom_sheet.dart
// Bottom sheet menu for selecting mentorship access duration
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../subscription/services/entitlement_guard.dart';
import '../models/mentorship_model.dart';
import '../widgets/mentoring_utils.dart';

/// Bottom sheet menu for selecting access duration
class DurationSelectorBottomSheet extends StatefulWidget {
  final AccessDuration selectedDuration;

  const DurationSelectorBottomSheet({
    super.key,
    required this.selectedDuration,
  });

  /// Displays the duration selector bottom sheet
  static Future<AccessDuration?> show(
    BuildContext context, {
    required AccessDuration selectedDuration,
  }) {
    return showModalBottomSheet<AccessDuration>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) =>
          DurationSelectorBottomSheet(selectedDuration: selectedDuration),
    );
  }

  @override
  State<DurationSelectorBottomSheet> createState() =>
      _DurationSelectorBottomSheetState();
}

/// Backward compatibility alias
typedef DurationSelectorMenu = DurationSelectorBottomSheet;

class _DurationSelectorBottomSheetState
    extends State<DurationSelectorBottomSheet> {
  late AccessDuration _selectedDuration;

  @override
  void initState() {
    super.initState();
    _selectedDuration = widget.selectedDuration;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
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
                        color: colorScheme.outline.withAlpha((255 * 0.3).toInt()),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header (Grey elevated container)
                  Container(
                    color: colorScheme.surfaceContainer,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.timer,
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
                                'Select Duration',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Choose how long mentorship access remains active',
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

                  // Duration Options
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: AccessDuration.values.length,
                      itemBuilder: (context, index) {
                        final duration = AccessDuration.values[index];
                        final isSelected = _selectedDuration == duration;
                        final expiresAt = duration.calculateExpiresAt();

                        return _DurationOptionTile(
                          duration: duration,
                          expiresAt: expiresAt,
                          isSelected: isSelected,
                          onTap: () {
                            if (!EntitlementGuard.canSelectMentorshipDuration(
                              context: context,
                              duration: duration,
                            )) {
                              return;
                            }
                            setState(() => _selectedDuration = duration);
                            HapticFeedback.selectionClick();
                          },
                        );
                      },
                    ),
                  ),

                  // Selected Expiry Info
                  if (_selectedDuration.calculateExpiresAt() != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer.withAlpha(
                            (255 * 0.5).toInt(),
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.event,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Expires: ${MentoringHelpers.formatDate(_selectedDuration.calculateExpiresAt())}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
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
                            onPressed: () {
                              if (!EntitlementGuard.canSelectMentorshipDuration(
                                context: context,
                                duration: _selectedDuration,
                              )) {
                                return;
                              }
                              Navigator.pop(context, _selectedDuration);
                            },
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
}

class _DurationOptionTile extends StatelessWidget {
  final AccessDuration duration;
  final DateTime? expiresAt;
  final bool isSelected;
  final VoidCallback onTap;

  const _DurationOptionTile({
    required this.duration,
    required this.expiresAt,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isLocked =
        (duration == AccessDuration.sixMonths ||
            duration == AccessDuration.always) &&
        !EntitlementGuard.getEntitlements(context).hasMentorshipDetailScreens;

    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        color: isSelected
            ? colorScheme.primaryContainer.withAlpha((255 * 0.3).toInt())
            : null,
        child: Row(
          children: [
            Text(duration.emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        duration.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (isLocked) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withAlpha((255 * 0.2).toInt()),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock,
                                size: 10,
                                color: Colors.amber,
                              ),
                              SizedBox(width: 2),
                              Text(
                                'PRO',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    duration.description,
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
            Icon(
              isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: isSelected ? colorScheme.primary : colorScheme.outline,
            ),
          ],
        ),
      ),
    );
  }
}
