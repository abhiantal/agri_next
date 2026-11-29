// lib/features/bucket/message_bubbles/checklist_feedback_view_dialog.dart

import 'package:flutter/foundation.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';

import 'package:time_chart/features/personal/bucket_model/bottom_sheets/checklist_feedback_bottom_sheet.dart';
import 'package:time_chart/features/personal/bucket_model/providers/bucket_provider.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/quality_tier_banner.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

class ChecklistFeedbackViewDialog extends StatelessWidget {
  final String itemId;
  final String bucketId;

  const ChecklistFeedbackViewDialog({
    super.key,
    required this.itemId,
    required this.bucketId,
  });

  static Future<void> show(
    BuildContext context,
    ChecklistItem item,
    BucketModel bucket,
  ) {
    return showDialog(
      context: context,
      builder: (context) =>
          ChecklistFeedbackViewDialog(itemId: item.id, bucketId: bucket.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Consumer<BucketProvider>(
      builder: (context, provider, child) {
        final liveBucket = provider.getById(bucketId);
        if (liveBucket == null) return const SizedBox();

        final liveItem = liveBucket.checklist.firstWhere(
          (i) => i.id == itemId,
          orElse: () => ChecklistItem(id: itemId, task: 'Unknown'),
        );

        // Status-aware accent — this is the single biggest legibility win:
        // a "Posted Chak" task with no data reads completely differently
        // from a completed task with 2 feedbacks.
        final accentColor = liveItem.done
            ? CardColorHelper.getStatusColor('completed')
            : theme.colorScheme.primary;

        String? currentUid;
        try {
          currentUid = Supabase.instance.client.auth.currentUser?.id;
        } catch (_) {
          currentUid = null;
        }
        final isOwner = currentUid != null && liveBucket.userId == currentUid;

        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          clipBehavior: Clip.antiAlias,
          elevation: 8,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 12.0,
            vertical: 24.0,
          ),
          child: Container(
            constraints: BoxConstraints(
              maxWidth: 800,
              maxHeight: MediaQuery.sizeOf(context).height * 0.85,
            ),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Header(
                  accentColor: accentColor,
                  task: liveItem.task,
                  date: liveItem.date,
                  done: liveItem.done,
                ),
                if (liveItem.feedbacks.isNotEmpty || liveItem.points > 0)
                  _SummaryStrip(item: liveItem, accentColor: accentColor),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: _Body(
                      item: liveItem,
                      accentColor: accentColor,
                      isDark: isDark,
                      isWithinActivePeriod:
                          isOwner && liveBucket.isWithinActivePeriod,
                      onAddFeedback: () {
                        if (!isOwner) {
                          AppSnackbar.error('Only the owner can add feedback');
                          return;
                        }
                        final index = liveBucket.checklist.indexWhere(
                          (i) => i.id == liveItem.id,
                        );
                        if (index != -1) {
                          final hostContext = Navigator.of(context).context;
                          Navigator.pop(context); // close view dialog
                          ChecklistFeedbackAddDialog.show(
                            hostContext,
                            liveBucket,
                            liveItem,
                            index,
                          );
                        }
                      },
                    ),
                  ),
                ),
                _Footer(
                  accentColor: accentColor,
                  isWithinActivePeriod:
                      isOwner && liveBucket.isWithinActivePeriod,
                  onAddFeedback: () {
                    if (!isOwner) {
                      AppSnackbar.error('Only the owner can add feedback');
                      return;
                    }
                    final index = liveBucket.checklist.indexWhere(
                      (i) => i.id == liveItem.id,
                    );
                    if (index != -1) {
                      final hostContext = Navigator.of(context).context;
                      Navigator.pop(context); // close view dialog
                      ChecklistFeedbackAddDialog.show(
                        hostContext,
                        liveBucket,
                        liveItem,
                        index,
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ==================== HEADER ====================
class _Header extends StatelessWidget {
  final Color accentColor;
  final String task;
  final DateTime? date;
  final bool done;

  const _Header({
    required this.accentColor,
    required this.task,
    required this.done,
    this.date,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [accentColor, accentColor.withValues(alpha: 0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  done
                      ? Icons.check_circle_rounded
                      : Icons.hourglass_top_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        done ? 'Completed Task' : 'In Progress',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      task,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (date != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.event_available,
                  size: 16,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 6),
                Text(
                  'Completed on ${_formatDate(date!)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return 'Today at ${DateFormat.jm().format(date)}';
    }
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day - 1) {
      return 'Yesterday at ${DateFormat.jm().format(date)}';
    }
    return DateFormat('MMM d, yyyy • h:mm a').format(date);
  }
}

// ==================== SUMMARY STRIP (new) ====================
// A quick "at a glance" row sitting between the header and the scroll body —
// points, feedback count, and verified ratio, so the user doesn't have to
// scroll to understand the state of the task.
class _SummaryStrip extends StatelessWidget {
  final ChecklistItem item;
  final Color accentColor;

  const _SummaryStrip({required this.item, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final verifiedCount = item.feedbacks
        .where((f) => f.isAiVerified ?? false)
        .length;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.35,
        ),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outline.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: Row(
        children: [
          if (item.feedbacks.isNotEmpty)
            _StatChip(
              icon: Icons.comment_rounded,
              label:
                  '${item.feedbacks.length} feedback${item.feedbacks.length == 1 ? '' : 's'}',
              color: theme.colorScheme.secondary,
            ),
          if (item.feedbacks.isNotEmpty) const SizedBox(width: 10),
          if (item.feedbacks.isNotEmpty)
            _StatChip(
              icon: Icons.verified_rounded,
              label: '$verifiedCount/${item.feedbacks.length} verified',
              color: verifiedCount == item.feedbacks.length
                  ? Colors.green
                  : Colors.orange,
            ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _StatChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== BODY ====================
class _Body extends StatelessWidget {
  final ChecklistItem item;
  final Color accentColor;
  final bool isDark;
  final bool isWithinActivePeriod;
  final VoidCallback onAddFeedback;

  const _Body({
    required this.item,
    required this.accentColor,
    required this.isDark,
    required this.isWithinActivePeriod,
    required this.onAddFeedback,
  });

  @override
  Widget build(BuildContext context) {
    if (item.feedbacks.isEmpty && item.points == 0) {
      return Column(
        children: [
          _EmptyState(
            icon: item.done
                ? Icons.task_alt_rounded
                : Icons.pending_actions_rounded,
            title: item.done ? 'Marked done — no notes' : 'Nothing logged yet',
            message: item.done
                ? 'This task was completed without any feedback or media.'
                : 'Once you start working on this task, feedback and points will show up here.',
          ),
          const SizedBox(height: 24),
          if (isWithinActivePeriod)
            OutlinedButton.icon(
              onPressed: onAddFeedback,
              icon: const Icon(Icons.add_comment_rounded, size: 18),
              label: const Text('Add Feedback'),
              style: OutlinedButton.styleFrom(
                foregroundColor: accentColor,
                side: BorderSide(color: accentColor.withValues(alpha: 0.5)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.points > 0) ...[
          _PointsCard(points: item.points, accentColor: accentColor),
          const SizedBox(height: 24),
        ],
        if (item.feedbacks.isNotEmpty) ...[
          _SectionHeader(
            title: 'Feedback History',
            icon: Icons.comment_rounded,
            count: item.feedbacks.length,
            accentColor: accentColor,
          ),
          const SizedBox(height: 14),
          for (int i = 0; i < item.feedbacks.length; i++)
            _FeedbackTimelineEntry(
              index: i,
              isLast: i == item.feedbacks.length - 1,
              feedback: item.feedbacks[i],
              isDark: isDark,
              accentColor: accentColor,
            ),
        ],
      ],
    );
  }
}

// ==================== EMPTY STATE ====================
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 48,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ==================== POINTS CARD ====================
class _PointsCard extends StatelessWidget {
  final int points;
  final Color accentColor;

  const _PointsCard({required this.points, required this.accentColor});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accentColor.withValues(alpha: 0.12),
            accentColor.withValues(alpha: 0.04),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.25),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [accentColor, accentColor.withValues(alpha: 0.8)],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.stars_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Points Earned',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '+$points',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: accentColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        'pts',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: accentColor.withValues(alpha: 0.7),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Icon(
            Icons.emoji_events_outlined,
            color: accentColor.withValues(alpha: 0.3),
            size: 42,
          ),
        ],
      ),
    );
  }
}

// ==================== SECTION HEADER ====================
class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final int count;
  final Color accentColor;

  const _SectionHeader({
    required this.title,
    required this.icon,
    required this.count,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 18, color: accentColor),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        const Spacer(),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.5,
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            count.toString(),
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

// ==================== FEEDBACK TIMELINE ENTRY (new wrapper) ====================
// Wraps each feedback day_feedback_card with a numbered node + connecting line so
// multiple feedbacks read as a chronological trail rather than a flat list.
class _FeedbackTimelineEntry extends StatelessWidget {
  final int index;
  final bool isLast;
  final ChecklistFeedback feedback;
  final bool isDark;
  final Color accentColor;

  const _FeedbackTimelineEntry({
    required this.index,
    required this.isLast,
    required this.feedback,
    required this.isDark,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    Theme.of(context);

    return Stack(
      children: [
        if (!isLast)
          Positioned(
            top: 26,
            bottom: 0,
            left: 12,
            child: Container(
              width: 2,
              color: accentColor.withValues(alpha: 0.15),
            ),
          ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _FeedbackCard(feedback: feedback, isDark: isDark),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ==================== FEEDBACK CARD ====================
class _FeedbackCard extends StatelessWidget {
  final ChecklistFeedback feedback;
  final bool isDark;

  const _FeedbackCard({required this.feedback, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isVerified = feedback.isAiVerified ?? false;
    final statusColor = isVerified ? Colors.green : Colors.orange;
    final mediaUrls = feedback.content.mediaUrls.map((m) => m.url).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: statusColor.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isVerified
                      ? Icons.verified_rounded
                      : Icons.hourglass_empty_rounded,
                  size: 16,
                  color: statusColor,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                isVerified ? 'AI Verified' : 'Awaiting Verification',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.access_time,
                size: 12,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
              ),
              const SizedBox(width: 4),
              Text(
                _formatTimeAgo(feedback.timestamp),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ReadOnlyFeedbackField(
            label: 'Feedback',
            text: feedback.content.feedbackText,
            icon: Icons.comment_rounded,
            accentColor: theme.colorScheme.onSurface,
            fillColor: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.2,
            ),
            borderColor: theme.colorScheme.outline.withValues(alpha: 0.15),
          ),
          if (feedback.aiFeedback != null &&
              feedback.aiFeedback!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ReadOnlyFeedbackField(
              label: 'AI Feedback',
              text: feedback.aiFeedback!,
              icon: Icons.auto_awesome,
              accentColor: theme.colorScheme.primary,
              fillColor: theme.colorScheme.primaryContainer.withValues(
                alpha: 0.15,
              ),
              borderColor: theme.colorScheme.primary.withValues(alpha: 0.25),
            ),
          ],
          if (feedback.content.keyLearnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            _ReadOnlyFeedbackField(
              label: 'Key Learnings',
              text: '• ${feedback.content.keyLearnings.join('\n• ')}',
              icon: Icons.lightbulb_rounded,
              accentColor: theme.colorScheme.secondary,
              fillColor: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.2,
              ),
              borderColor: theme.colorScheme.secondary.withValues(alpha: 0.3),
            ),
          ],
          if (feedback.content.challengesFaced.isNotEmpty) ...[
            const SizedBox(height: 10),
            _ReadOnlyFeedbackField(
              label: 'Challenges Faced',
              text: '• ${feedback.content.challengesFaced.join('\n• ')}',
              icon: Icons.report_problem_rounded,
              accentColor: isDark
                  ? const Color(0xFFFF8A65)
                  : const Color(0xFFBF360C),
              fillColor: Colors.deepOrange.withValues(alpha: 0.12),
              borderColor: Colors.deepOrange.withValues(alpha: 0.3),
            ),
          ],
          if (mediaUrls.isNotEmpty) ...[
            const SizedBox(height: 14),
            _MediaGrid(mediaUrls: mediaUrls),
          ],

          // Feedback Insights
          if (feedback.feedbackInsights != null) ...[
            const SizedBox(height: 12),
            _DialogInsightsWidget(
              insights: feedback.feedbackInsights!,
              isDark: isDark,
            ),
          ],
        ],
      ),
    );
  }

  String _formatTimeAgo(DateTime date) {
    final diff = DateTime.now().difference(date.toLocal());
    if (diff.inDays > 7) return DateFormat('MMM d').format(date);
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes}m ago';
    return 'Just now';
  }
}

class _DialogInsightsWidget extends StatelessWidget {
  final FeedbackInsights insights;
  final bool isDark;
  const _DialogInsightsWidget({required this.insights, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Submission Quality tier banner ────────────────────────────
        QualityTierBanner(quality: insights.submissionQuality),
        const SizedBox(height: 10),
        // ── Quality score chip ────────────────────────────────────────
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: QualityTierBanner.tierColor(
                  insights.submissionQuality,
                ).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: QualityTierBanner.tierColor(
                    insights.submissionQuality,
                  ).withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.analytics_rounded,
                    size: 12,
                    color: QualityTierBanner.tierColor(
                      insights.submissionQuality,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Quality Score: ${insights.qualityScore}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: QualityTierBanner.tierColor(
                        insights.submissionQuality,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        if (insights.specialRecognition != null &&
            insights.specialRecognition!.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ReadOnlyFeedbackField(
            label: 'Special Recognition',
            text: insights.specialRecognition!,
            icon: Icons.military_tech_rounded,
            accentColor: isDark
                ? const Color(0xFF60A5FA)
                : const Color(0xFF1D4ED8),
            borderColor: Colors.blue.withValues(alpha: 0.3),
            fillColor: Colors.blue.withValues(alpha: 0.1),
          ),
        ],
        if (insights.assessment.textQuality.emotion != null &&
            insights.assessment.textQuality.emotion!.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ReadOnlyFeedbackField(
            label: 'Emotion Detected',
            text: insights.assessment.textQuality.emotion!,
            icon: Icons.mood_rounded,
            accentColor: isDark
                ? const Color(0xFFFF8A65)
                : const Color(0xFFBF360C),
            borderColor: Colors.deepOrange.withValues(alpha: 0.3),
            fillColor: Colors.deepOrange.withValues(alpha: 0.1),
          ),
        ],
        if (insights.assessment.textQuality.reflectionQuality != null &&
            insights.assessment.textQuality.reflectionQuality!.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ReadOnlyFeedbackField(
            label: 'Reflection Quality',
            text: insights.assessment.textQuality.reflectionQuality!,
            icon: Icons.psychology_rounded,
            accentColor: isDark
                ? const Color(0xFF818CF8)
                : const Color(0xFF3730A3),
            borderColor: Colors.indigo.withValues(alpha: 0.3),
            fillColor: Colors.indigo.withValues(alpha: 0.1),
          ),
        ],
        if (insights.assessment.textQuality.detailLevel != 'none' &&
            insights.assessment.textQuality.detailLevel.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ReadOnlyFeedbackField(
            label: 'Detail Level',
            text: insights.assessment.textQuality.detailLevel,
            icon: Icons.zoom_in_rounded,
            accentColor: isDark
                ? const Color(0xFF2DD4BF)
                : const Color(0xFF0F766E),
            borderColor: Colors.teal.withValues(alpha: 0.3),
            fillColor: Colors.teal.withValues(alpha: 0.1),
          ),
        ],
      ],
    );
  }
}

/// Controller-free read-only display container for feedback details.
class _ReadOnlyFeedbackField extends StatelessWidget {
  final String label;
  final String text;
  final IconData icon;
  final Color accentColor;
  final Color fillColor;
  final Color borderColor;

  const _ReadOnlyFeedbackField({
    required this.label,
    required this.text,
    required this.icon,
    required this.accentColor,
    required this.fillColor,
    required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: accentColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accentColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==================== MEDIA GRID ====================
class _MediaGrid extends StatefulWidget {
  final List<String> mediaUrls;

  const _MediaGrid({required this.mediaUrls});

  @override
  State<_MediaGrid> createState() => _MediaGridState();
}

class _MediaGridState extends State<_MediaGrid> {
  List<EnhancedMediaFile>? _mediaFiles;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMedia();
  }

  @override
  void didUpdateWidget(covariant _MediaGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.mediaUrls, widget.mediaUrls)) {
      _loadMedia();
    }
  }

  Future<void> _loadMedia() async {
    final files = widget.mediaUrls
        .map(
          (url) => EnhancedMediaFile.fromUrl(
            id: url,
            url: url,
            fileName: url.split('/').last,
          ),
        )
        .toList();

    if (mounted) {
      setState(() {
        _mediaFiles = files;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Container(
        height: 100,
        decoration: BoxDecoration(
          color: Theme.of(
            context,
          ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: FuturisticLoadingIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    if (_mediaFiles == null || _mediaFiles!.isEmpty) {
      return const SizedBox.shrink();
    }

    final studyNoteFiles = _mediaFiles!
        .where(
          (m) =>
              m.type == MediaFileType.document ||
              FeedbackNoteDocumentCard.isStudyNotePdf(m.url),
        )
        .toList();
    final visualMediaFiles = _mediaFiles!
        .where(
          (m) =>
              m.type != MediaFileType.document &&
              !FeedbackNoteDocumentCard.isStudyNotePdf(m.url),
        )
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...studyNoteFiles.map(
          (noteFile) => FeedbackNoteDocumentCard(
            documentUrl: noteFile.url,
            isReadOnly: true,
          ),
        ),
        if (studyNoteFiles.isNotEmpty && visualMediaFiles.isNotEmpty)
          const SizedBox(height: 8),
        if (visualMediaFiles.isNotEmpty)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: EnhancedMediaDisplay(
              mediaFiles: visualMediaFiles,
              config: const MediaDisplayConfig(
                layoutMode: MediaLayoutMode.grid,
                gridColumns: 3,
                mediaBucket: MediaBucket.bucketMedia,
                borderRadius: 10,
                spacing: 6,
                allowDelete: false,
                showFileName: false,
                showFileSize: false,
                showDate: false,
              ),
            ),
          ),
      ],
    );
  }
}

// ==================== FOOTER ====================
class _Footer extends StatelessWidget {
  final Color accentColor;
  final bool isWithinActivePeriod;
  final VoidCallback onAddFeedback;

  const _Footer({
    required this.accentColor,
    required this.isWithinActivePeriod,
    required this.onAddFeedback,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outline.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (isWithinActivePeriod) ...[
            Expanded(
              child: OutlinedButton(
                onPressed: onAddFeedback,
                style: OutlinedButton.styleFrom(
                  foregroundColor: accentColor,
                  side: BorderSide(color: accentColor.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Add Feedback'),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: const Text('Close'),
            ),
          ),
        ],
      ),
    );
  }
}
