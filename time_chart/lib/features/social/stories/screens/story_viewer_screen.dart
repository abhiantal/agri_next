import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/features/social/follow/models/follows_model.dart';
import 'package:time_chart/features/social/follow/providers/follow_provider.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/post/widgets/helper/post_bottom_menu_sheet.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../models/action_story_model.dart';
import '../repositories/action_story_repository.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/features/social/views/bottom_sheets/recent_viewers_bottom_sheet.dart';
import 'package:time_chart/features/social/create_post/screens/create_post_screen.dart';
import '../bottom_sheets/story_options_bottom_sheet.dart';
import '../bottom_sheets/story_high_five_bottom_sheet.dart';

class _FlyingParticleData {
  final String id;
  final String emoji;
  final double startX;
  final double endXOffset;
  final double scale;
  final Duration duration;

  _FlyingParticleData({
    required this.id,
    required this.emoji,
    required this.startX,
    required this.endXOffset,
    required this.scale,
    required this.duration,
  });
}

class StoryViewerScreen extends StatefulWidget {
  final List<UserStoryGroup> storyGroups;
  final int initialGroupIndex;

  const StoryViewerScreen({
    super.key,
    required this.storyGroups,
    this.initialGroupIndex = 0,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late int _currentGroupIndex;
  int _currentStoryIndex = 0;

  late AnimationController _progressController;
  bool _isPaused = false;
  bool _isMuted = false;

  final Map<String, int> _cheersOverride = {};
  final List<_FlyingParticleData> _activeParticles = [];
  final Map<String, Future<String?>> _mediaUrlFutures = {};

  Future<String?> _getMediaFuture(String storyId, String mediaUrl) {
    return _mediaUrlFutures.putIfAbsent(
      '$storyId:$mediaUrl',
      () =>
          UniversalMediaService().resolveUrl(mediaUrl, MediaBucket.socialMedia),
    );
  }

  @override
  void initState() {
    super.initState();
    _currentGroupIndex = widget.storyGroups.isEmpty
        ? 0
        : widget.initialGroupIndex.clamp(0, widget.storyGroups.length - 1);
    _pageController = PageController(initialPage: _currentGroupIndex);

    _progressController = AnimationController(vsync: this);
    _progressController.addStatusListener(_onProgressStatusChanged);

    _startCurrentStory();
  }

  void _onProgressStatusChanged(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _nextStory();
    }
  }

  void _startCurrentStory() {
    if (_currentGroupIndex >= widget.storyGroups.length) return;
    final group = widget.storyGroups[_currentGroupIndex];
    if (group.stories.isEmpty) return;

    final story =
        group.stories[_currentStoryIndex.clamp(0, group.stories.length - 1)];
    _progressController.stop();
    _progressController.reset();
    _progressController.duration = story.duration;
    _progressController.forward();

    // Preload upcoming story media for instant seamless playback
    _preloadUpcomingStories();

    // Record view in PowerSync & Supabase
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null && uid.isNotEmpty && story.id.isNotEmpty) {
      ActionStoryRepository().recordView(story.id, uid);
    }
  }

  void _preloadUpcomingStories() {
    if (_currentGroupIndex >= widget.storyGroups.length) return;
    final currentGroup = widget.storyGroups[_currentGroupIndex];

    // Preload next 2 slides in this user's story group
    for (int offset = 1; offset <= 2; offset++) {
      final nextIdx = _currentStoryIndex + offset;
      if (nextIdx < currentGroup.stories.length) {
        _preloadStoryItem(currentGroup.stories[nextIdx]);
      }
    }

    // If near end of current user's story, preload the first slide of the next user's story group
    if (_currentStoryIndex + 1 >= currentGroup.stories.length &&
        _currentGroupIndex + 1 < widget.storyGroups.length) {
      final nextGroup = widget.storyGroups[_currentGroupIndex + 1];
      if (nextGroup.stories.isNotEmpty) {
        _preloadStoryItem(nextGroup.stories.first);
      }
    }
  }

  void _preloadStoryItem(ActionStoryItem item) {
    if (item.mediaUrl.isEmpty) return;
    final lower = item.mediaUrl.toLowerCase();
    final isVideo =
        lower.contains('.mp4') ||
        lower.contains('.mov') ||
        lower.contains('.avi') ||
        lower.contains('.webm');

    UniversalMediaService()
        .resolveUrl(item.mediaUrl, MediaBucket.socialMedia)
        .then((resolved) {
          if (resolved != null && mounted) {
            if (!isVideo &&
                !resolved.startsWith('/') &&
                !resolved.startsWith('file://')) {
              precacheImage(CachedNetworkImageProvider(resolved), context);
            }
          }
        })
        .catchError((_) {});
  }

  void _nextStory() {
    if (_currentGroupIndex >= widget.storyGroups.length) return;
    final group = widget.storyGroups[_currentGroupIndex];
    if (_currentStoryIndex < group.stories.length - 1) {
      setState(() {
        _currentStoryIndex++;
      });
      _startCurrentStory();
    } else {
      // Advance to next user group
      if (_currentGroupIndex < widget.storyGroups.length - 1) {
        _pageController.nextPage(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
        );
      } else {
        Navigator.of(context).pop();
      }
    }
  }

  void _previousStory() {
    if (_currentStoryIndex > 0) {
      setState(() {
        _currentStoryIndex--;
      });
      _startCurrentStory();
    } else {
      // Go to previous user group
      if (_currentGroupIndex > 0) {
        _pageController.previousPage(
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
        );
      }
    }
  }

  void _pause() {
    if (!_isPaused) {
      _isPaused = true;
      _progressController.stop();
    }
  }

  void _resume() {
    if (_isPaused) {
      _isPaused = false;
      _progressController.forward();
    }
  }

  bool _isOwner(UserStoryGroup group) {
    final authUid = Supabase.instance.client.auth.currentUser?.id;
    return group.isCurrentUser || (authUid != null && authUid == group.userId);
  }

  void _triggerParticleBurst(String emoji, {int count = 5}) {
    HapticFeedback.mediumImpact();
    final random = math.Random();
    for (int i = 0; i < count; i++) {
      final id = '${DateTime.now().microsecondsSinceEpoch}_$i';
      final p = _FlyingParticleData(
        id: id,
        emoji: emoji,
        startX: 0.15 + random.nextDouble() * 0.7,
        endXOffset: (random.nextDouble() - 0.5) * 120,
        scale: 0.75 + random.nextDouble() * 0.7,
        duration: Duration(milliseconds: 900 + random.nextInt(600)),
      );
      setState(() {
        _activeParticles.add(p);
      });
      Future.delayed(p.duration, () {
        if (mounted) {
          setState(() {
            _activeParticles.removeWhere((item) => item.id == id);
          });
        }
      });
    }
  }

  void _recordCheer(ActionStoryItem story, String emoji) {
    _triggerParticleBurst(emoji);
    setState(() {
      _cheersOverride[story.id] = (_cheersOverride[story.id] ?? 0) + 1;
    });
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null && uid.isNotEmpty && story.id.isNotEmpty) {
      ActionStoryRepository().recordCheer(story.id, uid, emoji);
    }
  }

  void _openViewersSheet(ActionStoryItem story, UserStoryGroup group) {
    _pause();
    final authUid = Supabase.instance.client.auth.currentUser?.id ?? '';
    RecentViewersBottomSheet.show(
      context: context,
      postId: story.id,
      postOwnerId: group.userId,
      currentUserId: authUid,
    ).whenComplete(() {
      if (mounted) _resume();
    });
  }

  Future<void> _openStoryOptionsMenu(
    ActionStoryItem story,
    UserStoryGroup group,
  ) async {
    _pause();
    final action = await StoryOptionsBottomSheet.show(
      context,
      story: story,
      group: group,
      isOwner: _isOwner(group),
    );

    if (!mounted) return;
    if (action == null) {
      _resume();
      return;
    }

    switch (action) {
      case StoryOptionAction.addStory:
        final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CreatePostScreen(
              currentUserId: uid,
              initialFormatMode: SocialFormatMode.story,
            ),
          ),
        );
        if (mounted) _resume();
        break;
      case StoryOptionAction.viewAnalytics:
        _openViewersSheet(story, group);
        break;
      case StoryOptionAction.deleteStory:
        await _deleteCurrentStory(story, group);
        break;
      case StoryOptionAction.shareStory:
        try {
          final storyUrl = AppLinks.storyUrl(story.id);
          await SharePlus.instance.share(
            ShareParams(
              text:
                  'Check out @${group.username}\'s story on Time Chart: $storyUrl',
            ),
          );
        } catch (_) {
          if (mounted) AppSnackbar.error('Failed to open share sheet');
        } finally {
          if (mounted) _resume();
        }
        break;
      case StoryOptionAction.copyLink:
        await Clipboard.setData(
          ClipboardData(text: AppLinks.storyUrl(story.id)),
        );
        if (mounted) {
          AppSnackbar.success('Story link copied to clipboard');
          _resume();
        }
        break;
      case StoryOptionAction.muteUser:
        try {
          await context.read<FollowProvider>().updateRelationship(
            userId: group.userId,
            relationship: FollowRelationship.muted,
          );
          if (mounted) {
            AppSnackbar.info(title: 'Muted stories from @${group.username}');
          }
        } catch (_) {
          if (mounted) AppSnackbar.error('Failed to mute user');
        } finally {
          if (mounted) _resume();
        }
        break;
      case StoryOptionAction.reportStory:
        PostBottomSheet.showReportDialog(
          context,
          onSubmitted: (reason) async {
            if (!mounted) return;
            await context.read<PostProvider>().reportPost(
              postId: story.id,
              reason: reason,
              reportedUserId: group.userId,
            );
          },
        );
        if (mounted) _resume();
        break;
    }
  }

  Future<void> _deleteCurrentStory(
    ActionStoryItem story,
    UserStoryGroup group,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1B4B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Delete Story?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'This story will be permanently removed.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: Colors.white60),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _pause();
      final success = await ActionStoryRepository().deleteStory(story.id);
      if (success) {
        AppSnackbar.success('Story deleted');
        if (mounted) {
          setState(() {
            group.stories.removeWhere((s) => s.id == story.id);
          });
          if (group.stories.isEmpty) {
            Navigator.of(context).pop();
          } else {
            if (_currentStoryIndex >= group.stories.length) {
              _currentStoryIndex = group.stories.length - 1;
            }
            _resume();
            _startCurrentStory();
          }
        }
      } else {
        AppSnackbar.error('Failed to delete story');
        _resume();
      }
    }
  }

  void _openHighFiveConsole(ActionStoryItem story, UserStoryGroup group) {
    _pause();
    StoryHighFiveBottomSheet.show(
      context,
      story: story,
      group: group,
      onSendCheer: (emoji) => _recordCheer(story, emoji),
    ).whenComplete(() {
      if (mounted) _resume();
    });
  }

  @override
  void dispose() {
    _progressController.removeStatusListener(_onProgressStatusChanged);
    _progressController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: PageView.builder(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        onPageChanged: (idx) {
          setState(() {
            _currentGroupIndex = idx;
            _currentStoryIndex = 0;
          });
          _startCurrentStory();
        },
        itemCount: widget.storyGroups.length,
        itemBuilder: (context, groupIdx) {
          final group = widget.storyGroups[groupIdx];
          final story = group.stories.isNotEmpty
              ? group.stories[_currentStoryIndex.clamp(
                  0,
                  group.stories.length - 1,
                )]
              : null;

          if (story == null) {
            return const Center(
              child: Text('No stories', style: TextStyle(color: Colors.white)),
            );
          }

          final isOwner = _isOwner(group);

          return GestureDetector(
            onLongPressStart: (_) => _pause(),
            onLongPressEnd: (_) => _resume(),
            onTapUp: (details) {
              final screenWidth = MediaQuery.sizeOf(context).width;
              final dx = details.globalPosition.dx;
              if (dx < screenWidth * 0.25) {
                // Left margin tap: previous story
                _previousStory();
              } else if (dx > screenWidth * 0.75) {
                // Right margin tap: advance story
                _nextStory();
              } else {
                // Center tap: toggle pause/play without accidentally closing the story
                if (_isPaused) {
                  _resume();
                } else {
                  _pause();
                }
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Background Media (Image or Gradient Task Card)
                _buildStoryMedia(story),

                // 2. Gradient Vignette for readability
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.75),
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.88),
                      ],
                      stops: const [0.0, 0.2, 0.65, 1.0],
                    ),
                  ),
                ),

                // 3. Top Segmented Progress Bars & User Header
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Progress bars
                        Row(
                          children: List.generate(group.stories.length, (sIdx) {
                            return Expanded(
                              child: Container(
                                height: 3,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white24,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                                child: AnimatedBuilder(
                                  animation: _progressController,
                                  builder: (context, _) {
                                    double fill = 0.0;
                                    if (sIdx < _currentStoryIndex) {
                                      fill = 1.0;
                                    } else if (sIdx == _currentStoryIndex) {
                                      fill = _progressController.value;
                                    }
                                    return FractionallySizedBox(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: fill,
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 12),

                        // User profile header
                        Row(
                          children: [
                            UserAvatarCached(
                              imageUrl: group.avatarUrl,
                              name: group.displayName,
                              size: 38,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          group.displayName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      if (story.type == StoryType.taskMilestone)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(
                                              0xFF10B981,
                                            ).withValues(alpha: 0.25),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            border: Border.all(
                                              color: const Color(0xFF10B981),
                                              width: 0.8,
                                            ),
                                          ),
                                          child: const Text(
                                            'Proof of Action',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF10B981),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  Text(
                                    '@${group.username}',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.7,
                                      ),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (story.mediaUrl.toLowerCase().contains('.mp4') ||
                                story.mediaUrl.toLowerCase().contains('.mov') ||
                                story.mediaUrl.toLowerCase().contains(
                                  '.webm',
                                ) ||
                                story.mediaUrl.toLowerCase().contains('.avi'))
                              IconButton(
                                icon: Icon(
                                  _isMuted
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                                onPressed: () {
                                  setState(() => _isMuted = !_isMuted);
                                },
                              ),
                            if (isOwner)
                              IconButton(
                                icon: const Icon(
                                  Icons.more_vert_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                                onPressed: () =>
                                    _openStoryOptionsMenu(story, group),
                              ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                                size: 26,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // 4. Action Badge / Milestone Card Overlay
                if (story.taskTitle != null)
                  Positioned(
                    bottom: 110,
                    left: 20,
                    right: 20,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF0F172A,
                            ).withValues(alpha: 0.82),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(
                                0xFF6366F1,
                              ).withValues(alpha: 0.4),
                              width: 1.2,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.verified_rounded,
                                    color: Color(0xFF6366F1),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Verified Action Completed',
                                    style: TextStyle(
                                      color: Color(0xFF6366F1),
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (story.completionPercentage != null)
                                    Text(
                                      '${story.completionPercentage}%',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                story.taskTitle!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (story.caption != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  story.caption!,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // 5. Floating Particle FX Overlay
                ..._activeParticles.map((particle) {
                  return TweenAnimationBuilder<double>(
                    key: ValueKey(particle.id),
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: particle.duration,
                    curve: Curves.easeOutCubic,
                    builder: (context, progress, _) {
                      final screenH = MediaQuery.sizeOf(context).height;
                      final screenW = MediaQuery.sizeOf(context).width;
                      final dx =
                          (screenW * particle.startX) +
                          (particle.endXOffset * progress);
                      final opacity = progress < 0.2
                          ? (progress / 0.2)
                          : (1.0 - progress).clamp(0.0, 1.0);
                      return Positioned(
                        left: dx,
                        bottom: screenH * 0.12 + (progress * screenH * 0.6),
                        child: Opacity(
                          opacity: opacity,
                          child: Transform.scale(
                            scale: particle.scale * (0.8 + progress * 0.5),
                            child: Text(
                              particle.emoji,
                              style: const TextStyle(fontSize: 34),
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }),

                // 6. Bottom Interaction Console
                Positioned(
                  bottom: 24,
                  left: 16,
                  right: 16,
                  child: SafeArea(
                    child: isOwner
                        ? _buildOwnerBottomBar(story, group)
                        : _buildViewerBottomBar(story, group),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildOwnerBottomBar(ActionStoryItem story, UserStoryGroup group) {
    final cheers = story.cheersCount + (_cheersOverride[story.id] ?? 0);

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.4),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.2),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Row(
        children: [
          // Viewers telemetry button
          Flexible(
            child: InkWell(
              onTap: () => _openViewersSheet(story, group),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.5),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF38BDF8),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.remove_red_eye_rounded,
                      color: Color(0xFF38BDF8),
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${story.viewsCount} Viewers',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFE0F2FE),
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Cheers breakdown
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      '$cheers Cheers',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          // Test Quantum High-Five / Preview
          InkWell(
            onTap: () => _openHighFiveConsole(story, group),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFFEC4899).withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Text('🖐️', style: TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewerBottomBar(ActionStoryItem story, UserStoryGroup group) {
    return Row(
      children: [
        // Futuristic Interactive High-Five Pill
        Expanded(
          child: GestureDetector(
            onTap: () => _openHighFiveConsole(story, group),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    const Color(0xFF6366F1).withValues(alpha: 0.35),
                    const Color(0xFFEC4899).withValues(alpha: 0.25),
                  ],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: const Color(0xFF818CF8).withValues(alpha: 0.5),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                    blurRadius: 14,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Text('🖐️', style: TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Send High-Five / Whisper...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.bolt_rounded,
                    color: const Color(0xFFFBBF24),
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _buildQuickEmojiButton('🔥', story),
        const SizedBox(width: 6),
        _buildQuickEmojiButton('⚡', story),
        const SizedBox(width: 6),
        _buildQuickEmojiButton('👏', story),
      ],
    );
  }

  Widget _buildQuickEmojiButton(String emoji, ActionStoryItem story) {
    return GestureDetector(
      onTap: () => _recordCheer(story, emoji),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A).withValues(alpha: 0.7),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.2),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 8,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(emoji, style: const TextStyle(fontSize: 20)),
      ),
    );
  }

  Widget _buildStoryMedia(ActionStoryItem story) {
    if (story.mediaUrl.isEmpty) {
      return _buildFallbackStoryCanvas(story);
    }

    final lowerUrl = story.mediaUrl.toLowerCase();
    final isVideo =
        lowerUrl.contains('.mp4') ||
        lowerUrl.contains('.mov') ||
        lowerUrl.contains('.avi') ||
        lowerUrl.contains('.webm');

    if (isVideo) {
      return Positioned.fill(
        child: _StoryVideoPlayer(
          key: ValueKey('story_video_${story.id}_${story.mediaUrl}'),
          mediaUrl: story.mediaUrl,
          isPaused: _isPaused,
          isMuted: _isMuted,
          onDurationResolved: (dur) {
            if (dur > Duration.zero && mounted) {
              _progressController.duration = dur;
              if (!_isPaused && _progressController.isAnimating) {
                _progressController.forward();
              }
            }
          },
        ),
      );
    }

    return Positioned.fill(
      child: FutureBuilder<String?>(
        future: _getMediaFuture(story.id, story.mediaUrl),
        builder: (context, snapshot) {
          final resolvedUrl = snapshot.data;
          if (resolvedUrl == null || resolvedUrl.isEmpty) {
            return Container(
              color: const Color(0xFF0F172A),
              child: const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white60,
                  ),
                ),
              ),
            );
          }

          if (resolvedUrl.startsWith('http://') ||
              resolvedUrl.startsWith('https://')) {
            return CachedNetworkImage(
              imageUrl: resolvedUrl,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(
                color: const Color(0xFF0F172A),
                child: const Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white60,
                    ),
                  ),
                ),
              ),
              errorWidget: (context, url, error) =>
                  _buildFallbackStoryCanvas(story),
            );
          } else {
            final filePath = resolvedUrl.startsWith('file://')
                ? Uri.parse(resolvedUrl).toFilePath()
                : resolvedUrl;
            return Image.file(
              File(filePath),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _buildFallbackStoryCanvas(story),
            );
          }
        },
      ),
    );
  }

  Widget _buildFallbackStoryCanvas(ActionStoryItem story) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F172A), Color(0xFF1E1B4B), Color(0xFF312E81)],
        ),
      ),
      child: Center(
        child: Icon(
          story.type == StoryType.taskMilestone
              ? Icons.emoji_events_rounded
              : Icons.flare_rounded,
          size: 90,
          color: const Color(0xFF6366F1).withValues(alpha: 0.4),
        ),
      ),
    );
  }
}

// ============================================================
// DEDICATED LIVE STORY VIDEO PLAYER
// ============================================================

class _StoryVideoPlayer extends StatefulWidget {
  final String mediaUrl;
  final bool isPaused;
  final bool isMuted;
  final ValueChanged<Duration>? onDurationResolved;

  const _StoryVideoPlayer({
    super.key,
    required this.mediaUrl,
    required this.isPaused,
    this.isMuted = false,
    this.onDurationResolved,
  });

  @override
  State<_StoryVideoPlayer> createState() => _StoryVideoPlayerState();
}

class _StoryVideoPlayerState extends State<_StoryVideoPlayer> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  @override
  void didUpdateWidget(covariant _StoryVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaUrl != widget.mediaUrl) {
      _disposeController();
      _initVideo();
    } else if (_controller != null && _isInitialized) {
      if (widget.isPaused && _controller!.value.isPlaying) {
        _controller!.pause();
      } else if (!widget.isPaused && !_controller!.value.isPlaying) {
        _controller!.play();
      }
      if (oldWidget.isMuted != widget.isMuted) {
        _controller!.setVolume(widget.isMuted ? 0.0 : 1.0);
      }
    }
  }

  Future<void> _initVideo() async {
    try {
      final resolved = await UniversalMediaService().resolveUrl(
        widget.mediaUrl,
        MediaBucket.socialMedia,
      );
      if (!mounted) return;
      if (resolved == null) {
        setState(() => _hasError = true);
        return;
      }

      var effectiveUrl = resolved;
      if (effectiveUrl.startsWith('file://')) {
        effectiveUrl = Uri.parse(effectiveUrl).toFilePath();
      }

      final isLocal =
          !effectiveUrl.startsWith('http://') &&
          !effectiveUrl.startsWith('https://');

      final controller = isLocal
          ? VideoPlayerController.file(File(effectiveUrl))
          : VideoPlayerController.networkUrl(Uri.parse(effectiveUrl));

      await controller.initialize();
      if (!mounted) {
        controller.dispose();
        return;
      }

      await controller.setLooping(true);
      await controller.setVolume(widget.isMuted ? 0.0 : 1.0);
      if (!widget.isPaused) {
        await controller.play();
      }
      if (!mounted) {
        controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _isInitialized = true;
      });

      if (controller.value.duration > Duration.zero) {
        widget.onDurationResolved?.call(controller.value.duration);
      }
    } catch (e) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  void _disposeController() {
    try {
      _controller?.pause();
      _controller?.dispose();
    } catch (_) {}
    _controller = null;
    _isInitialized = false;
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Icon(
            Icons.videocam_off_rounded,
            color: Colors.white54,
            size: 54,
          ),
        ),
      );
    }

    if (!_isInitialized || _controller == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white70,
            ),
          ),
        ),
      );
    }

    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: _controller!.value.size.width,
          height: _controller!.value.size.height,
          child: VideoPlayer(_controller!),
        ),
      ),
    );
  }
}
