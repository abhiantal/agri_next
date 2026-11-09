// ============================================================
// FILE: lib/features/social/post/widgets/post_card/task_goal_post_card.dart
// PURPOSE: Dedicated Social Card for Tasks, Goals, Bucket List & Diary Reflections
// FEATURES:
//   - Milestone & Priority Badges
//   - Proof of Work Media Display
//   - 1-Tap "Clone to My Day Tasks" Action
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import '../../../../../media_utility/media_display.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../models/post_model.dart';
import '../base_post_card.dart';
import '../helper/post_caption.dart';
import '../helper/original_owner_watermark.dart';
import '../../../reactions/providers/reaction_provider.dart';

class TaskGoalPostCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const TaskGoalPostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<TaskGoalPostCard> createState() => _TaskGoalPostCardState();
}

class _TaskGoalPostCardState extends State<TaskGoalPostCard>
    with SingleTickerProviderStateMixin {
  bool _isExpanded = false;
  bool _isCloned = false;
  bool _showHeartAnimation = false;
  late AnimationController _heartController;
  late Animation<double> _heartScaleAnimation;
  late Animation<double> _heartOpacityAnimation;

  @override
  void initState() {
    super.initState();
    _heartController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _heartScaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 0.0,
          end: 1.25,
        ).chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.25,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(_heartController);

    _heartOpacityAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween<double>(begin: 0.0, end: 1.0), weight: 30),
      TweenSequenceItem(tween: Tween<double>(begin: 1.0, end: 1.0), weight: 40),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: 1.0,
          end: 0.0,
        ).chain(CurveTween(curve: Curves.easeOut)),
        weight: 30,
      ),
    ]).animate(_heartController);

    _heartController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() => _showHeartAnimation = false);
      }
    });
  }

  @override
  void dispose() {
    _heartController.dispose();
    super.dispose();
  }

  void _handleDoubleTapLike() {
    HapticFeedback.mediumImpact();
    setState(() => _showHeartAnimation = true);
    _heartController.forward(from: 0.0);

    final reactionProvider = context.read<ReactionProvider>();
    final currentReaction = widget.post.userReaction;
    if (currentReaction == null || currentReaction.isEmpty) {
      reactionProvider.togglePostLike(widget.post.post.id);
    }
  }

  String _getTypeLabel(PostType type) {
    switch (type) {
      case PostType.day_task:
        return 'DAY TASK EXECUTION';
      case PostType.weekly_task:
        return 'WEEKLY SPRINT MILESTONE';
      case PostType.long_goal:
        return 'STRATEGIC VISION & GOAL';
      case PostType.bucket_model:
        return 'BUCKET LIST EXPERIENCES';
      case PostType.diary_entry:
        return 'EXECUTIVE JOURNAL & REFLECTION';
      default:
        return 'PRODUCTIVITY MISSION';
    }
  }

  IconData _getTypeIcon(PostType type) {
    switch (type) {
      case PostType.day_task:
        return Icons.task_alt_rounded;
      case PostType.weekly_task:
        return Icons.calendar_view_week_rounded;
      case PostType.long_goal:
        return Icons.flag_rounded;
      case PostType.bucket_model:
        return Icons.star_rounded;
      case PostType.diary_entry:
        return Icons.menu_book_rounded;
      default:
        return Icons.check_circle_outline_rounded;
    }
  }

  List<Color> _getTypeGradient(PostType type) {
    switch (type) {
      case PostType.day_task:
        return const [Color(0xFF10B981), Color(0xFF059669)];
      case PostType.weekly_task:
        return const [Color(0xFF3B82F6), Color(0xFF1D4ED8)];
      case PostType.long_goal:
        return const [Color(0xFF8B5CF6), Color(0xFF6D28D9)];
      case PostType.bucket_model:
        return const [Color(0xFFF59E0B), Color(0xFFD97706)];
      case PostType.diary_entry:
        return const [Color(0xFFEC4899), Color(0xFFBE185D)];
      default:
        return const [Color(0xFF00F2FE), Color(0xFF4FACFE)];
    }
  }

  Future<void> _cloneToMyTasks() async {
    HapticFeedback.mediumImpact();
    final dayTaskProvider = context.read<DayTaskProvider>();
    final now = DateTime.now();
    final taskName = widget.post.post.caption?.trim().isNotEmpty == true
        ? widget.post.post.caption!.split('\n').first
        : 'Community Focus Sprint';

    final success = await dayTaskProvider.createTask(
      taskName: taskName,
      taskDescription:
          'Cloned from ${widget.post.post.displayName ?? widget.post.post.username ?? 'Community'}: ${widget.post.post.caption ?? ''}',
      taskDate: now,
      startTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 15))),
      endTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 60))),
      priority: 'high',
      difficulty: 'medium',
    );

    if (success && mounted) {
      setState(() => _isCloned = true);
      AppSnackbar.success(
        'Task Added to Your Day Schedule',
        description: taskName,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final postType = widget.post.post.postType;
    final gradient = _getTypeGradient(postType);
    final mediaList = widget.post.post.media;

    final mediaFiles = mediaList
        .map(
          (m) => EnhancedMediaFile.fromUrl(
            id: m.id.isNotEmpty ? m.id : m.url,
            url: m.url,
            fileName: m.url.split('/').last,
            thumbnailUrl: m.thumbnail,
          ),
        )
        .toList();

    return BasePostCard(
      post: widget.post,
      currentUserId: widget.currentUserId,
      onTap: widget.onTap,
      onCommentPressed: widget.onCommentPressed,
      onMenuPressed: widget.onMenuPressed,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Futuristic Milestone & Goal Category Action Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4.5,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: gradient),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: gradient.first.withValues(alpha: 0.28),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _getTypeIcon(postType),
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _getTypeLabel(postType),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                // 1-Tap "Clone to My Day Tasks"
                InkWell(
                  onTap: _isCloned ? null : _cloneToMyTasks,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4.5,
                    ),
                    decoration: BoxDecoration(
                      color: _isCloned
                          ? const Color(0xFF10B981).withValues(alpha: 0.2)
                          : gradient.first.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _isCloned
                            ? const Color(0xFF10B981)
                            : gradient.first.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isCloned
                              ? Icons.check_circle_rounded
                              : Icons.add_task_rounded,
                          size: 13,
                          color: _isCloned
                              ? const Color(0xFF10B981)
                              : gradient.first,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _isCloned ? 'Added' : 'Add to Tasks',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _isCloned
                                ? const Color(0xFF10B981)
                                : gradient.first,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Post Caption Content (Separated, standard feed padding)
          if (widget.post.post.caption?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: PostCaption(
                text: widget.post.post.caption!,
                hashtags: widget.post.post.hashtags,
                mentions: widget.post.post.mentionedUsernames,
                isExpanded: _isExpanded,
                onExpandToggle: () =>
                    setState(() => _isExpanded = !_isExpanded),
                maxLines: widget.isInDetailView ? null : 3,
              ),
            ),

          // 3. Attached Proof of Work Photos/Videos (Separated, clean edge-to-edge)
          if (mediaFiles.isNotEmpty) ...[
            const SizedBox(height: 6),
            GestureDetector(
              onDoubleTap: _handleDoubleTapLike,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  ClipRect(
                    child: EnhancedMediaDisplay(
                      mediaFiles: mediaFiles,
                      config: MediaDisplayConfig(
                        layoutMode: mediaFiles.length == 1
                            ? MediaLayoutMode.single
                            : MediaLayoutMode.carousel,
                        mediaBucket: widget.post.post.mediaBucket,
                        allowFullScreen: true,
                        allowDelete: false,
                        showDate: false,
                        transparentBackground: true,
                        borderRadius: 0,
                        maxHeight: 520,
                      ),
                    ),
                  ),

                  // Carousel Page Count Badge (e.g. 1/3)
                  if (mediaFiles.length > 1)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.photo_library_rounded,
                              size: 11,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${mediaFiles.length}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Real Owner Watermark overlay if reposted
                  OriginalOwnerWatermark.fromFeedPost(post: widget.post),

                  // Double-tap bursting heart overlay animation
                  if (_showHeartAnimation)
                    AnimatedBuilder(
                      animation: _heartController,
                      builder: (context, child) {
                        return Transform.scale(
                          scale: _heartScaleAnimation.value,
                          child: Opacity(
                            opacity: _heartOpacityAnimation.value,
                            child: const Icon(
                              Icons.favorite_rounded,
                              color: Colors.white,
                              size: 96,
                              shadows: [
                                Shadow(
                                  color: Color(0xFFE11D48),
                                  blurRadius: 28,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
