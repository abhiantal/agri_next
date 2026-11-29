// ============================================================
// FILE: lib/features/chats/widgets/conversation/bubbles/chat_profile_bubble.dart
// PURPOSE: Dedicated futuristic bubble for shared user profiles in chat
//
// ───────────────────────────────────────────────────────────────────────────
// 📊 DATABASE COLUMNS IN `chat_messages` TABLE:
// ───────────────────────────────────────────────────────────────────────────
// • type: 'shared_content'
// • shared_content_type: 'profile'
// • shared_content_id: UUID of the user's profile
// • metadata: Tiny JSONB snapshot for offline preview
// • text_content: Optional caption typed by sender
//
// ───────────────────────────────────────────────────────────────────────────
// 📦 METADATA JSONB SNAPSHOT:
// ───────────────────────────────────────────────────────────────────────────
// {
//   "title": "Abhi Kumar",        → Display name
//   "category": "@abhikumar",     → Username (prefixed with @)
//   "orgnaization": "Organization Name",   → Organization Name
//   "avatar_url": "https://...",  → Profile avatar URL
//   "snippet": "Building Time Chart App"  → Bio / about text
// }
// ============================================================

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_repository.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../components/message_reply_preview.dart';
import '../components/message_status_ticks.dart' as ticks;
import '../../../providers/chat_ui_provider.dart';
import 'message_bubble_base.dart';

class ChatProfileBubble extends StatefulWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;

  const ChatProfileBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onLongPress,
    this.onDoubleTap,
    this.senderName,
    this.senderAvatar,
    this.showName = false,
    this.showAvatar = false,
  });

  @override
  State<ChatProfileBubble> createState() => _ChatProfileBubbleState();
}

class _ChatProfileBubbleState extends State<ChatProfileBubble> {
  Future<UserProfile?>? _profileFuture;
  bool _isBioExpanded = false;

  static const Color _primaryBlue = Color(0xFF2196F3);

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  @override
  void didUpdateWidget(covariant ChatProfileBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.sharedContentId != widget.message.sharedContentId) {
      _isBioExpanded = false;
      _fetchProfile();
    }
  }

  void _fetchProfile() {
    final id = widget.message.sharedContentId;
    if (id != null && id.isNotEmpty) {
      _profileFuture = ProfileRepository()
          .getProfileById(id)
          .catchError((_) => null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_profileFuture == null) {
      return _buildFromMetadata(context, isDark: isDark);
    }

    return FutureBuilder<UserProfile?>(
      future: _profileFuture,
      builder: (context, snapshot) {
        // Show metadata immediately while fetching
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          if (widget.message.metadata.isNotEmpty) {
            return _buildFromMetadata(context, isDark: isDark);
          }
          return _buildLoading(isDark: isDark);
        }

        if (snapshot.hasError) {
          return _buildFromMetadata(context, isDark: isDark);
        }

        if (snapshot.hasData && snapshot.data != null) {
          final profile = snapshot.data!;
          return _buildCard(
            context,
            isDark: isDark,
            title: profile.displayName.isNotEmpty
                ? profile.displayName
                : profile.username,
            username: profile.username,
            avatarUrl: profile.profileUrl,
            about: profile.about,
            profileId: profile.id,
            profile: profile,
          );
        }

        // Fallback to metadata
        return _buildFromMetadata(context, isDark: isDark);
      },
    );
  }

  // ---------------------------------------------------------------------------
  // BUILD FROM METADATA SNAPSHOT
  // ---------------------------------------------------------------------------

  Widget _buildFromMetadata(BuildContext context, {required bool isDark}) {
    final meta = widget.message.metadata;

    if (meta.isEmpty && widget.message.sharedContentId == null) {
      return _buildUnavailable(context, isDark: isDark);
    }

    // Try full model parsing first
    if (meta.containsKey('email') || meta.containsKey('followers_count')) {
      try {
        final profile = UserProfile.fromJson(meta);
        return _buildCard(
          context,
          isDark: isDark,
          title: profile.displayName.isNotEmpty
              ? profile.displayName
              : profile.username,
          username: profile.username,
          avatarUrl: profile.profileUrl,
          about: profile.about,
          profileId: profile.id,
          profile: profile,
        );
      } catch (_) {}
    }

    // Minimal metadata snapshot fallback
    final title =
        meta['title'] as String? ??
        meta['display_name'] as String? ??
        meta['displayName'] as String? ??
        'User';
    final raw =
        meta['category'] as String? ?? meta['username'] as String? ?? '';
    final username = raw.startsWith('@') ? raw.substring(1) : raw;
    final avatarUrl =
        meta['avatar_url'] as String? ?? meta['profile_url'] as String?;
    final about =
        meta['snippet'] as String? ??
        meta['about'] as String? ??
        meta['bio'] as String?;
    final profileId =
        widget.message.sharedContentId ?? meta['id'] as String? ?? '';

    return _buildCard(
      context,
      isDark: isDark,
      title: title,
      username: username,
      avatarUrl: avatarUrl,
      about: about,
      profileId: profileId,
      profile: null,
    );
  }

  // ---------------------------------------------------------------------------
  // MAIN CARD BUILDER
  // ---------------------------------------------------------------------------

  Widget _buildCard(
    BuildContext context, {
    required bool isDark,
    required String title,
    required String username,
    String? avatarUrl,
    String? about,
    required String profileId,
    UserProfile? profile,
  }) {
    final hasBio = about != null && about.trim().isNotEmpty;
    final uiProvider = context.watch<ChatUIProvider>();
    final chatId = widget.message.chatId;
    final outgoingColor = uiProvider.getOutgoingColor(isDark, chatId: chatId);
    final incomingColor = uiProvider.getIncomingColor(isDark, chatId: chatId);
    final outgoingTextColor = uiProvider.getOutgoingTextColor(
      isDark,
      chatId: chatId,
    );
    final incomingTextColor = uiProvider.getIncomingTextColor(
      isDark,
      chatId: chatId,
    );
    final metaColor = widget.isMe
        ? uiProvider.getOutgoingMetaColor(isDark, chatId: chatId)
        : uiProvider.getIncomingMetaColor(isDark, chatId: chatId);
    final themeData = uiProvider.getThemeData(chatId: chatId);
    final accentColor =
        (themeData['accentColor'] as Color?) ??
        (isDark
            ? themeData['color'] as Color
            : themeData['lightColor'] as Color);

    final baseBg = widget.isMe ? outgoingColor : incomingColor;
    final bgGradient = LinearGradient(
      colors: [
        baseBg.withValues(alpha: isDark ? 0.88 : 0.93),
        (Color.lerp(
                  baseBg,
                  isDark ? Colors.black : Colors.white,
                  widget.isMe ? 0.12 : 0.08,
                ) ??
                baseBg)
            .withValues(alpha: isDark ? 0.80 : 0.88),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final primaryTextColor = widget.isMe
        ? outgoingTextColor
        : incomingTextColor;
    final secondaryTextColor = primaryTextColor.withValues(alpha: 0.78);
    final mutedTextColor = primaryTextColor.withValues(alpha: 0.55);
    final cardBorderColor = widget.isMe
        ? primaryTextColor.withValues(alpha: 0.18)
        : (isDark
              ? accentColor.withValues(alpha: 0.32)
              : accentColor.withValues(alpha: 0.22));

    // Organization info if available
    String? orgText;
    if (profile?.organizationRole != null &&
        profile!.organizationRole!.isNotEmpty &&
        profile.organizationName != null &&
        profile.organizationName!.isNotEmpty) {
      orgText = '${profile.organizationRole} at ${profile.organizationName}';
    } else if (profile?.organizationName != null &&
        profile!.organizationName!.isNotEmpty) {
      orgText = profile.organizationName;
    } else if (profile?.organizationRole != null &&
        profile!.organizationRole!.isNotEmpty) {
      orgText = profile.organizationRole;
    }

    return MessageBubbleBase(
      message: widget.message,
      isMe: widget.isMe,
      onLongPress: widget.onLongPress,
      onDoubleTap: widget.onDoubleTap,
      showName: false,
      showAvatar: widget.showAvatar,
      showTime: false,
      showStatus: false,
      senderName: widget.senderName,
      senderAvatar: widget.senderAvatar,
      padding: EdgeInsets.zero,
      sentColor: Colors.transparent,
      receivedColor: Colors.transparent,
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minWidth: 200, maxWidth: 315),
        decoration: BoxDecoration(
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cardBorderColor, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: isDark ? 0.16 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── SENDER NAME (for groups/communities) ──
              if (widget.showName && widget.senderName != null && !widget.isMe)
                GestureDetector(
                  onTap: () {
                    if (widget.message.senderId.isNotEmpty) {
                      HapticFeedback.lightImpact();
                      context.pushNamed(
                        'otherUserProfileScreen',
                        pathParameters: {'userId': widget.message.senderId},
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                    child: Text(
                      widget.senderName!,
                      style: TextStyle(
                        color: _hashColor(widget.senderName!),
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        letterSpacing: 0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),

              // ── REPLY PREVIEW ──
              if (widget.message.replyToId != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: MessageReplyPreview(
                    replyToId: widget.message.replyToId!,
                    isMe: widget.isMe,
                  ),
                ),

              // ── FUTURISTIC CYBER HEADER ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.09),
                  border: Border(
                    bottom: BorderSide(
                      color: accentColor.withValues(alpha: 0.16),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4.5),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        Icons.fingerprint_rounded,
                        size: 13.5,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      'SHARED PROFILE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: accentColor,
                        letterSpacing: 1.0,
                      ),
                    ),
                    if (profile?.subscriptionTier != null &&
                        profile!.subscriptionTier.isNotEmpty &&
                        profile.subscriptionTier != 'free') ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFB300), Color(0xFFFF8008)],
                          ),
                          borderRadius: BorderRadius.circular(4),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(
                                0xFFFFB300,
                              ).withValues(alpha: 0.4),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: Text(
                          profile.subscriptionTier.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                          width: 0.7,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.alternate_email_rounded,
                            size: 9.5,
                            color: (widget.isMe || isDark)
                                ? Colors.white.withValues(alpha: 0.7)
                                : const Color(0xFF64748B),
                          ),
                          const SizedBox(width: 2),
                          Text(
                            username.isNotEmpty ? username : 'user',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: (widget.isMe || isDark)
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : const Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── IDENTITY SECTION (Avatar + Name + Handle) ──
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Double-ring futuristic avatar
                    _buildFuturisticAvatar(
                      avatarUrl: avatarUrl,
                      name: title,
                      onTap: () =>
                          _handleViewProfile(context, profileId: profileId),
                    ),
                    const SizedBox(width: 12),

                    // Name + Handle + Org info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: primaryTextColor,
                                    letterSpacing: 0.2,
                                    height: 1.25,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (profile?.subscriptionTier == 'pro' ||
                                  profile?.subscriptionTier == 'elite') ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.verified_rounded,
                                  size: 14,
                                  color: Color(0xFF38BDF8),
                                ),
                              ],
                            ],
                          ),
                          if (username.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              '@$username',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFA78BFA),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          if (orgText != null && orgText.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Icon(
                                  Icons.business_center_outlined,
                                  size: 11,
                                  color: mutedTextColor,
                                ),
                                const SizedBox(width: 3.5),
                                Expanded(
                                  child: Text(
                                    orgText,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: mutedTextColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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

              // ── SOCIAL STATS BAR (When Available) ──
              if (profile != null &&
                  (profile.socialStats.followersCount > 0 ||
                      profile.socialStats.postsCount > 0 ||
                      profile.socialStats.followingCount > 0))
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (profile.socialStats.postsCount > 0)
                        _buildStatBadge(
                          icon: Icons.grid_view_rounded,
                          count: profile.socialStats.postsCount,
                          label: 'Posts',
                          isDark: isDark,
                        ),
                      if (profile.socialStats.followersCount > 0)
                        _buildStatBadge(
                          icon: Icons.people_outline_rounded,
                          count: profile.socialStats.followersCount,
                          label: 'Followers',
                          isDark: isDark,
                        ),
                      if (profile.socialStats.followingCount > 0)
                        _buildStatBadge(
                          icon: Icons.person_add_alt_1_outlined,
                          count: profile.socialStats.followingCount,
                          label: 'Following',
                          isDark: isDark,
                        ),
                    ],
                  ),
                ),

              // ── BIO SECTION WITH READ MORE FEATURE ──
              if (hasBio)
                _buildBioSection(
                  context: context,
                  about: about,
                  isDark: isDark,
                  secondaryTextColor: secondaryTextColor,
                  accentColor: accentColor,
                ),

              // ── OPTIONAL SENDER CUSTOM MESSAGE CAPTION ──
              if (widget.message.textContent != null &&
                  widget.message.textContent!.isNotEmpty &&
                  widget.message.textContent != about)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: (widget.isMe || isDark)
                          ? Colors.white.withValues(alpha: 0.05)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (widget.isMe || isDark)
                            ? Colors.white.withValues(alpha: 0.1)
                            : const Color(0xFFE2E8F0),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 12,
                          color: (widget.isMe || isDark)
                              ? Colors.white60
                              : Colors.black45,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            widget.message.textContent!,
                            style: TextStyle(
                              fontSize: 12,
                              fontStyle: FontStyle.italic,
                              color: (widget.isMe || isDark)
                                  ? Colors.white.withValues(alpha: 0.9)
                                  : const Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // ── FUTURISTIC ACTION FOOTER ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () =>
                              _handleViewProfile(context, profileId: profileId),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'View Profile',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: accentColor,
                                      decoration: TextDecoration.underline,
                                      decorationColor: accentColor.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 13,
                                  color: accentColor,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Timestamp + delivery ticks
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (widget.message.isPinned)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.push_pin_rounded,
                              size: 11,
                              color: Colors.amber.withValues(alpha: 0.9),
                            ),
                          ),
                        if (widget.message.isEdited)
                          Padding(
                            padding: const EdgeInsets.only(right: 3),
                            child: Text(
                              'edited',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontStyle: FontStyle.italic,
                                color: metaColor.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                        Text(
                          _formatTime(widget.message.sentAt),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: metaColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (widget.isMe) ...[
                          const SizedBox(width: 3),
                          ticks.MessageStatusTicks(
                            status: _mapStatus(widget.message.status),
                            size: 12,
                            color: metaColor,
                            readColor: accentColor,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // BIO SECTION WITH READ MORE FEATURE
  // ---------------------------------------------------------------------------

  Widget _buildBioSection({
    required BuildContext context,
    required String about,
    required bool isDark,
    required Color secondaryTextColor,
    Color? accentColor,
  }) {
    final effectiveAccent = accentColor ?? const Color(0xFFA29BFE);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: (widget.isMe || isDark)
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: effectiveAccent.withValues(alpha: isDark ? 0.22 : 0.28),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.format_quote_rounded,
                size: 13,
                color: effectiveAccent,
              ),
              const SizedBox(width: 4),
              Text(
                'BIO',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: effectiveAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) {
              final bioStyle = TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: secondaryTextColor,
              );

              final textSpan = TextSpan(text: about, style: bioStyle);
              final textPainter = TextPainter(
                text: textSpan,
                maxLines: 2,
                textDirection: Directionality.of(context),
              )..layout(maxWidth: constraints.maxWidth);

              final bool canExpand =
                  textPainter.didExceedMaxLines || about.length > 75;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeInOut,
                    alignment: Alignment.topCenter,
                    child: Text(
                      about,
                      style: bioStyle,
                      maxLines: _isBioExpanded ? null : 2,
                      overflow: _isBioExpanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                    ),
                  ),
                  if (canExpand)
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _isBioExpanded = !_isBioExpanded;
                        });
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 5, bottom: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _isBioExpanded ? 'Show less' : 'Read more',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _primaryBlue,
                                decoration: TextDecoration.underline,
                                decorationColor: Color(0x992196F3),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              _isBioExpanded
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 14,
                              color: _primaryBlue,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // STATS BADGE BUILDER
  // ---------------------------------------------------------------------------

  Widget _buildStatBadge({
    required IconData icon,
    required int count,
    required String label,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: (widget.isMe || isDark)
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: (widget.isMe || isDark)
              ? Colors.white.withValues(alpha: 0.1)
              : const Color(0xFFE2E8F0),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10.5, color: const Color(0xFFA78BFA)),
          const SizedBox(width: 3.5),
          Flexible(
            child: Text(
              '${_formatCompactNumber(count)} $label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: (widget.isMe || isDark)
                    ? Colors.white.withValues(alpha: 0.8)
                    : const Color(0xFF334155),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // FUTURISTIC AVATAR BUILDER
  // ---------------------------------------------------------------------------

  Widget _buildFuturisticAvatar({
    String? avatarUrl,
    required String name,
    VoidCallback? onTap,
  }) {
    const double size = 52;
    final initials = name.isNotEmpty
        ? name.trim().split(' ').take(2).map((w) => w[0].toUpperCase()).join()
        : '?';

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [
                  Color(0xFF38BDF8),
                  Color(0xFF8B5CF6),
                  Color(0xFFEC4899),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.35),
                  blurRadius: 10,
                  spreadRadius: 0.5,
                ),
              ],
            ),
            padding: const EdgeInsets.all(2), // Outer neon border
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF0F172A), // Inner dark bezel
              ),
              padding: const EdgeInsets.all(1.5),
              child: ClipOval(
                child: avatarUrl != null && avatarUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: avatarUrl,
                        fit: BoxFit.cover,
                        width: size,
                        height: size,
                        errorWidget: (_, _, _) => Center(
                          child: Text(
                            initials,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          initials,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
              ),
            ),
          ),
          // Futuristic online pulse dot
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: const Color(0xFF00E676),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF0F172A), width: 2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00E676).withValues(alpha: 0.6),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // LOADING / UNAVAILABLE STATES
  // ---------------------------------------------------------------------------

  Widget _buildLoading({required bool isDark}) {
    final uiProvider = context.watch<ChatUIProvider>();
    final chatId = widget.message.chatId;
    final outgoingColor = uiProvider.getOutgoingColor(isDark, chatId: chatId);
    final incomingColor = uiProvider.getIncomingColor(isDark, chatId: chatId);
    final themeData = uiProvider.getThemeData(chatId: chatId);
    final accentColor =
        (themeData['accentColor'] as Color?) ??
        (isDark
            ? themeData['color'] as Color
            : themeData['lightColor'] as Color);

    return MessageBubbleBase(
      message: widget.message,
      isMe: widget.isMe,
      onLongPress: widget.onLongPress,
      onDoubleTap: widget.onDoubleTap,
      showName: false,
      showTime: false,
      showStatus: false,
      showAvatar: widget.showAvatar,
      senderName: widget.senderName,
      senderAvatar: widget.senderAvatar,
      padding: EdgeInsets.zero,
      sentColor: Colors.transparent,
      receivedColor: Colors.transparent,
      child: Container(
        width: 220,
        height: 110,
        decoration: BoxDecoration(
          color: widget.isMe ? outgoingColor : incomingColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: widget.isMe
                ? Colors.white.withValues(alpha: 0.18)
                : accentColor.withValues(alpha: 0.25),
            width: 1.2,
          ),
        ),
        child: const Center(
          child: FuturisticLoadingIndicator(strokeWidth: 2, radius: 14),
        ),
      ),
    );
  }

  Widget _buildUnavailable(BuildContext context, {required bool isDark}) {
    final uiProvider = context.watch<ChatUIProvider>();
    final textColor = widget.isMe
        ? uiProvider.getOutgoingTextColor(isDark, chatId: widget.message.chatId)
        : uiProvider.getIncomingTextColor(
            isDark,
            chatId: widget.message.chatId,
          );
    final mutedColor = textColor.withValues(alpha: 0.7);

    return MessageBubbleBase(
      message: widget.message,
      isMe: widget.isMe,
      onLongPress: widget.onLongPress,
      onDoubleTap: widget.onDoubleTap,
      showAvatar: widget.showAvatar,
      senderName: widget.senderName,
      senderAvatar: widget.senderAvatar,
      padding: const EdgeInsets.all(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: textColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.person_off_outlined, color: mutedColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Profile unavailable',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: textColor,
                  ),
                ),
                Text(
                  'This profile could not be loaded.',
                  style: TextStyle(fontSize: 11.5, color: mutedColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // NAVIGATION
  // ---------------------------------------------------------------------------

  void _handleViewProfile(BuildContext context, {required String profileId}) {
    HapticFeedback.lightImpact();
    if (profileId.isEmpty) {
      AppSnackbar.warning(
        'Profile unavailable',
        description: 'This profile ID is missing.',
      );
      return;
    }
    bool isConnected = true;
    try {
      isConnected = context.read<ChatMessageProvider>().isConnected;
    } catch (_) {}
    if (!isConnected) {
      HapticFeedback.mediumImpact();
      AppSnackbar.warning(
        'Offline Mode',
        description: 'Viewing profiles requires an active internet connection.',
      );
      return;
    }
    context.pushNamed(
      'otherUserProfileScreen',
      pathParameters: {'userId': profileId},
    );
  }

  // ---------------------------------------------------------------------------
  // HELPERS
  // ---------------------------------------------------------------------------

  String _formatCompactNumber(int number) {
    if (number >= 1000000) {
      return '${(number / 1000000).toStringAsFixed(1).replaceAll('.0', '')}M';
    } else if (number >= 1000) {
      return '${(number / 1000).toStringAsFixed(1).replaceAll('.0', '')}k';
    }
    return '$number';
  }

  String _formatTime(DateTime date) =>
      TimePickerHelper.formatTimeString(date, lowercaseAmPm: true);

  Color _hashColor(String name) {
    final colors = [
      const Color(0xFF1F6FEB),
      const Color(0xFFD97706),
      const Color(0xFF7C3AED),
      const Color(0xFF0D9488),
      const Color(0xFFDB2777),
      const Color(0xFF4F46E5),
      const Color(0xFF0891B2),
      const Color(0xFF16A34A),
    ];
    return colors[name.hashCode.abs() % colors.length];
  }

  ticks.MessageStatus _mapStatus(dynamic chatMessageStatus) {
    if (chatMessageStatus is ticks.MessageStatus) return chatMessageStatus;
    final s = chatMessageStatus.toString().split('.').last;
    return ticks.MessageStatus.values.firstWhere(
      (e) => e.name == s,
      orElse: () => ticks.MessageStatus.sent,
    );
  }
}
