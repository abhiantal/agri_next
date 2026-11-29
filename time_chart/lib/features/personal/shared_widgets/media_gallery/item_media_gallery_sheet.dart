// ============================================================
// FILE: lib/features/personal/shared_widgets/media_gallery/item_media_gallery_sheet.dart
// PURPOSE: Unified draggable bottom sheet for viewing all feedback media (images/videos)
//          sorted chronologically by date for Weekly Tasks, Long Goals, and Bucket items.
//          Enhanced with CardColorHelper dynamic gradients & comments_screen draggable height.
// ============================================================

import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';
import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/study_note_read_only_viewer.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart'
    as dt;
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
  final MediaFileType mediaType;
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
    MediaFileType? mediaType,
    this.isVideo = false,
    this.date,
    this.title,
    this.caption,
    required this.sourceType,
    this.sourceId,
  }) : mediaType = mediaType ??
            (isVideo ? MediaFileType.video : MediaFileType.image);

  bool get isDocument =>
      mediaType == MediaFileType.document ||
      StudyNoteMediaHelper.isStudyNotePdf(url);

  bool get isAudio => mediaType == MediaFileType.audio;

  bool get isImage =>
      !isVideo && !isDocument && !isAudio;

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

  static MediaFileType _detectMediaType(String? type, String url) {
    final lowerType = type?.toLowerCase() ?? '';
    if (StudyNoteMediaHelper.isStudyNotePdf(url) ||
        lowerType == 'document' ||
        lowerType == 'pdf' ||
        lowerType == 'note') {
      return MediaFileType.document;
    }
    if (lowerType.contains('video')) return MediaFileType.video;
    if (lowerType.contains('audio')) return MediaFileType.audio;
    final clean = url.split('?').first.toLowerCase();
    if (clean.endsWith('.mp4') ||
        clean.endsWith('.mov') ||
        clean.endsWith('.m4v') ||
        clean.endsWith('.webm') ||
        clean.endsWith('.avi') ||
        clean.endsWith('.mkv') ||
        clean.endsWith('.3gp')) {
      return MediaFileType.video;
    }
    if (clean.endsWith('.mp3') ||
        clean.endsWith('.wav') ||
        clean.endsWith('.aac') ||
        clean.endsWith('.flac') ||
        clean.endsWith('.ogg') ||
        clean.endsWith('.m4a') ||
        clean.endsWith('.opus')) {
      return MediaFileType.audio;
    }
    return MediaFileType.image;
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

        final mediaType = _detectMediaType(m.type, rawUrl);

        items.add(
          FeedbackMediaItem(
            id: 'week_task_${task.id}_${daily.dayId}_$i',
            url: rawUrl,
            thumbnailUrl: null,
            mediaType: mediaType,
            isVideo: mediaType == MediaFileType.video,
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

          final mediaType = _detectMediaType(m.type, rawUrl);

          items.add(
            FeedbackMediaItem(
              id: 'long_goal_${goal.id}_${daily.dayId}_$i',
              url: rawUrl,
              thumbnailUrl: null,
              mediaType: mediaType,
              isVideo: mediaType == MediaFileType.video,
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

          final mediaType = _detectMediaType(m.type, rawUrl);

          items.add(
            FeedbackMediaItem(
              id: 'bucket_${bucket.id}_${checkItem.id}_$i',
              url: rawUrl,
              thumbnailUrl: null,
              mediaType: mediaType,
              isVideo: mediaType == MediaFileType.video,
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

  static List<FeedbackMediaItem> extractFromDayTask(dt.DayTaskModel task) {
    final List<FeedbackMediaItem> items = [];
    final seenUrls = <String>{};

    final bannerUrl = task.aboutTask.mediaUrl;
    if (bannerUrl != null && bannerUrl.isNotEmpty) {
      seenUrls.add(bannerUrl);
      final mediaType = _detectMediaType(null, bannerUrl);
      items.add(
        FeedbackMediaItem(
          id: 'day_task_${task.id}_banner',
          url: bannerUrl,
          mediaType: mediaType,
          isVideo: mediaType == MediaFileType.video,
          date: task.scheduledDate,
          title: task.aboutTask.taskName,
          caption: task.aboutTask.taskDescription,
          sourceType: 'daily_task',
          sourceId: task.id,
        ),
      );
    }

    for (final fb in task.feedback.comments.items) {
      final fbDate = DateTime.tryParse(fb.timestamp) ?? task.scheduledDate;
      for (int i = 0; i < fb.mediaUrls.length; i++) {
        final rawUrl = fb.mediaUrls[i];
        if (rawUrl.isEmpty || !seenUrls.add(rawUrl)) continue;
        final mediaType = _detectMediaType(null, rawUrl);
        items.add(
          FeedbackMediaItem(
            id: 'day_task_${task.id}_${fb.feedbackNumber}_$i',
            url: rawUrl,
            mediaType: mediaType,
            isVideo: mediaType == MediaFileType.video,
            date: fbDate,
            title: task.aboutTask.taskName,
            caption: fb.text,
            sourceType: 'daily_task',
            sourceId: task.id,
          ),
        );
      }
    }

    items.sort((a, b) {
      if (a.date == null && b.date == null) return 0;
      if (a.date == null) return 1;
      if (b.date == null) return -1;
      return b.date!.compareTo(a.date!);
    });
    return items;
  }

  static List<FeedbackMediaItem> extractFromDiaryEntry(DiaryEntryModel entry) {
    final List<FeedbackMediaItem> items = [];
    final attachments = entry.attachments ?? const [];
    for (int i = 0; i < attachments.length; i++) {
      final att = attachments[i];
      if (att.url.isEmpty) continue;
      final mediaType = _detectMediaType(att.type, att.url);
      items.add(
        FeedbackMediaItem(
          id: 'diary_${entry.id}_$i',
          url: att.url,
          mediaType: mediaType,
          isVideo: mediaType == MediaFileType.video,
          date: entry.entryDate,
          title: (entry.title?.isNotEmpty ?? false)
              ? entry.title
              : 'Diary Memory',
          caption: entry.content?.feedbackText,
          sourceType: 'diary',
          sourceId: entry.id,
        ),
      );
    }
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
    dt.DayTaskModel? dayTask,
    wt.WeekTaskModel? weekTask,
    lg.LongGoalModel? longGoal,
    BucketModel? bucket,
    DiaryEntryModel? diaryEntry,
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

    if (dayTask != null) {
      title = dayTask.aboutTask.taskName;
      items = FeedbackMediaExtractor.extractFromDayTask(dayTask);
      icon = Icons.check_circle_outline_rounded;
      priority = dayTask.indicators.priority;
      status = dayTask.calculateStatus();
      progress = dayTask.metadata.progress;

      gradientColors = dayTask.getCardGradient(isDarkMode: isDark);
      primaryColor = gradientColors.isNotEmpty
          ? gradientColors.first
          : const Color(0xFF4FACFE);
    } else if (diaryEntry != null) {
      title = (diaryEntry.title?.isNotEmpty ?? false)
          ? diaryEntry.title!
          : DateFormat('MMM d, yyyy').format(diaryEntry.entryDate);
      items = FeedbackMediaExtractor.extractFromDiaryEntry(diaryEntry);
      icon = Icons.auto_stories_rounded;
      priority = diaryEntry.mood?.label;
      status = 'logged';
      primaryColor = Theme.of(context).colorScheme.primary;
      gradientColors = [primaryColor, primaryColor.withValues(alpha: 0.7)];
    } else if (weekTask != null) {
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

    final photoCount = items.where((e) => e.isImage).length;
    final videoCount = items.where((e) => e.isVideo).length;
    final noteCount = items.where((e) => e.isDocument).length;
    final audioCount = items.where((e) => e.isAudio).length;
    final summaryParts = <String>[
      if (photoCount > 0) '$photoCount ${photoCount == 1 ? 'Photo' : 'Photos'}',
      if (videoCount > 0) '$videoCount ${videoCount == 1 ? 'Video' : 'Videos'}',
      if (noteCount > 0)
        '$noteCount ${noteCount == 1 ? 'Study Note' : 'Study Notes'}',
      if (audioCount > 0) '$audioCount Audio',
    ];
    if (subtitle.isEmpty) {
      subtitle = summaryParts.isEmpty
          ? 'No media uploaded'
          : '${summaryParts.join(', ')} • Sorted by date';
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

  MediaBucket _bucketForSourceType(String? sourceType) {
    switch (sourceType) {
      case 'day_task':
      case 'daily_task':
        return MediaBucket.dailyTaskMedia;
      case 'diary':
        return MediaBucket.diaryMedia;
      case 'long_goal':
        return MediaBucket.longGoalsMedia;
      case 'bucket':
        return MediaBucket.bucketMedia;
      case 'weekly_task':
      case 'week_task':
      default:
        return MediaBucket.weeklyTaskMedia;
    }
  }

  void _openFullScreenViewer(BuildContext context, int initialIndex) {
    HapticFeedback.selectionClick();
    final selectedItem = mediaItems.length > initialIndex
        ? mediaItems[initialIndex]
        : null;

    // Study Note / PDF items always open directly in the dedicated Read-Only Viewer
    if (selectedItem != null && selectedItem.isDocument) {
      StudyNoteReadOnlyViewerScreen.show(
        context,
        documentUrl: selectedItem.url,
        title: selectedItem.title,
        attachedDate: selectedItem.date,
      );
      return;
    }

    final enhancedFiles = mediaItems.map((m) {
      final isLocal =
          !m.url.startsWith('http') &&
          (m.url.startsWith('/') ||
              m.url.startsWith('file://') ||
              (m.url.length > 2 && m.url[1] == ':'));

      return EnhancedMediaFile(
        id: m.id,
        url: m.url,
        type: m.isDocument
            ? MediaFileType.document
            : (m.isVideo
                  ? MediaFileType.video
                  : (m.isAudio ? MediaFileType.audio : MediaFileType.image)),
        fileName: StudyNoteMediaHelper.cleanMediaPath(
          m.url,
        ).split(RegExp(r'[/\\]')).last,
        isLocal: isLocal,
        thumbnailUrl: m.thumbnailUrl,
        uploadedAt: m.date ?? DateTime.now(),
      );
    }).toList();

    final bucket = selectedItem != null
        ? StudyNoteMediaHelper.resolveEffectiveBucket(
            selectedItem.url,
            _bucketForSourceType(selectedItem.sourceType),
          )
        : _bucketForSourceType(null);
    final config = MediaDisplayConfig(
      layoutMode: MediaLayoutMode.single,
      showDate: true,
      allowFullScreen: true,
      allowDelete: false,
      transparentBackground: false,
      mediaBucket: bucket,
    );

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.pushNamed(
        'fullScreenMedia',
        extra: {
          'mediaFiles': enhancedFiles,
          'initialIndex': initialIndex,
          'config': config,
        },
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullScreenMediaViewer(
          mediaFiles: enhancedFiles,
          initialIndex: initialIndex,
          config: config,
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
                                  color: CardColorHelper.getStatusColor(status),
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

    final bucket = StudyNoteMediaHelper.resolveEffectiveBucket(
      rawDisplayUrl,
      _bucketForSourceType(item.sourceType),
    )!;
    return _MemoizedResolvedMediaTile(
      rawDisplayUrl: rawDisplayUrl,
      bucket: bucket,
      item: item,
      onTap: () => _openFullScreenViewer(context, index),
      contentBuilder: (context, resolvedUrl, isLoading) =>
          _buildTileContent(context, item, resolvedUrl, isLoading),
    );
  }

  Widget _buildTileContent(
    BuildContext context,
    FeedbackMediaItem item,
    String resolvedUrl,
    bool isLoading,
  ) {
    final isHttp = resolvedUrl.startsWith('http');
    final isLocal =
        !isHttp &&
        (resolvedUrl.startsWith('/') ||
            resolvedUrl.startsWith('file:') ||
            (resolvedUrl.length > 2 && resolvedUrl[1] == ':'));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    Widget mediaContent;
    if (item.isDocument) {
      mediaContent = Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colorScheme.surface,
              colorScheme.surfaceContainerHighest,
            ],
          ),
        ),
        padding: const EdgeInsets.all(8),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Icon(
                    Icons.picture_as_pdf_rounded,
                    size: 28,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'STUDY NOTE',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: colorScheme.onSecondaryContainer,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                if (item.title != null && item.title!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 88,
                    child: Text(
                      item.title!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    } else if (item.isAudio) {
      mediaContent = Container(
        color: Colors.deepPurple.withValues(alpha: 0.16),
        child: const Center(
          child: Icon(
            Icons.audiotrack_rounded,
            size: 32,
            color: Colors.deepPurpleAccent,
          ),
        ),
      );
    } else if (isLoading) {
      mediaContent = Container(
        color: Colors.grey.withValues(alpha: 0.15),
        child: const Center(child: FuturisticLoadingIndicator(radius: 12)),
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
          child: const Center(child: FuturisticLoadingIndicator(radius: 12)),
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
        ClipRRect(borderRadius: BorderRadius.circular(4), child: mediaContent),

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
          _hasError = true;
          return;
        }
        _controller = VideoPlayerController.file(file);
      } else {
        final uri = Uri.tryParse(rawPath);
        if (uri == null || !uri.hasScheme) {
          _hasError = true;
          return;
        }
        _controller = VideoPlayerController.networkUrl(uri);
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

class _MemoizedResolvedMediaTile extends StatefulWidget {
  final String rawDisplayUrl;
  final MediaBucket bucket;
  final FeedbackMediaItem item;
  final VoidCallback onTap;
  final Widget Function(
    BuildContext context,
    String resolvedUrl,
    bool isLoading,
  )
  contentBuilder;

  const _MemoizedResolvedMediaTile({
    required this.rawDisplayUrl,
    required this.bucket,
    required this.item,
    required this.onTap,
    required this.contentBuilder,
  });

  @override
  State<_MemoizedResolvedMediaTile> createState() =>
      _MemoizedResolvedMediaTileState();
}

class _MemoizedResolvedMediaTileState
    extends State<_MemoizedResolvedMediaTile> {
  late Future<String?> _resolveFuture;

  @override
  void initState() {
    super.initState();
    _initResolve();
  }

  void _initResolve() {
    if (widget.item.isDocument) {
      _resolveFuture = Future<String?>.value(widget.rawDisplayUrl);
    } else {
      _resolveFuture = UniversalMediaService().resolveUrl(
        widget.rawDisplayUrl,
        widget.bucket,
      );
    }
  }

  @override
  void didUpdateWidget(covariant _MemoizedResolvedMediaTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.rawDisplayUrl != widget.rawDisplayUrl ||
        oldWidget.bucket != widget.bucket ||
        oldWidget.item.isDocument != widget.item.isDocument) {
      _initResolve();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.item.isDocument) {
      return GestureDetector(
        onTap: widget.onTap,
        child: widget.contentBuilder(context, widget.rawDisplayUrl, false),
      );
    }
    return GestureDetector(
      onTap: widget.onTap,
      child: FutureBuilder<String?>(
        future: _resolveFuture,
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
          final resolvedUrl = snapshot.data ?? widget.rawDisplayUrl;
          final isLoading = snapshot.connectionState == ConnectionState.waiting;
          return widget.contentBuilder(context, resolvedUrl, isLoading);
        },
      ),
    );
  }
}
