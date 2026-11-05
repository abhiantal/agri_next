// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/incoming_request_details_bottom_sheet.dart
// Bottom sheet showing detailed information about an incoming mentoring request
// ============================================================

import 'package:flutter/material.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

import '../models/mentorship_model.dart';
import '../widgets/mentoring_common_widgets.dart';
import '../widgets/mentoring_utils.dart';

/// Bottom sheet showing details of an incoming mentorship request
class IncomingRequestDetailsBottomSheet extends StatelessWidget {
  final MentorshipConnection request;
  final String requesterName;
  final String? requesterAvatar;
  final VoidCallback? onAccept;
  final VoidCallback? onCustomize;
  final VoidCallback? onDecline;

  const IncomingRequestDetailsBottomSheet({
    super.key,
    required this.request,
    required this.requesterName,
    this.requesterAvatar,
    this.onAccept,
    this.onCustomize,
    this.onDecline,
  });

  /// Displays the incoming request details bottom sheet
  static Future<void> show(
    BuildContext context, {
    required MentorshipConnection request,
    required String requesterName,
    String? requesterAvatar,
    VoidCallback? onAccept,
    VoidCallback? onCustomize,
    VoidCallback? onDecline,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => IncomingRequestDetailsBottomSheet(
        request: request,
        requesterName: requesterName,
        requesterAvatar: requesterAvatar,
        onAccept: onAccept,
        onCustomize: onCustomize,
        onDecline: onDecline,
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
      initialChildSize: 0.88,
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
                      title: requesterName,
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundColor: MentoringHelpers.getAvatarColor(
                          requesterName,
                        ),
                        backgroundImage: requesterAvatar != null
                            ? NetworkImage(requesterAvatar!)
                            : null,
                        child: requesterAvatar == null
                            ? Text(
                                MentoringHelpers.getInitials(requesterName),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              )
                            : null,
                      ),
                      badge: RequestStatusBadge(status: request.requestStatus),
                      showDragHandle: true,
                      showDivider: true,
                    ),

                    // Scrollable Content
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
                                size: PermissionChipSize.medium,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _DetailRow(
                              icon: Icons.timer_outlined,
                              title: 'Duration',
                              value: request.duration.label,
                              subtitle: request.duration.description,
                            ),
                            if (request.requestMessage?.isNotEmpty ??
                                false) ...[
                              const SizedBox(height: 16),
                              _DetailRow(
                                icon: Icons.chat_bubble_outline,
                                title: 'Message',
                                value: request.requestMessage!,
                              ),
                            ],
                            const SizedBox(height: 16),
                            _DetailRow(
                              icon: Icons.access_time,
                              title: 'Requested',
                              value: MentoringHelpers.formatTimeAgo(
                                request.requestedAt,
                              ),
                            ),
                            if (request.respondedAt != null) ...[
                              const SizedBox(height: 16),
                              _DetailRow(
                                icon: Icons.done_all,
                                title: 'Responded',
                                value: MentoringHelpers.formatTimeAgo(
                                  request.respondedAt,
                                ),
                              ),
                            ],
                            if (request.responseMessage?.isNotEmpty ??
                                false) ...[
                              const SizedBox(height: 16),
                              _DetailRow(
                                icon: Icons.reply,
                                title: 'Your Response',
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
                      child: _buildActions(context, colorScheme),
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

  Widget _buildActions(BuildContext context, ColorScheme colorScheme) {
    if (onAccept != null || onCustomize != null || onDecline != null) {
      return Row(
        children: [
          if (onDecline != null)
            IconButton(
              onPressed: () {
                Navigator.pop(context);
                onDecline!();
              },
              icon: const Icon(Icons.close),
              style: IconButton.styleFrom(
                backgroundColor: Colors.red.withValues(alpha: 0.1),
                foregroundColor: Colors.red,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          const SizedBox(width: 10),
          if (onCustomize != null)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onCustomize!();
                },
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Customize'),
                style: OutlinedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  minimumSize: const Size(0, 48),
                ),
              ),
            ),
          const SizedBox(width: 10),
          if (onAccept != null)
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  onAccept!();
                },
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Text('Accept'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
