import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart'
    hide AppSnackbar, FuturisticLoadingIndicator, logE;

// ============================================================
// USER AVATAR - CORE WIDGET
// ============================================================

class UserAvatar extends StatefulWidget {
  final String? imageUrl;
  final String? name;
  final double size;
  final bool isGroup;
  final bool isCommunity;
  final VoidCallback? onTap;

  static final Map<String, String> _avatarUrlCache = {};

  static String? resolveAvatarUrlSync(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    final clean = path.trim();
    if (_avatarUrlCache.containsKey(clean)) return _avatarUrlCache[clean];

    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      _avatarUrlCache[clean] = clean;
      return clean;
    }

    if (!clean.startsWith('http') &&
        (clean.startsWith('/') ||
            clean.contains(':\\') ||
            clean.contains(':/'))) {
      if (File(clean).existsSync()) {
        _avatarUrlCache[clean] = clean;
        return clean;
      }
    }

    // Fast-path Supabase user-avatars public bucket mapping
    try {
      String storagePath = clean.replaceAll('\\', '/');
      const bucketName = 'user-avatars';
      if (storagePath.startsWith('$bucketName/')) {
        storagePath = storagePath.substring(bucketName.length + 1);
      }
      final publicUrl = Supabase.instance.client.storage
          .from(bucketName)
          .getPublicUrl(storagePath);
      if (publicUrl.isNotEmpty) {
        _avatarUrlCache[clean] = publicUrl;
        return publicUrl;
      }
    } catch (_) {}

    return clean;
  }

  const UserAvatar({
    super.key,
    this.imageUrl,
    this.name,
    this.size = 40,
    this.isGroup = false,
    this.isCommunity = false,
    this.onTap,
  });

  @override
  State<UserAvatar> createState() => _UserAvatarState();
}

class _UserAvatarState extends State<UserAvatar> {
  String? _resolvedUrl;

  @override
  void initState() {
    super.initState();
    _resolvedUrl = UserAvatar.resolveAvatarUrlSync(widget.imageUrl);
    if (_resolvedUrl == null || !_resolvedUrl!.startsWith('http')) {
      _resolveUrl();
    }
  }

  @override
  void didUpdateWidget(UserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _resolvedUrl = UserAvatar.resolveAvatarUrlSync(widget.imageUrl);
      if (_resolvedUrl == null || !_resolvedUrl!.startsWith('http')) {
        _resolveUrl();
      }
    }
  }

  Future<void> _resolveUrl() async {
    if (widget.imageUrl == null || widget.imageUrl!.isEmpty) {
      if (mounted) setState(() => _resolvedUrl = null);
      return;
    }

    try {
      final validUrl = await UniversalMediaService().getValidAvatarUrl(
        widget.imageUrl,
      );
      if (validUrl != null && validUrl.isNotEmpty) {
        UserAvatar._avatarUrlCache[widget.imageUrl!] = validUrl;
      }
      if (mounted) {
        setState(() {
          _resolvedUrl = validUrl ?? widget.imageUrl;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _resolvedUrl = widget.imageUrl; // Fallback
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: (widget.isGroup || widget.isCommunity)
              ? const Color(0xFF3B82F6)
              : Colors.primaries[(widget.name?.hashCode.abs() ?? 0) %
                  Colors.primaries.length],
          shape: BoxShape.circle,
        ),
        child: _resolvedUrl != null && _resolvedUrl!.isNotEmpty
            ? ClipOval(child: _buildImage())
            : _buildPlaceholder(),
      ),
    );
  }

  Widget _buildImage() {
    if (_resolvedUrl == null || _resolvedUrl!.isEmpty) {
      return _buildPlaceholder();
    }

    final url = _resolvedUrl!;
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return CachedNetworkImage(
        imageUrl: url,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        memCacheWidth: (widget.size * 2.5).round(),
        memCacheHeight: (widget.size * 2.5).round(),
        fadeInDuration: const Duration(milliseconds: 120),
        fadeOutDuration: Duration.zero,
        placeholder: (context, url) => _buildPlaceholder(),
        errorWidget: (context, url, error) => _buildPlaceholder(),
      );
    }

    final file = File(url);
    if (file.existsSync()) {
      return Image.file(
        file,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _buildPlaceholder(),
      );
    }

    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    final color = (widget.isGroup || widget.isCommunity)
        ? const Color(0xFF3B82F6)
        : Colors.primaries[(widget.name?.hashCode.abs() ?? 0) %
            Colors.primaries.length];

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.9),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: widget.isGroup
            ? Icon(Icons.group_rounded,
                size: widget.size * 0.5, color: Colors.white)
            : widget.isCommunity
                ? Icon(Icons.people_alt_rounded,
                    size: widget.size * 0.5, color: Colors.white)
                : Text(
                    _getInitials(),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: widget.size * 0.38,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
      ),
    );
  }

  String _getInitials() {
    if (widget.name == null || widget.name!.isEmpty) return '?';
    final name = widget.name!.trim();
    if (name.isEmpty) return '?';

    final words = name.split(RegExp(r'\s+'));
    if (words.length >= 2) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length.clamp(0, 2)).toUpperCase();
  }
}

enum UserFollowCategory {
  mutual,
  following,
  follower,
  other,
  none;

  static UserFollowCategory fromStatusCheck({
    required bool iFollow,
    required bool theyFollow,
    bool isMutual = false,
  }) {
    if (isMutual || (iFollow && theyFollow)) return UserFollowCategory.mutual;
    if (iFollow) return UserFollowCategory.following;
    if (theyFollow) return UserFollowCategory.follower;
    return UserFollowCategory.other;
  }

  String get label {
    switch (this) {
      case UserFollowCategory.mutual:
        return 'Friends';
      case UserFollowCategory.following:
        return 'Following';
      case UserFollowCategory.follower:
        return 'Follows you';
      case UserFollowCategory.other:
        return 'Other';
      case UserFollowCategory.none:
        return '';
    }
  }

  Color get primaryColor {
    switch (this) {
      case UserFollowCategory.mutual:
        return const Color(0xFF10B981); // Emerald Green
      case UserFollowCategory.following:
        return const Color(0xFF06B6D4); // Cyan
      case UserFollowCategory.follower:
        return const Color(0xFFA855F7); // Purple
      case UserFollowCategory.other:
        return const Color(0xFF94A3B8); // Slate Grey
      case UserFollowCategory.none:
        return Colors.transparent;
    }
  }
}

// ============================================================
// USER AVATAR CACHED - ENHANCED WRAPPER
// ============================================================

class UserAvatarCached extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final double size;
  final bool isGroup;
  final bool isCommunity;
  final bool isOnline;
  final bool isTyping;
  final bool showOnlineStatus;
  final bool showStoryRing;
  final bool hasUnseenStory;
  final bool isUploadingStory;
  final UserFollowCategory followCategory;
  final bool showFollowRing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? heroTag;
  final double borderRadius;
  final bool showBorder;
  final Color? borderColor;

  const UserAvatarCached({
    super.key,
    required this.imageUrl,
    required this.name,
    this.size = 40,
    this.isGroup = false,
    this.isCommunity = false,
    this.isOnline = false,
    this.isTyping = false,
    this.showOnlineStatus = false,
    this.showStoryRing = false,
    this.hasUnseenStory = false,
    this.isUploadingStory = false,
    this.followCategory = UserFollowCategory.none,
    this.showFollowRing = false,
    this.onTap,
    this.onLongPress,
    this.heroTag,
    this.borderRadius = 0,
    this.showBorder = false,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Widget avatar = UserAvatar(
      imageUrl: imageUrl,
      name: name,
      size: size,
      isGroup: isGroup,
      isCommunity: isCommunity,
      onTap: onTap,
    );

    // Follow category indicator ring
    if (showFollowRing && followCategory != UserFollowCategory.none && !isGroup && !isCommunity) {
      if (followCategory == UserFollowCategory.mutual) {
        avatar = Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF00E5FF), Color(0xFF10B981)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF10B981).withValues(alpha: 0.35),
                blurRadius: 5,
                spreadRadius: 0.5,
              ),
            ],
          ),
          child: avatar,
        );
      } else if (followCategory == UserFollowCategory.following) {
        avatar = Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFF06B6D4),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF06B6D4).withValues(alpha: 0.3),
                blurRadius: 4,
              ),
            ],
          ),
          child: avatar,
        );
      } else if (followCategory == UserFollowCategory.follower) {
        avatar = Container(
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: const Color(0xFFA855F7),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFA855F7).withValues(alpha: 0.3),
                blurRadius: 4,
              ),
            ],
          ),
          child: avatar,
        );
      } else if (followCategory == UserFollowCategory.other) {
        avatar = Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.black.withValues(alpha: 0.12),
              width: 1.5,
            ),
          ),
          child: avatar,
        );
      }
    }

    // Border
    if (showBorder) {
      avatar = Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: borderColor ?? colorScheme.surface,
          shape: BoxShape.circle,
        ),
        child: avatar,
      );
    }

    // Story ring
    if (showStoryRing) {
      avatar = Container(
        padding: EdgeInsets.all(hasUnseenStory ? 3 : 2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: hasUnseenStory
              ? SweepGradient(
                  colors: [
                    colorScheme.primary,
                    colorScheme.secondary,
                    colorScheme.tertiary,
                    colorScheme.primary,
                  ],
                )
              : null,
          color: hasUnseenStory ? null : Colors.grey.shade300,
        ),
        child: avatar,
      );
    }

    // Hero
    if (heroTag != null) {
      avatar = Hero(tag: heroTag!, child: avatar);
    }

    // Online/Typing status
    if (showOnlineStatus && (isOnline || isTyping)) {
      avatar = Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              width: size * 0.25,
              height: size * 0.25,
              decoration: BoxDecoration(
                color: isTyping ? colorScheme.primary : const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(
                  color: colorScheme.surface,
                  width: size * 0.04,
                ),
              ),
              child: isTyping
                  ? Center(
                      child: SizedBox(
                        width: size * 0.1,
                        height: size * 0.1,
                        child: const FuturisticLoadingIndicator(
                          strokeWidth: 1.5,
                          color: Colors.white,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ],
      );
    }

    return avatar;
  }
}
