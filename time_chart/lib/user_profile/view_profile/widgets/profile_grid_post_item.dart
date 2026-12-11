import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../media_utility/media_display.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import 'package:time_chart/widgets/logger.dart';

class ProfileGridPostItem extends StatefulWidget {
  final PostModel post;
  final int index;
  final String userId;
  final List<PostModel> posts;
  final String? tabType;

  const ProfileGridPostItem({
    super.key,
    required this.post,
    required this.index,
    required this.userId,
    required this.posts,
    this.tabType,
  });

  @override
  State<ProfileGridPostItem> createState() => _ProfileGridPostItemState();
}

class _ProfileGridPostItemState extends State<ProfileGridPostItem> {
  bool _isNavigating = false;

  void _navigateToFeed(BuildContext context) {
    if (_isNavigating) return;
    setState(() => _isNavigating = true);

    logI(
      'ProfileGridPostItem: Navigating to userPostFeed - postId=${widget.post.id}, index=${widget.index}, userId=${widget.userId}, totalPosts=${widget.posts.length}, tabType=${widget.tabType}',
    );

    context
        .pushNamed(
          'userPostFeed',
          extra: {
            'userId': widget.userId,
            'initialIndex': widget.index,
            'initialPostId': widget.post.id,
            'preloadedPosts': widget.posts,
            'tabType': widget.tabType,
          },
        )
        .then((_) {
          if (mounted) setState(() => _isNavigating = false);
        });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _navigateToFeed(context),
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            border: Border.all(
              color: Theme.of(
                context,
              ).colorScheme.outline.withValues(alpha: 0.3),
              width: 0.5,
            ),
          ),
          child: ClipRRect(child: widget._buildGridContent(context)),
        ),
      ),
    );
  }
}

extension on ProfileGridPostItem {
  Widget _buildGridContent(BuildContext context) {
    final theme = Theme.of(context);
    final postType = post.postType;

    // Check if it's a custom task (Day Task, Week Task, Long Goal, Bucket, Diary)
    final bool isCustomTask = [
      PostType.day_task,
      PostType.weekly_task,
      PostType.long_goal,
      PostType.bucket_model,
      PostType.diary_entry,
    ].contains(postType);

    IconData? customTaskIcon;
    if (isCustomTask) {
      switch (postType) {
        case PostType.day_task:
          customTaskIcon = Icons.check_circle_outline;
          break;
        case PostType.weekly_task:
          customTaskIcon = Icons.calendar_view_week;
          break;
        case PostType.long_goal:
          customTaskIcon = Icons.flag_outlined;
          break;
        case PostType.bucket_model:
          customTaskIcon = Icons.inbox_outlined;
          break;
        case PostType.diary_entry:
          customTaskIcon = Icons.book_outlined;
          break;
        default:
          customTaskIcon = Icons.task_alt;
      }
    } else if (postType == PostType.poll) {
      customTaskIcon = Icons.poll;
    } else if (postType == PostType.article) {
      customTaskIcon = Icons.article;
    } else if (postType == PostType.advertisement) {
      customTaskIcon = Icons.campaign;
    }

    // Check if it has media (Image, Video, Reel, or even Custom Task with media)
    if (post.media.isNotEmpty && post.media.first.url.trim().isNotEmpty) {
      final firstMedia = post.media.first;
      return Stack(
        fit: StackFit.expand,
        children: [
          EnhancedMediaDisplay(
            mediaFiles: [
              EnhancedMediaFile.fromUrl(
                id: firstMedia.id.isNotEmpty ? firstMedia.id : post.id,
                url: firstMedia.url,
                fileName: firstMedia.url.split('/').last,
                thumbnailUrl: firstMedia.thumbnail,
              ),
            ],
            config: MediaDisplayConfig(
              layoutMode: MediaLayoutMode.single,
              mediaBucket: post.mediaBucket,
              showDate: false,
              showFileName: false,
              showFileSize: false,
              allowDelete: false,
              allowFullScreen: false,
              enableAnimations: false,
              borderRadius: 0,
              maxHeight: double.infinity,
            ),
          ),
          if ((post.repostedByUsername != null &&
                  post.repostedByUsername!.isNotEmpty) ||
              post.sourceType == 'repost')
            Positioned(
              bottom: 4,
              left: 4,
              right: 4,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.5),
                        width: 0.7,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.repeat_rounded,
                          color: Color(0xFF10B981),
                          size: 11,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            '@${post.username ?? 'Original'}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (customTaskIcon != null || post.media.length > 1)
            Positioned(
              top: 4,
              right: 4,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (post.media.length > 1) ...[
                    const Icon(
                      Icons.collections_rounded,
                      color: Colors.white,
                      size: 16,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                    ),
                    if (customTaskIcon != null) const SizedBox(width: 4),
                  ],
                  if (customTaskIcon != null)
                    Icon(
                      customTaskIcon,
                      color: Colors.white,
                      size: 20,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 4),
                      ],
                    ),
                ],
              ),
            ),
        ],
      );
    }

    if (isCustomTask) {
      return _buildCustomTaskPreview(context, postType.name);
    }

    // Fallback: Show a stylized block for text posts, polls, links, etc.
    String fallbackText = '';
    if (postType == PostType.poll && post.pollData != null) {
      fallbackText = post.pollData!.question;
    } else if (postType == PostType.article && post.articleData != null) {
      // The user wants 1 to 2 lines of article content
      fallbackText = post.articleData!.content;
    } else if (postType == PostType.advertisement && post.adData != null) {
      fallbackText = post.adData!.title;
    } else if (post.caption != null) {
      fallbackText = post.caption!;
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primaryContainer,
            theme.colorScheme.surface,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.all(8.0),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                customTaskIcon ?? Icons.article,
                color: theme.colorScheme.onPrimaryContainer.withValues(
                  alpha: 0.5,
                ),
                size: 32,
              ),
              if (fallbackText.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  fallbackText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                    fontSize: 10,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCustomTaskPreview(BuildContext context, String type) {
    // Pick a thematic gradient / color logic based on the type
    // We'll just grab a nice vibrant one for the profile grid to look premium.
    List<Color> gradientColors;
    IconData icon;
    String displayType;

    switch (type) {
      case 'day_task':
        gradientColors = CardColorHelper.progress61to80Light[0]; // Greenish
        icon = Icons.check_circle_outline;
        displayType = 'Daily';
        break;
      case 'weekly_task':
      case 'week_task':
        gradientColors = CardColorHelper.postponedLight[0]; // Purplish
        icon = Icons.calendar_view_week;
        displayType = 'Weekly';
        break;
      case 'long_goal':
        gradientColors = CardColorHelper.highPriorityLight[2]; // Orange/Pink
        icon = Icons.flag_outlined;
        displayType = 'Goal';
        break;
      case 'bucket_model':
      case 'bucket':
        gradientColors = CardColorHelper.inProgressLight[0]; // Blueish
        icon = Icons.inbox_outlined;
        displayType = 'Bucket';
        break;
      case 'diary_entry':
        gradientColors = CardColorHelper.completedLight[0];
        icon = Icons.book_outlined;
        displayType = 'Diary';
        break;
      default:
        gradientColors = CardColorHelper.mediumPriorityLight[0];
        icon = Icons.task_alt;
        displayType = 'Task';
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.all(8.0),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 28),
              const SizedBox(height: 4),
              Text(
                displayType,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 6),
              if (post.caption != null && post.caption!.isNotEmpty)
                Text(
                  post.caption!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
