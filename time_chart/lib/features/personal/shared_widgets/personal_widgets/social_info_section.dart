// FILE: lib/features/personal/shared_widgets/social_info_section.dart

import 'package:flutter/material.dart';
import 'package:time_chart/features/social/views/bottom_sheets/post_analytics_bottom_sheet.dart';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';
import 'package:time_chart/features/social/reactions/widgets/reaction_button.dart';
import 'package:time_chart/features/social/saves/widgets/save_sbutton.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../helper_widgets/section_view_data.dart';
import '../helper_widgets/section_visibility_toggle.dart';
import 'package:time_chart/features/social/comments/bottom_sheets/comments_bottom_sheet.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';

// --- Shared DTOs for Social Info ---

class SharedSocialInfo {
  final bool isPosted;
  final String visibility;
  final String postId;
  final int likesCount;
  final int commentsCount;
  final int sharesCount;
  final int savesCount;
  final int chatShareCount;
  final bool isLikedByMe;
  final bool isSavedByMe;
  final String? myReaction;
  final List<SharedReactionItem> reactions;
  final List<SharedCommentItem> comments;
  final DateTime? postedAt;
  final SharedPostInsights? postInsights;
  final SectionVisibilitySettings? visibilitySettings;

  const SharedSocialInfo({
    required this.isPosted,
    this.visibility = 'public',
    this.postId = '',
    this.likesCount = 0,
    this.commentsCount = 0,
    this.sharesCount = 0,
    this.savesCount = 0,
    this.chatShareCount = 0,
    this.isLikedByMe = false,
    this.isSavedByMe = false,
    this.myReaction,
    this.reactions = const [],
    this.comments = const [],
    this.postedAt,
    this.postInsights,
    this.visibilitySettings,
  });

  SharedSocialInfo copyWith({
    bool? isPosted,
    String? visibility,
    String? postId,
    int? likesCount,
    int? commentsCount,
    int? sharesCount,
    int? savesCount,
    int? chatShareCount,
    bool? isLikedByMe,
    bool? isSavedByMe,
    String? myReaction,
    List<SharedReactionItem>? reactions,
    List<SharedCommentItem>? comments,
    DateTime? postedAt,
    SharedPostInsights? postInsights,
    SectionVisibilitySettings? visibilitySettings,
  }) {
    return SharedSocialInfo(
      isPosted: isPosted ?? this.isPosted,
      visibility: visibility ?? this.visibility,
      postId: postId ?? this.postId,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      sharesCount: sharesCount ?? this.sharesCount,
      savesCount: savesCount ?? this.savesCount,
      chatShareCount: chatShareCount ?? this.chatShareCount,
      isLikedByMe: isLikedByMe ?? this.isLikedByMe,
      isSavedByMe: isSavedByMe ?? this.isSavedByMe,
      myReaction: myReaction ?? this.myReaction,
      reactions: reactions ?? this.reactions,
      comments: comments ?? this.comments,
      postedAt: postedAt ?? this.postedAt,
      postInsights: postInsights ?? this.postInsights,
      visibilitySettings: visibilitySettings ?? this.visibilitySettings,
    );
  }
}

class SharedPostInsights {
  final String engagementRate;
  final int reach;
  final String audienceSentiment;
  final List<SharedTopComment> topComments;

  const SharedPostInsights({
    required this.engagementRate,
    required this.reach,
    required this.audienceSentiment,
    required this.topComments,
  });
}

class SharedTopComment {
  final String user;
  final String text;
  final DateTime timestamp;

  const SharedTopComment({
    required this.user,
    required this.text,
    required this.timestamp,
  });
}

// Share DTOs moved to share_info_section.dart

// --- Main Interactive Social Component ---

class SocialInfoSection extends StatefulWidget {
  final SharedSocialInfo socialInfo;
  final bool isAuthUser;
  final bool isVisibleToPublic;
  final Color accentColor;
  final String? authorName;
  final String? authorAvatar;
  final String? authorHandle;
  final dynamic sourceItem;
  final String? postType;
  final VoidCallback? onPostToSocial;
  final VoidCallback? onOpenComments;
  final SectionVisibilitySettings? visibilitySettings;
  final ValueChanged<SectionVisibilitySettings>? onVisibilityChanged;
  final void Function(String emoji)? onReactionToggled;
  final void Function(String text)? onCommentAdded;
  final void Function(bool isSaved)? onSaveToggled;
  final VoidCallback? onForkRequested;

  const SocialInfoSection({
    super.key,
    required this.socialInfo,
    this.isAuthUser = false,
    this.isVisibleToPublic = true,
    this.accentColor = Colors.indigo,
    this.authorName,
    this.authorAvatar,
    this.authorHandle,
    this.sourceItem,
    this.postType,
    this.onPostToSocial,
    this.onOpenComments,
    this.visibilitySettings,
    this.onVisibilityChanged,
    this.onReactionToggled,
    this.onCommentAdded,
    this.onSaveToggled,
    this.onForkRequested,
  });

  @override
  State<SocialInfoSection> createState() => _SocialInfoSectionState();
}

class _SocialInfoSectionState extends State<SocialInfoSection> {
  final _commentController = TextEditingController();
  final List<SharedCommentItem> _localComments = [];
  bool _isSaved = false;
  late int _likesCount;
  late int _commentsCount;
  late int _sharesCount;
  late int _savesCount;

  String? _authorName;
  String? _authorAvatar;
  String? _authorHandle;

  // We will now use ReactionType.values directly for the full 11-reaction set
  @override
  void initState() {
    super.initState();
    _isSaved = widget.socialInfo.isSavedByMe;
    _likesCount = widget.socialInfo.likesCount;
    _commentsCount = widget.socialInfo.commentsCount;
    _sharesCount = widget.socialInfo.sharesCount;
    _savesCount = widget.socialInfo.savesCount;

    _authorName = widget.authorName;
    _authorAvatar = widget.authorAvatar;
    _authorHandle = widget.authorHandle;

    if (!widget.isAuthUser) {
      _fetchOwnerProfile();
    }

    if (widget.socialInfo.comments.isNotEmpty) {
      _localComments.addAll(widget.socialInfo.comments);
    } else if (widget.socialInfo.postInsights?.topComments.isNotEmpty ??
        false) {
      for (final tc in widget.socialInfo.postInsights!.topComments) {
        _localComments.add(
          SharedCommentItem(
            id: UniqueKey().toString(),
            authorName: tc.user,
            text: tc.text,
            createdAt: tc.timestamp,
            isPinned: true,
          ),
        );
      }
    }
  }

  @override
  void didUpdateWidget(covariant SocialInfoSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.socialInfo != widget.socialInfo) {
      _isSaved = widget.socialInfo.isSavedByMe;
      _likesCount = widget.socialInfo.likesCount;
      _commentsCount = widget.socialInfo.commentsCount;
      _sharesCount = widget.socialInfo.sharesCount;
      _savesCount = widget.socialInfo.savesCount;
      _localComments.clear();
      if (widget.socialInfo.comments.isNotEmpty) {
        _localComments.addAll(widget.socialInfo.comments);
      } else if (widget.socialInfo.postInsights?.topComments.isNotEmpty ??
          false) {
        for (final tc in widget.socialInfo.postInsights!.topComments) {
          _localComments.add(
            SharedCommentItem(
              id: UniqueKey().toString(),
              authorName: tc.user,
              text: tc.text,
              createdAt: tc.timestamp,
              isPinned: true,
            ),
          );
        }
      }
    }
    if (oldWidget.authorName != widget.authorName ||
        oldWidget.authorAvatar != widget.authorAvatar ||
        oldWidget.authorHandle != widget.authorHandle) {
      _authorName = widget.authorName;
      _authorAvatar = widget.authorAvatar;
      _authorHandle = widget.authorHandle;
    }
  }

  Future<void> _fetchOwnerProfile() async {
    String? authorId;
    try {
      authorId = widget.sourceItem?.userId;
    } catch (_) {}
    if (authorId == null) return;
    try {
      final profile = await ProfileRepository().getProfileById(authorId);
      if (profile != null && mounted) {
        setState(() {
          _authorName = profile.displayName;
          _authorAvatar = profile.profileUrl;
          _authorHandle = '@${profile.username}';
        });
      }
    } catch (_) {}
  }

  String _resolveCurrentUserId() {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null && uid.isNotEmpty) return uid;
    } catch (_) {}
    return _maybeRead<ProfileProvider>()?.currentProfile?.userId ?? '';
  }

  T? _maybeRead<T>() {
    try {
      return context.read<T>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handlePostToSocial() async {
    HapticFeedback.mediumImpact();
    if (widget.onPostToSocial != null) {
      widget.onPostToSocial!();
      return;
    }
    if (widget.sourceItem != null && widget.postType != null) {
      final currentUserId = _resolveCurrentUserId();
      await context.pushNamed(
        'postBGDW',
        extra: {
          'currentUserId': currentUserId,
          'item': widget.sourceItem,
          'postType': widget.postType,
        },
      );
    } else {
      final currentUserId = _resolveCurrentUserId();
      await context.pushNamed(
        'createPost',
        extra: {'currentUserId': currentUserId},
      );
    }
  }

  void _openAnalyticsScreen() {
    HapticFeedback.lightImpact();
    if (widget.socialInfo.postId.isNotEmpty) {
      final currentUserId = _resolveCurrentUserId();

      PostAnalyticsBottomSheet.show(
        context: context,
        postId: widget.socialInfo.postId,
        postOwnerId: currentUserId,
        currentUserId: currentUserId,
      );
    } else {
      AppSnackbar.info(title: 'Publish this post to view analytics');
    }
  }

  Future<String?> _resolvePostId() async {
    if (widget.socialInfo.postId.isNotEmpty) {
      return widget.socialInfo.postId;
    }
    if (widget.sourceItem != null) {
      String? sourceId;
      try {
        sourceId = widget.sourceItem.id?.toString();
      } catch (_) {
        try {
          sourceId = widget.sourceItem.bucketId?.toString();
        } catch (_) {}
      }
      if (sourceId != null && sourceId.isNotEmpty) {
        final post = await PostRepository().getPostBySource(
          postType: widget.postType ?? 'any',
          sourceId: sourceId,
        );
        return post?.id;
      }
    }
    return null;
  }

  Future<void> _openCommentsScreen() async {
    HapticFeedback.lightImpact();
    if (widget.onOpenComments != null) {
      widget.onOpenComments!();
      return;
    }
    final effectivePostId = await _resolvePostId();
    if (!mounted) return;
    if (effectivePostId != null && effectivePostId.isNotEmpty) {
      final currentUserId = _resolveCurrentUserId();

      CommentsBottomSheet.show(
        context: context,
        targetType: 'post',
        targetId: effectivePostId,
        currentUserId: currentUserId,
      );
    } else {
      AppSnackbar.info(title: 'Publish this post to view comments thread');
    }
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();
    final profile = _maybeRead<ProfileProvider>()?.currentProfile;
    final newComment = SharedCommentItem(
      id: UniqueKey().toString(),
      authorName: _authorName ?? profile?.displayName ?? 'You',
      authorAvatar: _authorAvatar ?? profile?.profileUrl,
      authorHandle:
          _authorHandle ??
          (profile?.username != null ? '@${profile!.username}' : '@you'),
      text: text,
      createdAt: DateTime.now(),
    );

    setState(() {
      _localComments.insert(0, newComment);
      _commentsCount++;
      _commentController.clear();
    });

    widget.onCommentAdded?.call(text);

    final commentProvider = _maybeRead<CommentProvider>();
    final effectivePostId = await _resolvePostId();
    if (!mounted) return;
    if (commentProvider != null &&
        effectivePostId != null &&
        effectivePostId.isNotEmpty) {
      try {
        await commentProvider.addComment(
          postId: effectivePostId,
          content: text,
        );
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _navigateToAuthor() {
    String? authorId;
    try {
      authorId = widget.sourceItem?.userId;
    } catch (_) {}

    authorId ??= _maybeRead<ProfileProvider>()?.currentProfile?.userId;

    if (authorId != null && authorId.isNotEmpty) {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': authorId},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isPublicVisible = widget.isVisibleToPublic;
    if (!widget.isAuthUser && !isPublicVisible) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final settings =
        widget.visibilitySettings ?? const SectionVisibilitySettings();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Owner Visibility & Permissions Matrix Control Strip ─────────────
        if (widget.isAuthUser && widget.onVisibilityChanged != null) ...[
          SectionVisibilityBar(
            isOwner: widget.isAuthUser,
            settings: settings,
            onChanged: widget.onVisibilityChanged ?? (_) {},
            accent: widget.accentColor,
            postType: widget.postType,
          ),
          const SizedBox(height: 16),
        ],

        // ── Post Card Hero ──────────────────────────────────────────────────
        _buildMainPostCard(theme, isDark, settings),
        const SizedBox(height: 16),
        if (widget.socialInfo.isPosted) ...[
          _buildAnalyticsDashboard(theme, isDark),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  Widget _buildMainPostCard(
    ThemeData theme,
    bool isDark,
    SectionVisibilitySettings settings,
  ) {
    final isPosted = widget.socialInfo.isPosted;

    if (!isPosted) {
      return Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
                : [Colors.white, const Color(0xFFF8FAFC)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: widget.accentColor.withValues(alpha: 0.4),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: widget.accentColor.withValues(alpha: 0.15),
              blurRadius: 24,
              spreadRadius: -4,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.3)
                  : Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: widget.accentColor.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.campaign_rounded,
                    color: widget.accentColor,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Share with Community',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFF1F5F9)
                              : const Color(0xFF1E293B),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Publish this milestone to social feed',
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Publishing allows friends and followers to view your progress, give reactions, and leave encouraging comments.',
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _handlePostToSocial,
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text(
                  'Publish to Social Feed',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.accentColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
              : [Colors.white, const Color(0xFFF8FAFC)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.3)
                : Colors.blueGrey.withValues(alpha: 0.08),
            blurRadius: 24,
            spreadRadius: -4,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Author & Header Row ───────────────────────────────────────────
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _navigateToAuthor,
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: widget.accentColor.withValues(alpha: 0.2),
                  backgroundImage:
                      (_authorAvatar != null && _authorAvatar!.isNotEmpty)
                      ? NetworkImage(_authorAvatar!)
                      : null,
                  child: (_authorAvatar == null || _authorAvatar!.isEmpty)
                      ? Text(
                          (_authorName?.isNotEmpty ?? false)
                              ? _authorName![0].toUpperCase()
                              : 'U',
                          style: TextStyle(
                            color: widget.accentColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _authorName ?? 'Community Creator',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? const Color(0xFFF1F5F9)
                                    : const Color(0xFF1E293B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: widget.accentColor,
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _authorHandle ?? '@timechart',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '•',
                            style: TextStyle(
                              color: isDark
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFFCBD5E1),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            flex: 0,
                            child: Text(
                              widget.socialInfo.postedAt != null
                                  ? DateFormat(
                                      'MMM d',
                                    ).format(widget.socialInfo.postedAt!)
                                  : 'Public Post',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                // Post Status Pill
                Builder(
                  builder: (context) {
                    final String vis = widget.socialInfo.visibility
                        .toLowerCase();

                    IconData pillIcon;
                    Color pillColor;
                    String pillText;

                    switch (vis) {
                      case 'public':
                        pillIcon = Icons.public_rounded;
                        pillColor = Colors.green;
                        pillText = 'PUBLIC';
                        break;
                      case 'followers':
                        pillIcon = Icons.people_outline_rounded;
                        pillColor = Colors.blue;
                        pillText = 'FOLLOWERS';
                        break;
                      case 'following':
                        pillIcon = Icons.person_add_alt_1_rounded;
                        pillColor = Colors.orange;
                        pillText = 'FOLLOWING';
                        break;
                      case 'private':
                      default:
                        pillIcon = Icons.lock_rounded;
                        pillColor = Colors.grey;
                        pillText = 'PRIVATE';
                        break;
                    }

                    // Fallback override if explicitly public via shareInfo
                    if (widget.isVisibleToPublic && vis != 'public') {
                      pillIcon = Icons.public_rounded;
                      pillColor = Colors.green;
                      pillText = 'PUBLIC';
                    }

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pillColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(pillIcon, size: 13, color: pillColor),
                          const SizedBox(width: 4),
                          Text(
                            pillText,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: pillColor,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 14),

          // ── Reaction Counter Ribbon ───────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '$_commentsCount comments   $_sharesCount shares   ${widget.socialInfo.chatShareCount} direct chat',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
              if (_savesCount > 0) ...[
                const SizedBox(width: 8),
                Flexible(
                  flex: 0,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '🔖 $_savesCount saves',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: widget.accentColor,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 12),

          // ── Reaction & Actions Row ──────────────────────────────
          if (settings.allowReactions &&
              widget.socialInfo.postId.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.2)
                    : Colors.white.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.05),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  LikeDislikeButton(
                    targetType: ReactionTargetType.post,
                    targetId: widget.socialInfo.postId,
                    size: 26,
                    initialReaction: ReactionType.tryFromString(
                      widget.socialInfo.myReaction,
                    ),
                    initialLikeCount: _likesCount,
                    isVertical: false,
                  ),
                  if (widget.isAuthUser)
                    IconButton.outlined(
                      onPressed: _openAnalyticsScreen,
                      icon: const Icon(Icons.analytics_rounded, size: 18),
                      tooltip: 'View Analytics',
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  if (settings.allowSharing)
                    // Copylink removed
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ] else if (!settings.allowReactions) ...[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
              ),

              child: Row(
                children: [
                  Icon(
                    Icons.block_rounded,
                    size: 16,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Reactions are disabled by author',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // ── Quick Action Bar (Bookmark, Share, Copy Link, Fork) ─────────────
          Row(
            children: [
              // Save / Bookmark button
              Expanded(
                child: SaveButton(
                  postId: widget.socialInfo.postId,
                  initialSaved: _isSaved,
                  size: 16,
                  showLabel: true,
                  isOutlinedButton: true,
                  onSavedChanged: (saved) {
                    setState(() {
                      _isSaved = saved;
                      _savesCount += saved ? 1 : -1;
                    });
                    widget.onSaveToggled?.call(saved);
                  },
                ),
              ),
              const SizedBox(width: 8),
              if (settings.allowForking && widget.onForkRequested != null) ...[
                const SizedBox(width: 8),
                IconButton.outlined(
                  onPressed: widget.onForkRequested,
                  icon: const Icon(Icons.content_copy_rounded, size: 18),
                  tooltip: 'Clone as Template',
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
              // Analytics button moved to reactions row
            ],
          ),

          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 16),

          // ── Comments Section Header ───────────────────────────────────────
          Row(
            children: [
              Icon(Icons.forum_rounded, size: 18, color: widget.accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Community Discussion',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF1E293B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              if (widget.socialInfo.postId.isNotEmpty)
                TextButton.icon(
                  onPressed: _openCommentsScreen,
                  icon: const Icon(Icons.open_in_new_rounded, size: 14),
                  label: const Text(
                    'Full View',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                )
              else
                Text(
                  '${_localComments.length} comment${_localComments.length != 1 ? 's' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 14),

          // ── Comment Input Composer ────────────────────────────────────────
          if (settings.allowComments) ...[
            Row(
              children: [
                Expanded(
                  child: CustomTextField(
                    controller: _commentController,
                    hint: 'Add an encouraging comment or question...',
                    maxLines: 1,
                    onSubmitted: (_) => _submitComment(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _submitComment,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  style: IconButton.styleFrom(
                    backgroundColor: widget.accentColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_rounded,
                    size: 16,
                    color: Colors.grey.shade500,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Comments are closed on this post.',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // ── Comments Feed List ────────────────────────────────────────────
          if (_localComments.isNotEmpty) ...[
            ..._localComments.map(
              (comment) => _buildCommentItem(comment, isDark),
            ),
            if (widget.socialInfo.postId.isNotEmpty) ...[
              const SizedBox(height: 6),
              Center(
                child: TextButton.icon(
                  onPressed: _openCommentsScreen,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
                  label: Text(
                    'View all $_commentsCount comments in full view',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: widget.accentColor,
                    ),
                  ),
                ),
              ),
            ],
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No comments yet. Be the first to share your thoughts!',
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: isDark
                        ? const Color(0xFF64748B)
                        : const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCommentItem(SharedCommentItem comment, bool isDark) {
    return Container(
      key: ValueKey(comment.id),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: widget.accentColor.withValues(alpha: 0.2),
                child: Text(
                  comment.authorName.isNotEmpty
                      ? comment.authorName[0].toUpperCase()
                      : 'U',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: widget.accentColor,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        comment.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFF1F5F9)
                              : const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    if (comment.isPinned) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'PINNED',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: Colors.amber.shade700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                flex: 0,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    DateFormat('MMM d, h:mm a').format(comment.createdAt),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 36),
            child: Text(
              comment.text,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF334155),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalyticsDashboard(ThemeData theme, bool isDark) {
    final insights = widget.socialInfo.postInsights;
    final total = _likesCount + _commentsCount + _sharesCount;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded, size: 18, color: widget.accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Post Reach & Community Impact',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (total == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.auto_graph_rounded,
                      size: 40,
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFCBD5E1),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Waiting for widgets interactions',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            // Stat row - showing real metrics if available, omitting placeholder ones
            Row(
              children: [
                if (insights?.reach != null) ...[
                  _MetricTile(
                    label: 'Reach',
                    value: '${insights!.reach}',
                    icon: Icons.visibility_rounded,
                    color: Colors.blue,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                ],
                _MetricTile(
                  label: 'Likes',
                  value: '$_likesCount',
                  icon: Icons.favorite_rounded,
                  color: Colors.pink,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _MetricTile(
                  label: 'Comments',
                  value: '$_commentsCount',
                  icon: Icons.chat_bubble_rounded,
                  color: Colors.amber,
                  isDark: isDark,
                ),
              ],
            ),

            const SizedBox(height: 20),
            SizedBox(
              height: 150,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 4,
                  centerSpaceRadius: 40,
                  sections: [
                    if (_likesCount > 0)
                      PieChartSectionData(
                        color: Colors.pinkAccent,
                        value: _likesCount.toDouble(),
                        title: 'Likes',
                        radius: 22,
                        titleStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    if (_commentsCount > 0)
                      PieChartSectionData(
                        color: Colors.indigoAccent,
                        value: _commentsCount.toDouble(),
                        title: 'Chat',
                        radius: 22,
                        titleStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    if (_sharesCount > 0)
                      PieChartSectionData(
                        color: Colors.cyanAccent,
                        value: _sharesCount.toDouble(),
                        title: 'Share',
                        radius: 22,
                        titleStyle: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final MaterialColor color;
  final bool isDark;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: isDark
                      ? const Color(0xFFF1F5F9)
                      : const Color(0xFF1E293B),
                ),
                maxLines: 1,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 10,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
