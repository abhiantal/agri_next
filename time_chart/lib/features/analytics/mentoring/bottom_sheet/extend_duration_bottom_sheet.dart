// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/extend_duration_bottom_sheet.dart
// Bottom sheet for extending access duration in mentorship
// ============================================================

import 'package:flutter/material.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

import '../../../../subscription/services/entitlement_guard.dart';
import '../models/mentorship_model.dart';
import '../widgets/mentoring_utils.dart';

/// Bottom sheet modal for extending mentorship access duration
class ExtendDurationBottomSheet extends StatefulWidget {
  final MentorshipConnection connection;
  final Future<bool> Function(AccessDuration) onExtend;

  const ExtendDurationBottomSheet({
    super.key,
    required this.connection,
    required this.onExtend,
  });

  /// Displays the extend duration bottom sheet
  static Future<bool?> show(
    BuildContext context, {
    required MentorshipConnection connection,
    required Future<bool> Function(AccessDuration) onExtend,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) =>
          ExtendDurationBottomSheet(connection: connection, onExtend: onExtend),
    );
  }

  @override
  State<ExtendDurationBottomSheet> createState() =>
      _ExtendDurationBottomSheetState();
}

/// Backward compatibility alias
typedef ExtendDurationDialog = ExtendDurationBottomSheet;

class _ExtendDurationBottomSheetState extends State<ExtendDurationBottomSheet> {
  AccessDuration _selectedDuration = AccessDuration.oneMonth;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _selectedDuration = widget.connection.duration;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bgColor = colorScheme.surface;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.4,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: bgColor,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    // Standard Header
                    StandardBottomSheetHeader(
                      title: 'Extend Duration',
                      subtitle: 'Current: ${widget.connection.duration.label}',
                      icon: Icons.timer_outlined,
                      showDragHandle: true,
                      showDivider: true,
                    ),

                    // Duration Options — scrollable
                    Expanded(
                      child: ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                        itemCount: AccessDuration.values.length,
                        itemBuilder: (context, index) {
                          final duration = AccessDuration.values[index];
                          final isSelected = _selectedDuration == duration;
                          final expiresAt = duration.calculateExpiresAt();

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              onTap: () {
                                if (!EntitlementGuard.canSelectMentorshipDuration(
                                  context: context,
                                  duration: duration,
                                )) {
                                  return;
                                }
                                setState(() => _selectedDuration = duration);
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colorScheme.primaryContainer.withValues(
                                          alpha: 0.5,
                                        )
                                      : colorScheme.surfaceContainerHighest
                                            .withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? colorScheme.primary
                                        : colorScheme.outline.withValues(
                                            alpha: 0.15,
                                          ),
                                    width: isSelected ? 2 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      width: 22,
                                      height: 22,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSelected
                                              ? colorScheme.primary
                                              : colorScheme.onSurfaceVariant
                                                    .withValues(alpha: 0.5),
                                          width: 2,
                                        ),
                                        color: isSelected
                                            ? colorScheme.primary
                                            : Colors.transparent,
                                      ),
                                      child: isSelected
                                          ? const Icon(
                                              Icons.check,
                                              size: 14,
                                              color: Colors.white,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(width: 14),
                                    Text(
                                      duration.emoji,
                                      style: const TextStyle(fontSize: 22),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            duration.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: isSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: isSelected
                                                      ? colorScheme.primary
                                                      : null,
                                                ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            expiresAt != null
                                                ? 'Expires: ${MentoringHelpers.formatDate(expiresAt)}'
                                                : 'Never expires',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if ((duration == AccessDuration.sixMonths ||
                                            duration ==
                                                AccessDuration.always) &&
                                        !EntitlementGuard.getEntitlements(
                                          context,
                                        ).hasMentorshipDetailScreens) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.withAlpha(
                                            (255 * 0.2).toInt(),
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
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
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.amber,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ] else if (duration ==
                                        widget.connection.duration) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colorScheme.secondaryContainer
                                              .withValues(alpha: 0.5),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          'Current',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colorScheme.secondary,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),

                    // Footer Actions
                    Divider(
                      height: 1,
                      color: colorScheme.outline.withValues(alpha: 0.15),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context, false),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: _isLoading ? null : _handleExtend,
                              icon: _isLoading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: FuturisticLoadingIndicator(
                                        strokeWidth: 2,
                                        color: colorScheme.onPrimary,
                                      ),
                                    )
                                  : const Icon(Icons.check_circle_outline),
                              label: Text(
                                _isLoading ? 'Extending...' : 'Extend Access',
                              ),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 50),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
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

  Future<void> _handleExtend() async {
    final ent = EntitlementGuard.getEntitlements(context);
    if ((_selectedDuration == AccessDuration.sixMonths ||
            _selectedDuration == AccessDuration.always) &&
        !ent.hasMentorshipDetailScreens) {
      EntitlementGuard.showUpgradePaywall(
        context: context,
        title: 'Long-term Access',
        message:
            'Upgrade to Pro Achiever to unlock 6-month and Unlimited access links.',
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final success = await widget.onExtend(_selectedDuration);

      if (mounted) {
        Navigator.pop(context, success);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}
