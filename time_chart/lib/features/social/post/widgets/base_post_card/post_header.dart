import 'dart:async';
import 'package:flutter/material.dart';
import 'package:timeago/timeago.dart' as timeago;
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/features/social/follow/widgets/follow_button.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_repository.dart';

class PostHeader extends StatefulWidget {
  final String userId;
  final String username;
  final String? displayName;
  final String? profileUrl;
  final DateTime createdAt;
  final bool isEdited;
  final bool isOwnPost;
  final bool isVerified;
  final PostVisibility visibility;
  final bool isSponsored;
  final String contentType;
  final VoidCallback onAvatarTap;
  final VoidCallback onUsernameTap;
  final VoidCallback onMenuTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onPostTypeTap;

  const PostHeader({
    super.key,
    required this.userId,
    required this.username,
    this.displayName,
    this.profileUrl,
    required this.createdAt,
    required this.isEdited,
    required this.isOwnPost,
    this.isVerified = false,
    required this.visibility,
    required this.isSponsored,
    required this.contentType,
    required this.onAvatarTap,
    required this.onUsernameTap,
    required this.onMenuTap,
    this.onLongPress,
    this.onPostTypeTap,
  });

  @override
  State<PostHeader> createState() => _PostHeaderState();
}

class _PostHeaderState extends State<PostHeader> {
  String? _resolvedAvatarUrl;
  String? _resolvedDisplayName;
  String? _resolvedUsername;
  bool _isResolvingProfile = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _resolvedDisplayName = widget.displayName;
    _resolvedUsername = widget.username;
    _resolveAvatar();
    _checkAndResolveProfile();
    // Refresh time ago every minute
    _timer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(PostHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.displayName != widget.displayName) {
      _resolvedDisplayName = widget.displayName;
    }
    if (oldWidget.username != widget.username) {
      _resolvedUsername = widget.username;
    }
    if (oldWidget.profileUrl != widget.profileUrl) {
      _resolveAvatar();
    }
    _checkAndResolveProfile();
  }

  Future<void> _checkAndResolveProfile() async {
    final needsUsername =
        _resolvedUsername == null ||
        _resolvedUsername!.isEmpty ||
        _resolvedUsername == 'Unknown User';
    final needsDisplayName =
        _resolvedDisplayName == null || _resolvedDisplayName!.isEmpty;
    final needsAvatar =
        _resolvedAvatarUrl == null &&
        (widget.profileUrl == null || widget.profileUrl!.isEmpty);

    if ((needsUsername || needsDisplayName || needsAvatar) &&
        widget.userId.isNotEmpty &&
        !_isResolvingProfile &&
        PowerSyncService().isInitialized) {
      _isResolvingProfile = true;
      try {
        final profile = await ProfileRepository().getProfileById(widget.userId);
        if (profile != null && mounted) {
          setState(() {
            if (profile.displayName.isNotEmpty) {
              _resolvedDisplayName = profile.displayName;
            }
            if (profile.username.isNotEmpty &&
                profile.username != 'Unknown User') {
              _resolvedUsername = profile.username;
            }
            if (profile.profileUrl != null &&
                profile.profileUrl!.isNotEmpty &&
                _resolvedAvatarUrl == null) {
              _resolvedAvatarUrl = profile.profileUrl;
            }
          });
          if (_resolvedAvatarUrl != null) {
            _resolveAvatar();
          }
        }
      } catch (_) {
      } finally {
        _isResolvingProfile = false;
      }
    }
  }

  Future<void> _resolveAvatar() async {
    final avatarToResolve = _resolvedAvatarUrl ?? widget.profileUrl;
    if (avatarToResolve == null || avatarToResolve.isEmpty) {
      if (mounted) setState(() => _resolvedAvatarUrl = null);
      return;
    }
    try {
      final url = await UniversalMediaService().getValidAvatarUrl(
        avatarToResolve,
      );
      if (mounted) setState(() => _resolvedAvatarUrl = url);
    } catch (_) {
      if (mounted) setState(() => _resolvedAvatarUrl = avatarToResolve);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: GestureDetector(
        onLongPress: widget.onLongPress,
        behavior: HitTestBehavior.opaque,
        child: Row(
          children: [
            // Avatar
            GestureDetector(
              onTap: widget.onAvatarTap,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.isSponsored
                        ? theme.colorScheme.primary
                        : theme.colorScheme.primary.withValues(alpha: 0.4),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.2),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: _resolvedAvatarUrl != null
                        ? IgnorePointer(
                            child: EnhancedMediaDisplay(
                              mediaFiles: [
                                EnhancedMediaFile.fromUrl(
                                  id: 'avatar',
                                  url: _resolvedAvatarUrl!,
                                ),
                              ],
                              config: const MediaDisplayConfig(
                                layoutMode: MediaLayoutMode.single,
                                mediaBucket: MediaBucket.userAvatars,
                                showDate: false,
                                showFileName: false,
                                showFileSize: false,
                                allowDelete: false,
                                allowFullScreen: false,
                                enableAnimations: false,
                                borderRadius: 0,
                                transparentBackground: true,
                                maxHeight: 44,
                              ),
                            ),
                          )
                        : _buildAvatarPlaceholder(theme),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Username and metadata
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Username row
                  GestureDetector(
                    onTap: widget.onUsernameTap,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _resolvedDisplayName?.isNotEmpty == true
                                          ? _resolvedDisplayName!
                                          : (_resolvedUsername?.isNotEmpty ==
                                                    true
                                                ? _resolvedUsername!
                                                : 'User'),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  if (widget.isVerified) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.verified_rounded,
                                      size: 15,
                                      color: Color(0xFF38BDF8),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildVisibilityIcon(context),
                                    const SizedBox(width: 5),
                                    widget.onPostTypeTap != null &&
                                            _isSpecialType(widget.contentType)
                                        ? GestureDetector(
                                            onTap: widget.onPostTypeTap,
                                            behavior: HitTestBehavior.opaque,
                                            child: _buildSubtitleWidget(theme),
                                          )
                                        : _buildSubtitleWidget(theme),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!widget.isOwnPost) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: FollowButton(
                                targetUserId: widget.userId,
                                size: FollowButtonSize.small,
                                showIcon: false,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Metadata (Timestamp and Edited state)
            const SizedBox(width: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 70),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _formatTimeAgo(widget.createdAt),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.8,
                        ),
                        fontSize: 10,
                      ),
                    ),
                    if (widget.isEdited) ...[
                      const SizedBox(width: 3),
                      Text(
                        '• edited',
                        maxLines: 1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.8,
                          ),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Menu button with compact padding to prevent edge overflow
            IconButton(
              icon: Icon(
                Icons.more_vert,
                color: theme.colorScheme.onSurfaceVariant,
                size: 20,
              ),
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(),
              visualDensity: VisualDensity.compact,
              onPressed: widget.onMenuTap,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarPlaceholder(ThemeData theme) {
    return Container(
      color: theme.colorScheme.primaryContainer,
      alignment: Alignment.center,
      child: Text(
        (_resolvedDisplayName?.isNotEmpty == true
                ? _resolvedDisplayName![0]
                : (_resolvedUsername?.isNotEmpty == true &&
                          _resolvedUsername != 'Unknown User'
                      ? _resolvedUsername![0]
                      : 'U'))
            .toUpperCase(),
        style: TextStyle(
          color: theme.colorScheme.onPrimaryContainer,
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
      ),
    );
  }

  String _formatTimeAgo(DateTime? date) {
    if (date == null) return '';
    final localDate = date.isUtc ? date.toLocal() : date;
    final now = DateTime.now();

    // Handle clock skew: if the post seems to be in the future, show "Just now"
    if (localDate.isAfter(now)) {
      return 'Just now';
    }

    return timeago.format(localDate);
  }

  Widget _buildSubtitleWidget(ThemeData theme) {
    final postTypeLabel = _getPostTypeLabel(widget.contentType);
    final visibilityLabel = _getVisibilityLabel(widget.visibility);
    final isSpecial = _isSpecialType(widget.contentType);

    if (widget.isSponsored) {
      return Text(
        'Sponsored',
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
        style: TextStyle(
          color: theme.colorScheme.primary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: visibilityLabel,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (postTypeLabel.isNotEmpty) ...[
            TextSpan(
              text: ' • ',
              style: TextStyle(
                color: theme.colorScheme.outline.withValues(alpha: 0.5),
                fontSize: 11,
                fontWeight: FontWeight.w400,
              ),
            ),
            TextSpan(
              text: postTypeLabel,
              style: TextStyle(
                color: isSpecial
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                fontSize: 11,
                fontWeight: isSpecial ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
    );
  }

  String _getPostTypeLabel(String type) {
    if (widget.isSponsored) return 'Sponsored';
    switch (type.toLowerCase()) {
      case 'day_task':
        return 'Daily Task';
      case 'weekly_task':
        return 'Weekly Task';
      case 'long_goal':
        return 'Long Goal';
      case 'bucket_model':
        return 'Bucket List';
      case 'diary_entry':
        return 'Diary Entry';
      case 'poll':
        return 'Poll';
      case 'article':
        return 'Article';
      case 'advertisement':
        return 'Sponsored';
      case 'image':
        return 'Photo';
      case 'video':
        return 'Video';
      case 'audio':
        return 'Audio';
      case 'text':
        return 'Text';
      default:
        final formatted = type.replaceAll('_', ' ');
        return formatted
            .split(' ')
            .map((w) => w.isNotEmpty ? w[0].toUpperCase() + w.substring(1) : '')
            .join(' ');
    }
  }

  bool _isSpecialType(String type) {
    switch (type.toLowerCase()) {
      case 'day_task':
      case 'weekly_task':
      case 'long_goal':
      case 'bucket_model':
      case 'diary_entry':
      case 'poll':
      case 'article':
      case 'advertisement':
        return true;
      default:
        return widget.isSponsored;
    }
  }

  String _getVisibilityLabel(PostVisibility v) {
    switch (v) {
      case PostVisibility.public:
        return 'Public';
      case PostVisibility.followers:
        return 'Followers';
      case PostVisibility.following:
        return 'Following';
      case PostVisibility.private:
        return 'Only Me';
    }
  }

  Widget _buildVisibilityIcon(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    switch (widget.visibility) {
      case PostVisibility.public:
        return Icon(
          Icons.public,
          size: 14,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        );
      case PostVisibility.followers:
        return Icon(
          Icons.people_outline,
          size: 14,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        );
      case PostVisibility.following:
        return Icon(
          Icons.person_add_alt_1_outlined,
          size: 14,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        );
      case PostVisibility.private:
        return Icon(
          Icons.lock_outline,
          size: 14,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        );
    }
  }
}
