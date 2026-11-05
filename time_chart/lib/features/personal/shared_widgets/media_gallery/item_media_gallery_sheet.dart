// ============================================================
// FILE: lib/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart
// PURPOSE: Unified draggable bottom sheet for viewing all feedback media (images/videos)
//          sorted chronologically by date for Weekly Tasks, Long Goals, and Bucket items.
//          Enhanced with CardColorHelper dynamic gradients & comments_screen draggable height.
// ============================================================

import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart'
    as lg;
import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart'
    as wt;
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DATA MODEL: FeedbackMediaItem
// ─────────────────────────────────────────────────────────────────────────────

class FeedbackMediaItem {
  final String id;
  final String url;
  final String? thumbnailUrl;
  final bool isVideo;
  final DateTime? date;
  final String? title;
  final String? caption;
  final String sourceType;
  final String? sourceId;

  const FeedbackMediaItem({
    required this.id,
    required this.url,
    this.thumbnailUrl,
    this.isVideo = false,
    this.date,
    this.title,
    this.caption,
    required this.sourceType,
    this.sourceId,
  });

  String get formattedDate {
    if (date == null) return '';
    final now = DateTime.now();
    if (date!.year == now.year &&
        date!.month == now.month &&
        date!.day == now.day) {
      return 'Today';
    }
    return DateFormat('MMM d, yyyy').format(date!);
  }

  String get shortDate {
    if (date == null) return '';
    return DateFormat('MMM d').format(date!);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EXTRACTOR UTILITIES
// ─────────────────────────────────────────────────────────────────────────────

class FeedbackMediaExtractor {
  FeedbackMediaExtractor._();

  static bool _isVideoUrl(String? type, String url) {
    if (type != null && type.toLowerCase().contains('video')) return true;
    final clean = url.split('?').first.toLowerCase();
    return clean.endsWith('.mp4') ||
        clean.endsWith('.mov') ||
        clean.endsWith('.m4v') ||
        clean.endsWith('.webm') ||
        clean.endsWith('.avi') ||
        clean.endsWith('.mkv') ||
        clean.endsWith('.3gp');
  }

  static List<FeedbackMediaItem> extractFromWeekTask(wt.WeekTaskModel task) {
    final List<FeedbackMediaItem> items = [];
    final dailyList = task.dailyProgress;

    for (final daily in dailyList) {
      DateTime? feedbackDt;
      if (daily.scheduledDate != null && daily.scheduledDate!.isNotEmpty) {
        feedbackDt = DateTime.tryParse(daily.scheduledDate!);
      }
      if (feedbackDt == null &&
          daily.feedbackTimestamps != null &&
          daily.feedbackTimestamps!.isNotEmpty) {
        feedbackDt = DateTime.tryParse(daily.feedbackTimestamps!.first);
      }

      final mediaList = daily.content?.mediaUrls ?? [];
      for (int i = 0; i < mediaList.length; i++) {
        final m = mediaList[i];
        final rawUrl = m.url;
        if (rawUrl == null || rawUrl.isEmpty) continue;

        final isVid = _isVideoUrl(m.type, rawUrl);

        items.add(
          FeedbackMediaItem(
            id: 'week_task_${task.id}_${daily.dayId}_$i',
            url: rawUrl,
            thumbnailUrl: null,
            isVideo: isVid,
            date: feedbackDt,
            title:
                daily.dayOfWeek ??
                task.safeAboutTask.taskName ??
                'Task Check-in',
            caption: daily.content?.feedbackText,
            sourceType: 'weekly_task',
            sourceId: task.id,
          ),
        );
      }
    }

    items.sort((a, b) {
      if (a.date == null && b.date == null) return 0;
      if (a.date == null) return 1;
      if (b.date == null) return -1;
      return b.date!.compareTo(a.date!); // Newest first
    });

    return items;
  }

  static List<FeedbackMediaItem> extractFromLongGoal(lg.LongGoalModel goal) {
    final List<FeedbackMediaItem> items = [];
    final logs = goal.feedback?.weeklyLogs ?? [];

    for (final log in logs) {
      final dailyList = log.dailyFeedbacks ?? [];
      for (final daily in dailyList) {
        DateTime? feedbackDt;
        if (daily.feedbackDate != null && daily.feedbackDate!.isNotEmpty) {
          feedbackDt = DateTime.tryParse(daily.feedbackDate!);
        } else if (daily.scheduledDate != null &&
            daily.scheduledDate!.isNotEmpty) {
          feedbackDt = DateTime.tryParse(daily.scheduledDate!);
        }

        final mediaList = daily.content?.mediaUrls ?? [];
        for (int i = 0; i < mediaList.length; i++) {
          final m = mediaList[i];
          final rawUrl = m.url;
          if (rawUrl == null || rawUrl.isEmpty) continue;

          final isVid = _isVideoUrl(m.type, rawUrl);

          items.add(
            FeedbackMediaItem(
              id: 'long_goal_${goal.id}_${daily.dayId}_$i',
              url: rawUrl,
              thumbnailUrl: null,
              isVideo: isVid,
              date: feedbackDt,
              title: daily.dayOfWeek ?? goal.title ?? 'Goal Check-in',
              caption: daily.content?.feedbackText,
              sourceType: 'long_goal',
              sourceId: goal.id,
            ),
          );
        }
      }
    }

    items.sort((a, b) {
      if (a.date == null && b.date == null) return 0;
      if (a.date == null) return 1;
      if (b.date == null) return -1;
      return b.date!.compareTo(a.date!); // Newest first
    });

    return items;
  }

  static List<FeedbackMediaItem> extractFromBucket(BucketModel bucket) {
    final List<FeedbackMediaItem> items = [];
    final checklist = bucket.checklist;

    for (final checkItem in checklist) {
      for (final fb in checkItem.feedbacks) {
        DateTime? feedbackDt = fb.timestamp;

        final mediaList = fb.content.mediaUrls;
        for (int i = 0; i < mediaList.length; i++) {
          final m = mediaList[i];
          final rawUrl = m.url;
          if (rawUrl.isEmpty) continue;

          final isVid = _isVideoUrl(m.type, rawUrl);

          items.add(
            FeedbackMediaItem(
              id: 'bucket_${bucket.id}_${checkItem.id}_$i',
              url: rawUrl,
              thumbnailUrl: null,
              isVideo: isVid,
              date: feedbackDt,
              title: checkItem.task.isNotEmpty ? checkItem.task : bucket.title,
              caption: fb.content.feedbackText,
              sourceType: 'bucket',
              sourceId: bucket.id,
            ),
          );
        }
      }
    }

    items.sort((a, b) {
      if (a.date == null && b.date == null) return 0;
      if (a.date == null) return 1;
      if (b.date == null) return -1;
      return b.date!.compareTo(a.date!); // Newest first
    });

    return items;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// BOTTOM SHEET WIDGET: ItemMediaGallerySheet
// ─────────────────────────────────────────────────────────────────────────────

class ItemMediaGallerySheet extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData leadingIcon;
  final Color themeColor;
  final List<Color>? gradientColors;
  final String? priority;
  final String? status;
  final int? progress;
  final List<FeedbackMediaItem> mediaItems;
  final ScrollController? scrollController;

  const ItemMediaGallerySheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.leadingIcon,
    required this.themeColor,
    this.gradientColors,
    this.priority,
    this.status,
    this.progress,
    required this.mediaItems,
    this.scrollController,
  });

  /// Presents the bottom sheet modal for a Weekly Task, Long Goal, or Bucket item.
  /// Supports dynamic expandable height (drag up/down) just like comments_screen.dart.
  static Future<void> show(
    BuildContext context, {
    wt.WeekTaskModel? weekTask,
    lg.LongGoalModel? longGoal,
    BucketModel? bucket,
    String? customTitle,
    String? customSubtitle,
    List<FeedbackMediaItem>? customItems,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    List<FeedbackMediaItem> items = customItems ?? [];
    String title = customTitle ?? 'Media Gallery';
    String subtitle = customSubtitle ?? '';
    IconData icon = Icons.photo_library_outlined;
    List<Color> gradientColors = [];
    Color primaryColor = Theme.of(context).colorScheme.primary;
    String? priority;
    String? status;
    int? progress;

    if (weekTask != null) {
      title = weekTask.safeAboutTask.taskName ?? 'Weekly Task Gallery';
      items = FeedbackMediaExtractor.extractFromWeekTask(weekTask);
      icon = Icons.calendar_today_rounded;
      priority = weekTask.indicators?.priority;
      status = weekTask.indicators?.status;
      progress = weekTask.metadata?.progress;

      gradientColors = weekTask.getCardGradient(isDarkMode: isDark);
      primaryColor = gradientColors.isNotEmpty
          ? gradientColors.first
          : const Color(0xFF4FACFE);
    } else if (longGoal != null) {
      title = longGoal.title ?? 'Goal Gallery';
      items = FeedbackMediaExtractor.extractFromLongGoal(longGoal);
      icon = Icons.star_rounded;
      priority = longGoal.indicators?.priority;
      status = longGoal.indicators?.status;
      progress = longGoal.overallProgress.round();

      gradientColors = longGoal.getCardGradient(isDarkMode: isDark);
      primaryColor = gradientColors.isNotEmpty
          ? gradientColors.first
          : const Color(0xFFFF9900);
    } else if (bucket != null) {
      title = bucket.title;
      items = FeedbackMediaExtractor.extractFromBucket(bucket);
      icon = Icons.explore_rounded;
      priority = bucket.metadata.priority;
      status = bucket.status;
      progress = bucket.metadata.progress.round();

      gradientColors = bucket.getCardGradient(isDarkMode: isDark);
      primaryColor = CardColorHelper.getBucketColor(
        bucket.bucketId.isNotEmpty ? bucket.bucketId : bucket.id,
      );
    } else {
      gradientColors = [primaryColor, primaryColor.withValues(alpha: 0.7)];
    }

    final photoCount = items.where((e) => !e.isVideo).length;
    final videoCount = items.where((e) => e.isVideo).length;
    if (subtitle.isEmpty) {
      subtitle = items.isEmpty
          ? 'No media uploaded'
          : '${photoCount > 0 ? '$photoCount Photos' : ''}${photoCount > 0 && videoCount > 0 ? ', ' : ''}${videoCount > 0 ? '$videoCount Videos' : ''} • Sorted by date';
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          expand: false,
          builder: (context, sheetController) {
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              child: Material(
                color: isDark
                    ? Colors.black
                    : Theme.of(context).scaffoldBackgroundColor,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: SafeArea(
                    top: false,
                    child: ItemMediaGallerySheet(
                      title: title,
                      subtitle: subtitle,
                      leadingIcon: icon,
                      themeColor: primaryColor,
                      gradientColors: gradientColors,
                      priority: priority,
                      status: status,
                      progress: progress,
                      mediaItems: items,
                      scrollController: sheetController,
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openFullScreenViewer(BuildContext context, int initialIndex) {
    HapticFeedback.selectionClick();
    final enhancedFiles = mediaItems.map((m) {
      final isLocal =
          !m.url.startsWith('http') &&
          (m.url.startsWith('/') ||
              m.url.startsWith('file://') ||
              (m.url.length > 2 && m.url[1] == ':'));

      return EnhancedMediaFile(
        id: m.id,
        url: m.url,
        type: m.isVideo ? MediaFileType.video : MediaFileType.image,
        isLocal: isLocal,
        thumbnailUrl: m.thumbnailUrl,
        uploadedAt: m.date ?? DateTime.now(),
      );
    }).toList();

    final selectedItem = mediaItems.length > initialIndex
        ? mediaItems[initialIndex]
        : null;
    MediaBucket bucket = MediaBucket.weeklyTaskMedia;
    if (selectedItem != null) {
      if (selectedItem.sourceType == 'week_task') {
        bucket = MediaBucket.weeklyTaskMedia;
      } else if (selectedItem.sourceType == 'long_goal') {
        bucket = MediaBucket.longGoalsMedia;
      } else if (selectedItem.sourceType == 'bucket') {
        bucket = MediaBucket.bucketMedia;
      }
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullScreenMediaViewer(
          mediaFiles: enhancedFiles,
          initialIndex: initialIndex,
          config: MediaDisplayConfig(
            layoutMode: MediaLayoutMode.single,
            showDate: true,
            allowFullScreen: true,
            allowDelete: false,
            transparentBackground: false,
            mediaBucket: bucket,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final effectiveGradients =
        (gradientColors != null && gradientColors!.isNotEmpty)
        ? gradientColors!
        : [themeColor, themeColor.withValues(alpha: 0.7)];
    final primaryAccent = effectiveGradients.first;

    return Container(
      color: theme.colorScheme.surface,
      child: CustomScrollView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        slivers: [
          StandardBottomSheetHeader.sliver(
            title: title,
            subtitle: 'Media & memories gallery',
            icon: Icons.photo_library_rounded,
            showDragHandle: true,
          ),

          // ── ITEM SUMMARY CARD (with gradient, icon, subtitle & badges) ──
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF141414)
                    : theme.colorScheme.surface,
                gradient: LinearGradient(
                  colors: isDark
                      ? [
                          effectiveGradients.first.withValues(alpha: 0.20),
                          effectiveGradients.last.withValues(alpha: 0.06),
                        ]
                      : [
                          effectiveGradients.first.withValues(alpha: 0.14),
                          effectiveGradients.last.withValues(alpha: 0.04),
                        ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : primaryAccent.withValues(alpha: 0.20),
                  width: 1.0,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: effectiveGradients,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: primaryAccent.withValues(alpha: 0.3),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Icon(leadingIcon, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black87,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (status != null ||
                            priority != null ||
                            progress != null) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (status != null && status!.isNotEmpty)
                                _buildBadge(
                                  label: status!.toUpperCase(),
                                  color: CardColorHelper.getStatusColor(
                                    status,
                                  ),
                                ),
                              if (priority != null && priority!.isNotEmpty)
                                _buildBadge(
                                  label: priority!.toUpperCase(),
                                  color: CardColorHelper.getPriorityColor(
                                    priority,
                                  ),
                                ),
                              if (progress != null)
                                _buildBadge(
                                  label: '$progress%',
                                  color: CardColorHelper.getProgressColor(
                                    progress,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── CONTENT: EMPTY STATE OR MEDIA GRID ──
          if (mediaItems.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(
                context,
                primaryAccent,
                effectiveGradients,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(4),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 3,
                  mainAxisSpacing: 3,
                  childAspectRatio: context.responsive(
                    standard: 1.0,
                    compact: 0.95,
                    tablet: 1.1,
                  ),
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = mediaItems[index];
                  return _buildMediaTile(context, item, index);
                }, childCount: mediaItems.length),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBadge({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 0.8),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            color: color,
            fontSize: 9.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    Color primaryAccent,
    List<Color> effectiveGradients,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(26),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    effectiveGradients.first.withValues(alpha: 0.15),
                    effectiveGradients.last.withValues(alpha: 0.05),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: primaryAccent.withValues(alpha: 0.25),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.photo_library_outlined,
                size: 54,
                color: primaryAccent,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No Feedback Media Yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Photos and videos added during daily feedbacks and check-ins will automatically appear here as a gallery.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.4,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaTile(
    BuildContext context,
    FeedbackMediaItem item,
    int index,
  ) {
    final rawDisplayUrl =
        (item.thumbnailUrl != null && item.thumbnailUrl!.isNotEmpty)
        ? item.thumbnailUrl!
        : item.url;

    MediaBucket bucket = MediaBucket.weeklyTaskMedia;
    if (item.sourceType == 'week_task') {
      bucket = MediaBucket.weeklyTaskMedia;
    } else if (item.sourceType == 'long_goal') {
      bucket = MediaBucket.longGoalsMedia;
    } else if (item.sourceType == 'bucket') {
      bucket = MediaBucket.bucketMedia;
    }

    return GestureDetector(
      onTap: () => _openFullScreenViewer(context, index),
      child: FutureBuilder<String?>(
        future: UniversalMediaService().resolveUrl(rawDisplayUrl, bucket),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Container(
              color: Colors.grey.withValues(alpha: 0.2),
              child: const Icon(
                Icons.broken_image_outlined,
                color: Colors.grey,
              ),
            );
          }
          final resolvedUrl = snapshot.data ?? rawDisplayUrl;
          final isHttp = resolvedUrl.startsWith('http');
          final isLocal =
              !isHttp &&
              (resolvedUrl.startsWith('/') ||
                  resolvedUrl.startsWith('file:') ||
                  (resolvedUrl.length > 2 && resolvedUrl[1] == ':'));

          Widget mediaContent;
          if (snapshot.connectionState == ConnectionState.waiting) {
            mediaContent = Container(
              color: Colors.grey.withValues(alpha: 0.15),
              child: const Center(
                child: FuturisticLoadingIndicator(radius: 12),
              ),
            );
          } else if (item.isVideo) {
            mediaContent = _GalleryVideoThumbnailTile(
              videoPathOrUrl: resolvedUrl,
              isLocal: isLocal,
              thumbnailUrl: item.thumbnailUrl,
            );
          } else if (isLocal) {
            final cleanPath = resolvedUrl.startsWith('file://')
                ? resolvedUrl.substring(7)
                : resolvedUrl;
            final file = File(cleanPath);
            if (file.existsSync() && file.lengthSync() > 0) {
              mediaContent = Image.file(
                file,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: Colors.grey.withValues(alpha: 0.2),
                  child: const Icon(
                    Icons.broken_image_outlined,
                    size: 24,
                    color: Colors.grey,
                  ),
                ),
              );
            } else {
              mediaContent = Container(
                color: Colors.grey.withValues(alpha: 0.2),
                child: const Icon(
                  Icons.broken_image_outlined,
                  size: 24,
                  color: Colors.grey,
                ),
              );
            }
          } else if (isHttp) {
            mediaContent = CachedNetworkImage(
              imageUrl: resolvedUrl,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(
                color: Colors.grey.withValues(alpha: 0.15),
                child: const Center(
                  child: FuturisticLoadingIndicator(radius: 12),
                ),
              ),
              errorWidget: (context, url, error) => Container(
                color: Colors.grey.withValues(alpha: 0.2),
                child: const Icon(
                  Icons.broken_image_outlined,
                  size: 24,
                  color: Colors.grey,
                ),
              ),
            );
          } else {
            // Relative storage path or offline un-prefixed path
            final cleanPath = resolvedUrl.startsWith('file://')
                ? resolvedUrl.substring(7)
                : resolvedUrl;
            final file = File(cleanPath);
            if (file.existsSync() && file.lengthSync() > 0) {
              mediaContent = Image.file(file, fit: BoxFit.cover);
            } else {
              mediaContent = Container(
                color: Colors.grey.withValues(alpha: 0.2),
                child: const Icon(
                  Icons.broken_image_outlined,
                  size: 24,
                  color: Colors.grey,
                ),
              );
            }
          }

          return Stack(
            fit: StackFit.expand,
            children: [
              // Image / Video Thumbnail
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: mediaContent,
              ),

              // Dark gradient overlay for bottom label
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: 32,
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(4),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.75),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),

              // Date tag on bottom left
              if (item.shortDate.isNotEmpty)
                Positioned(
                  left: 5,
                  bottom: 4,
                  child: Text(
                    item.shortDate,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                    ),
                  ),
                ),

              // Video Play Badge on Top Right
              if (item.isVideo)
                Positioned(
                  top: 5,
                  right: 5,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// VIDEO THUMBNAIL TILE: High Performance Video Preview
// ─────────────────────────────────────────────────────────────────────────────

class _GalleryVideoThumbnailTile extends StatefulWidget {
  final String videoPathOrUrl;
  final bool isLocal;
  final String? thumbnailUrl;

  const _GalleryVideoThumbnailTile({
    required this.videoPathOrUrl,
    required this.isLocal,
    this.thumbnailUrl,
  });

  @override
  State<_GalleryVideoThumbnailTile> createState() =>
      _GalleryVideoThumbnailTileState();
}

class _GalleryVideoThumbnailTileState
    extends State<_GalleryVideoThumbnailTile> {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _setupVideo();
  }

  @override
  void didUpdateWidget(_GalleryVideoThumbnailTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPathOrUrl != widget.videoPathOrUrl ||
        oldWidget.isLocal != widget.isLocal) {
      _controller?.dispose();
      _controller = null;
      _initialized = false;
      _hasError = false;
      _setupVideo();
    }
  }

  void _setupVideo() {
    if (widget.thumbnailUrl != null && widget.thumbnailUrl!.isNotEmpty) {
      return;
    }

    try {
      final rawPath = widget.videoPathOrUrl;
      final cleanPath = rawPath.startsWith('file://')
          ? Uri.parse(rawPath).toFilePath()
          : rawPath;

      if (widget.isLocal ||
          cleanPath.startsWith('/') ||
          (cleanPath.length >= 3 && cleanPath[1] == ':')) {
        final file = File(cleanPath);
        if (!file.existsSync() || file.lengthSync() == 0) {
          setState(() => _hasError = true);
          return;
        }
        _controller = VideoPlayerController.file(file);
      } else {
        _controller = VideoPlayerController.networkUrl(Uri.parse(rawPath));
      }

      _controller!
          .initialize()
          .then((_) {
            if (mounted) setState(() => _initialized = true);
          })
          .catchError((e) {
            logE('Error initializing gallery video thumbnail', error: e);
            if (mounted) setState(() => _hasError = true);
          });
    } catch (e) {
      logE('Error setting up gallery video thumbnail', error: e);
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.thumbnailUrl != null && widget.thumbnailUrl!.isNotEmpty) {
      final thumb = widget.thumbnailUrl!;
      final isThumbHttp = thumb.startsWith('http');
      if (isThumbHttp) {
        return CachedNetworkImage(
          imageUrl: thumb,
          fit: BoxFit.cover,
          placeholder: (_, _) => Container(color: Colors.black26),
          errorWidget: (_, _, _) => _buildPlaceholder(),
        );
      } else {
        final cleanThumb = thumb.startsWith('file://')
            ? thumb.substring(7)
            : thumb;
        final file = File(cleanThumb);
        if (file.existsSync() && file.lengthSync() > 0) {
          return Image.file(file, fit: BoxFit.cover);
        }
      }
    }

    if (_initialized && _controller != null) {
      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: _controller!.value.size.width,
          height: _controller!.value.size.height,
          child: VideoPlayer(_controller!),
        ),
      );
    }

    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
        ),
      ),
      child: Center(
        child: _hasError
            ? const Icon(
                Icons.videocam_rounded,
                size: 28,
                color: Colors.white70,
              )
            : const FuturisticLoadingIndicator(radius: 10),
      ),
    );
  }
}
