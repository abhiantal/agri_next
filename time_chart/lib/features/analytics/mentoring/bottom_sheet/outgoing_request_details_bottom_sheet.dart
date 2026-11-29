// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/outgoing_request_details_bottom_sheet.dart
// Bottom sheet showing detailed information about an outgoing mentoring request
// ============================================================

import 'package:flutter/material.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

import '../models/mentorship_model.dart';
import '../widgets/mentoring_common_widgets.dart';
import '../widgets/mentoring_utils.dart';

/// Bottom sheet showing details of an outgoing mentorship request
class OutgoingRequestDetailsBottomSheet extends StatelessWidget {
  final MentorshipConnection request;
  final String targetName;
  final String? targetAvatar;
  final VoidCallback? onCancel;
  final VoidCallback? onViewProgress;
  final VoidCallback? onRequestAgain;

  const OutgoingRequestDetailsBottomSheet({
    super.key,
    required this.request,
    required this.targetName,
    this.targetAvatar,
    this.onCancel,
    this.onViewProgress,
    this.onRequestAgain,
  });

  /// Displays the outgoing request details bottom sheet
  static Future<void> show(
    BuildContext context, {
    required MentorshipConnection request,
    required String targetName,
    String? targetAvatar,
    VoidCallback? onCancel,
    VoidCallback? onViewProgress,
    VoidCallback? onRequestAgain,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => OutgoingRequestDetailsBottomSheet(
        request: request,
        targetName: targetName,
        targetAvatar: targetAvatar,
        onCancel: onCancel,
        onViewProgress: onViewProgress,
        onRequestAgain: onRequestAgain,
      ),
    );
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
                      title: targetName,
                      leading: Builder(
                        builder: (context) {
                          final hasAvatar =
                              targetAvatar?.trim().isNotEmpty == true;
                          return CircleAvatar(
                            radius: 20,
                            backgroundColor: MentoringHelpers.getAvatarColor(
                              targetName,
                            ),
                            backgroundImage: hasAvatar
                                ? NetworkImage(targetAvatar!)
                                : null,
                            onBackgroundImageError: hasAvatar
                                ? (_, _) {}
                                : null,
                            child: !hasAvatar
                                ? Text(
                                    MentoringHelpers.getInitials(targetName),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  )
                                : null,
                          );
                        },
                      ),
                      badge: RequestStatusBadge(status: request.requestStatus),
                      showDragHandle: true,
                      showDivider: true,
                    ),

                    // Scrollable Details
                    Expanded(
                      child: SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _DetailRow(
                              icon: Icons.handshake,
                              title: 'Relationship',
                              child: RelationshipBadge(
                                type: request.relationshipType,
                                customLabel: request.relationshipLabel,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _DetailRow(
                              icon: Icons.phone_android,
                              title: 'Screens Requested',
                              child: PermissionChips(
                                screens: request.allowedScreens.screens,
                                size: PermissionChipSize.small,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _DetailRow(
                              icon: Icons.timer_outlined,
                              title: 'Duration',
                              value: request.duration.label,
                              subtitle: request.duration.description,
                            ),
                            const SizedBox(height: 16),
                            _DetailRow(
                              icon: Icons.calendar_today,
                              title: 'Requested On',
                              value: MentoringHelpers.formatDate(
                                request.requestedAt,
                              ),
                            ),
                            if (request.requestMessage?.isNotEmpty ??
                                false) ...[
                              const SizedBox(height: 16),
                              _DetailRow(
                                icon: Icons.chat_bubble_outline,
                                title: 'Your Message',
                                value: request.requestMessage!,
                              ),
                            ],
                            if (request.respondedAt != null) ...[
                              const SizedBox(height: 16),
                              _DetailRow(
                                icon: Icons.done_all,
                                title: 'Responded On',
                                value: MentoringHelpers.formatDate(
                                  request.respondedAt,
                                ),
                              ),
                            ],
                            if (request.responseMessage?.isNotEmpty ??
                                false) ...[
                              const SizedBox(height: 16),
                              _DetailRow(
                                icon: Icons.reply,
                                title: 'Their Response',
                                value: request.responseMessage!,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Actions Footer
                    Divider(
                      height: 1,
                      color: colorScheme.outline.withValues(alpha: 0.15),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                      child: _buildActions(context),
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

  Widget _buildActions(BuildContext context) {
    final roundedShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );

    if (onViewProgress != null) {
      return FilledButton.icon(
        onPressed: () {
          Navigator.pop(context);
          onViewProgress!();
        },
        icon: const Icon(Icons.visibility),
        label: const Text('View Their Progress'),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.green,
          minimumSize: const Size(double.infinity, 52),
          shape: roundedShape,
        ),
      );
    }

    if (onCancel != null) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: roundedShape,
              ),
              child: const Text('Close'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: () {
                Navigator.pop(context);
                onCancel!();
              },
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
                minimumSize: const Size(0, 48),
                shape: roundedShape,
              ),
              child: const Text('Cancel Request'),
            ),
          ),
        ],
      );
    }

    if (onRequestAgain != null) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: roundedShape,
              ),
              child: const Text('Close'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                onRequestAgain!();
              },
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Request Again'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                shape: roundedShape,
              ),
            ),
          ),
        ],
      );
    }

    return OutlinedButton(
      onPressed: () => Navigator.pop(context),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 48),
        shape: roundedShape,
      ),
      child: const Text('Close'),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final String? subtitle;
  final Widget? child;

  const _DetailRow({
    required this.icon,
    required this.title,
    this.value,
    this.subtitle,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 16, color: colorScheme.primary),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              if (child != null)
                child!
              else ...[
                Text(
                  value ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}
