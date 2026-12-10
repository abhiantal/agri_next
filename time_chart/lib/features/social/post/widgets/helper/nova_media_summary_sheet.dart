// ============================================================
// FILE: lib/features/social/post/widgets/helper/nova_media_summary_sheet.dart
// PURPOSE: Nova AI Cognitive Intel Hub (Summary, Chapters, Day Tasks)
// STYLED AFTER: lib/features/notes/bottom_sheet/note_actions_bottom_sheet.dart
// OPTIMIZATION: Zero-latency instant loading + smooth background AI refinement
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/ai_services/features/social/nova_media_ai_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class NovaMediaSummarySheet extends StatefulWidget {
  final String mediaTitle;
  final String authorName;
  final String? caption;
  final String mediaUrl;
  final bool isPodcast;
  final Function(int seconds)? onSeekToTimestamp;

  const NovaMediaSummarySheet({
    super.key,
    required this.mediaTitle,
    required this.authorName,
    this.caption,
    required this.mediaUrl,
    this.isPodcast = false,
    this.onSeekToTimestamp,
  });

  static Future<void> show(
    BuildContext context, {
    required String mediaTitle,
    required String authorName,
    String? caption,
    required String mediaUrl,
    bool isPodcast = false,
    Function(int seconds)? onSeekToTimestamp,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => NovaMediaSummarySheet(
        mediaTitle: mediaTitle,
        authorName: authorName,
        caption: caption,
        mediaUrl: mediaUrl,
        isPodcast: isPodcast,
        onSeekToTimestamp: onSeekToTimestamp,
      ),
    );
  }

  @override
  State<NovaMediaSummarySheet> createState() => _NovaMediaSummarySheetState();
}

class _NovaMediaSummarySheetState extends State<NovaMediaSummarySheet> {
  late NovaMediaIntelResult _intel;
  bool _isRefining = true;
  final Set<String> _addedActionItems = {};

  @override
  void initState() {
    super.initState();
    // Instant zero-latency initialization
    _intel = NovaMediaIntelResult.fallback(
      mediaTitle: widget.mediaTitle,
      authorName: widget.authorName,
    );
    _fetchAiRefinement();
  }

  Future<void> _fetchAiRefinement() async {
    try {
      final result = await NovaMediaAIService()
          .generateMediaIntel(
            mediaTitle: widget.mediaTitle,
            authorName: widget.authorName,
            caption: widget.caption,
            mediaUrl: widget.mediaUrl,
            isPodcast: widget.isPodcast,
          )
          .timeout(const Duration(seconds: 15));

      if (mounted) {
        setState(() {
          _intel = result;
          _isRefining = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isRefining = false);
      }
    }
  }

  Future<void> _addDayTask(String taskTitle) async {
    HapticFeedback.mediumImpact();
    final dayTaskProvider = context.read<DayTaskProvider>();
    final now = DateTime.now();

    final success = await dayTaskProvider.createTask(
      taskName: taskTitle,
      taskDescription:
          'Extracted from ${widget.isPodcast ? 'Podcast' : 'Video'}: "${widget.mediaTitle}" by ${widget.authorName}',
      taskDate: now,
      startTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 15))),
      endTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 60))),
      priority: 'high',
      difficulty: 'medium',
    );

    if (mounted) {
      if (success) {
        setState(() {
          _addedActionItems.add(taskTitle);
        });
        AppSnackbar.success(
          'Action Added to Day Tasks',
          description: taskTitle,
        );
      } else {
        AppSnackbar.error('Could not add action to Day Tasks');
      }
    }
  }

  void _copyIntelBrief() {
    HapticFeedback.selectionClick();
    final buffer = StringBuffer();
    buffer.writeln('# 🧠 NOVA COGNITIVE INTEL: ${widget.mediaTitle}');
    buffer.writeln('**Creator:** ${widget.authorName}');
    buffer.writeln(
      '**Format:** ${widget.isPodcast ? 'Podcast Audio' : 'Video Lecture'}',
    );
    buffer.writeln('\n## ⚡ Executive Summary');
    buffer.writeln(_intel.summary);

    if (_intel.chapters.isNotEmpty) {
      buffer.writeln('\n## ⏱️ Chapters & Navigation');
      for (final c in _intel.chapters) {
        buffer.writeln('- [${c.timestamp}] **${c.title}**: ${c.description}');
      }
    }

    if (_intel.actionItems.isNotEmpty) {
      buffer.writeln('\n## 🎯 Action Commitments');
      for (final a in _intel.actionItems) {
        buffer.writeln('- [ ] $a');
      }
    }

    if (_intel.mentalModels.isNotEmpty) {
      buffer.writeln('\n## 💡 Mental Models');
      for (final m in _intel.mentalModels) {
        buffer.writeln('- $m');
      }
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    AppSnackbar.success('Full Intel Brief copied to clipboard!');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Nova Media Intel',
                    subtitle: widget.mediaTitle.isNotEmpty
                        ? widget.mediaTitle
                        : 'AI Executive Brief & Action Extraction',
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF00F2FE), Color(0xFF8B5CF6)],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    badge: _isRefining
                        ? const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              valueColor: AlwaysStoppedAnimation(
                                Color(0xFF00F2FE),
                              ),
                            ),
                          )
                        : null,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Scrollable Content
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      children: [
                        // Executive TL;DR Card
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: colorScheme.outline.withValues(
                                alpha: 0.15,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.bolt_rounded,
                                    color: Color(0xFFF59E0B),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'EXECUTIVE SUMMARY',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (_intel.isCached)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0xFF10B981,
                                        ).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text(
                                        '0 Tokens Used',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF10B981),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _intel.summary,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.45,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Action Items Extraction into Day Tasks
                        if (_intel.actionItems.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 8),
                            child: Text(
                              'ACTION PROTOCOLS (TAP + TO ADD TO DAY TASKS)',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          ..._intel.actionItems.map((action) {
                            final isAdded = _addedActionItems.contains(action);

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainer,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isAdded
                                        ? const Color(0xFF10B981)
                                        : colorScheme.outline.withValues(
                                            alpha: 0.15,
                                          ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      isAdded
                                          ? Icons.check_circle_rounded
                                          : Icons
                                                .check_box_outline_blank_rounded,
                                      size: 18,
                                      color: isAdded
                                          ? const Color(0xFF10B981)
                                          : colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        action,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                              color: isAdded
                                                  ? colorScheme.onSurfaceVariant
                                                  : colorScheme.onSurface,
                                              decoration: isAdded
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                      ),
                                    ),
                                    if (!isAdded)
                                      IconButton(
                                        icon: const Icon(
                                          Icons.add_task_rounded,
                                          color: Color(0xFF10B981),
                                          size: 20,
                                        ),
                                        onPressed: () => _addDayTask(action),
                                        tooltip: 'Add to Day Tasks',
                                      )
                                    else
                                      const Padding(
                                        padding: EdgeInsets.all(8.0),
                                        child: Text(
                                          'ADDED',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF10B981),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: 10),
                        ],

                        // Interactive Video/Podcast Chapters
                        if (_intel.chapters.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 8),
                            child: Text(
                              'TIMESTAMPED CHAPTERS',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          ..._intel.chapters.map((chapter) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: InkWell(
                                onTap: () {
                                  if (widget.onSeekToTimestamp != null) {
                                    widget.onSeekToTimestamp!(chapter.seconds);
                                    Navigator.pop(context);
                                    AppSnackbar.info(
                                      title: 'Seeking to ${chapter.timestamp}',
                                      message: chapter.title,
                                    );
                                  }
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainer,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: colorScheme.outline.withValues(
                                        alpha: 0.15,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(
                                            0xFF8B5CF6,
                                          ).withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          chapter.timestamp,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFFC084FC),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              chapter.title,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                            ),
                                            if (chapter
                                                .description
                                                .isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                chapter.description,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      if (widget.onSeekToTimestamp != null)
                                        const Icon(
                                          Icons.play_circle_fill_rounded,
                                          color: Color(0xFF8B5CF6),
                                          size: 20,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: 10),
                        ],

                        // Mental Models
                        if (_intel.mentalModels.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(left: 4, bottom: 8),
                            child: Text(
                              'CORE MENTAL MODELS & FRAMEWORKS',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          ..._intel.mentalModels.map((model) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainer,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: colorScheme.outline.withValues(
                                      alpha: 0.15,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.psychology_rounded,
                                      color: Color(0xFF00F2FE),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        model,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                        ],
                      ],
                    ),
                  ),

                  // Bottom Action Bar
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      16 + MediaQuery.of(context).padding.bottom,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: colorScheme.onSurface,
                                side: BorderSide(
                                  color: isDark
                                      ? Colors.white24
                                      : Colors.black12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: _copyIntelBrief,
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: const Text(
                                'Copy Brief',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 46,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colorScheme.primary,
                                foregroundColor: colorScheme.onPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () => Navigator.pop(context),
                              child: const Text(
                                'Done',
                                style: TextStyle(fontWeight: FontWeight.w700),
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
        );
      },
    );
  }
}
