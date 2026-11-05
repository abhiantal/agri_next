// =============================================================================
// FILE: lib/features/chats/widgets/conversation/bubbles/chat_post_bubble.dart
// PURPOSE: Rich message bubble for shared posts (Time Chart posts & external platforms)
//
// ── DATA SCHEMA: chat_messages (type: 'shared_content', shared_content_type: 'post') ──
// When a post is shared into a chat, a compact snapshot is stored in the
// `chat_messages.metadata` column (JSONB).
//
// [STORED IN TABLE (chat_messages.metadata)]        [RENDERED ON UI (ChatPostBubble)]
// ─────────────────────────────────────────────    ────────────────────────────────────
// • id             : "fc323b1a-..." (UUID)         → Navigation target (_openPostInFeed)
// • user_id        : "569f92fd-..." (UUID)         → Author profile navigation / lookup
// • username       : "Nimitraj" (String)           → Author handle "@Nimitraj" in header
// • display_name   : "Nimit raj" (String)          → Author display name in header
// • profile_url    : "https://...jpg" (URL/path)   → UserAvatarCached avatar with caching
// • post_type      : "bucket_model" (Enum string)  → Themed category badge with custom icon & color
// • source_id      : "20a81830-..." (UUID)         → Origin item ID (e.g. bucket list item)
// • source_type    : "bucket_model" (String)       → Origin badge (e.g. "BUCKET LIST", "DAILY TASK")
// • caption        : "🤖 AI is changing..." (Text) → Rich formatted caption with cleaned mentions
// • media.items[]  : [{ url, type, ... }]          → UniversalMediaService resolved image/video
// • published_at   : "2026-09-19T..." (ISO Date)   → Published relative time chip (e.g. "2d", "Sep 19")
// • visibility     : "public" (String)             → Visibility icon (globe for public)
// • reactions_count: { total: N, like: N, ... }   → Footer reactions / like count with heart icon
// • comments_count : 0 (int)                       → Footer comments count with chat bubble icon
// • views_count    : 2 (int)                       → Footer views count with eye icon
// • poll_data      : { ... } (Optional)            → Mini poll card preview with progress bars
// • article_data   : { ... } (Optional)            → Article banner & headline preview
//
// [FILTERED OUT FROM STORAGE (Irrelevant ephemeral fields)]
// • user_reaction  : Viewer-specific reaction (null or specific to sender only)
// • has_reacted    : Viewer-specific reaction state
// • has_saved      : Viewer-specific bookmark state
// • ad_data        : null when not sponsored
// • include_calendar / include_gallery: Internal sync flags
// =============================================================================

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/repositories/post_repository.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/features/social/post/widgets/helper/post_caption.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../common/user_avatar_cached.dart';
import '../../../utils/chat_date_utils.dart';
import '../components/message_reply_preview.dart';
import '../components/message_status_ticks.dart' as ticks;
import 'package:provider/provider.dart';
import '../../../providers/chat_ui_provider.dart';
import 'message_bubble_base.dart';

class ChatPostBubble extends StatefulWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;

  const ChatPostBubble({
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
  State<ChatPostBubble> createState() => _ChatPostBubbleState();
}

class _ChatPostBubbleState extends State<ChatPostBubble> {
  Future<FeedPost?>? _postFuture;
  bool _isCaptionExpanded = false;

  @override
  void initState() {
    super.initState();
    _fetchPost();
  }

  void _fetchPost() {
    final postId = widget.message.sharedContentId;
    if (postId != null && postId.isNotEmpty) {
      _postFuture = PostRepository().getFeedPostById(postId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    // Check if external platform link
    final externalLink = _extractExternalLink();

    if (externalLink != null) {
      return _buildExternalPostCard(
        context,
        externalLink,
        isDark: isDark,
        colorScheme: colorScheme,
      );
    }

    // Otherwise render internal Time Chart post
    return _buildInternalPostCard(
      context,
      isDark: isDark,
      colorScheme: colorScheme,
    );
  }

  // ---------------------------------------------------------------------------
  // 1. INTERNAL TIME CHART POST CARD
  // ---------------------------------------------------------------------------

  Widget _buildInternalPostCard(
    BuildContext context, {
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
    if (_postFuture == null) {
      return _buildInternalPostFromMetadata(
        context,
        isDark: isDark,
        colorScheme: colorScheme,
      );
    }

    return FutureBuilder<FeedPost?>(
      future: _postFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          // If metadata exists, render immediately with metadata
          if (widget.message.metadata.isNotEmpty) {
            return _buildInternalPostFromMetadata(
              context,
              isDark: isDark,
              colorScheme: colorScheme,
            );
          }
          return _buildLoadingBubble(isDark: isDark, colorScheme: colorScheme);
        }

        if (snapshot.hasError) {
          return _buildInternalPostFromMetadata(
            context,
            isDark: isDark,
            colorScheme: colorScheme,
          );
        }

        if (snapshot.hasData && snapshot.data != null) {
          final feedPost = snapshot.data!;
          return _buildPostCardContent(
            context,
            post: feedPost.post,
            authorName:
                feedPost.displayName ??
                feedPost.username ??
                feedPost.post.displayName ??
                feedPost.post.username ??
                'User',
            authorAvatar: feedPost.profileUrl ?? feedPost.post.profileUrl,
            authorUsername: feedPost.username ?? feedPost.post.username,
            isDark: isDark,
            colorScheme: colorScheme,
          );
        }

        // Fallback to metadata
        return _buildInternalPostFromMetadata(
          context,
          isDark: isDark,
          colorScheme: colorScheme,
        );
      },
    );
  }

  Widget _buildInternalPostFromMetadata(
    BuildContext context, {
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
    final meta = widget.message.metadata;
    if (meta.isEmpty) {
      return _buildUnavailableCard(
        context,
        title: 'Post unavailable',
        subtitle: 'This post may have been deleted or is private.',
        isDark: isDark,
      );
    }

    try {
      final post = PostModel.fromJson(meta);
      return _buildPostCardContent(
        context,
        post: post,
        authorName: post.displayName ?? post.username ?? 'User',
        authorAvatar: post.profileUrl,
        authorUsername: post.username,
        isDark: isDark,
        colorScheme: colorScheme,
      );
    } catch (_) {
      return _buildUnavailableCard(
        context,
        title: 'Post unavailable',
        subtitle: 'Unable to preview this shared post.',
        isDark: isDark,
      );
    }
  }

  Widget _buildPostCardContent(
    BuildContext context, {
    required PostModel post,
    required String authorName,
    String? authorAvatar,
    String? authorUsername,
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
    final String? caption = post.caption?.isNotEmpty == true
        ? post.caption
        : null;

    final typeInfo = _getPostTypeInfo(post);
    final int totalLikes =
        (post.reactionsCountRaw?['total'] as num?)?.toInt() ??
        (post.likesCount > 0
            ? post.likesCount
            : (post.reactionsCountRaw?['like'] as num?)?.toInt() ?? 0);
    final int commentsCount = post.commentsCount;
    final int viewsCount = post.viewsCount;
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
        baseBg,
        Color.lerp(
              baseBg,
              isDark ? Colors.black : Colors.white,
              widget.isMe ? 0.12 : 0.08,
            ) ??
            baseBg,
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final primaryTextColor = widget.isMe
        ? outgoingTextColor
        : incomingTextColor;
    final secondaryTextColor = primaryTextColor.withValues(alpha: 0.75);
    final cardBorderColor = widget.isMe
        ? primaryTextColor.withValues(alpha: 0.16)
        : (isDark
              ? accentColor.withValues(alpha: 0.25)
              : accentColor.withValues(alpha: 0.15));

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
        constraints: const BoxConstraints(minWidth: 260, maxWidth: 315),
        decoration: BoxDecoration(
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cardBorderColor, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── SENDER NAME (Inside Card for Groups/Communities) ──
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
                        color: _getSenderColor(widget.senderName!),
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        letterSpacing: 0.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),

              // Reply preview if any
              if (widget.message.replyToId != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: MessageReplyPreview(
                    replyToId: widget.message.replyToId!,
                    isMe: widget.isMe,
                  ),
                ),

              // ── HEADER: Author & Themed Platform Badge ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    // Author Avatar
                    UserAvatarCached(
                      imageUrl: authorAvatar,
                      name: authorName,
                      size: 32,
                    ),
                    const SizedBox(width: 8),

                    // Author Name & Username & Relative Time & Visibility
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            authorName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: primaryTextColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Row(
                            children: [
                              if (authorUsername != null &&
                                  authorUsername.isNotEmpty) ...[
                                Flexible(
                                  child: Text(
                                    '@$authorUsername',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: secondaryTextColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  ' • ',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: secondaryTextColor.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                ),
                              ],
                              Text(
                                ChatDateUtils.formatRelativeShort(
                                  post.publishedAt,
                                ),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: secondaryTextColor,
                                ),
                              ),
                              if (post.visibility == PostVisibility.public) ...[
                                const SizedBox(width: 3.5),
                                Icon(
                                  Icons.public_rounded,
                                  size: 10.5,
                                  color: secondaryTextColor.withValues(
                                    alpha: 0.7,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Themed Type Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: typeInfo.color.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: typeInfo.color.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            typeInfo.icon,
                            size: 10.5,
                            color: typeInfo.color,
                          ),
                          const SizedBox(width: 3.5),
                          Text(
                            typeInfo.label,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              color: typeInfo.color,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── CAPTION (Positioned above media, matching post card with Read More) ──
              if (caption != null && caption.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
                  child: PostCaption(
                    text: caption,
                    hashtags: post.hashtags,
                    mentions: post.mentionedUsernames,
                    isExpanded: _isCaptionExpanded,
                    onExpandToggle: () => setState(
                      () => _isCaptionExpanded = !_isCaptionExpanded,
                    ),
                    maxLines: 2,
                    textStyle: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      letterSpacing: 0.2,
                      color: primaryTextColor,
                    ),
                    mentionStyle: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                    hashtagStyle: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ),

              // ── MEDIA SECTION (Using EnhancedMediaDisplay from media_utility) ──
              if (post.media.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 6),
                  child: EnhancedMediaDisplay(
                    mediaFiles: post.media
                        .map(
                          (m) => EnhancedMediaFile.fromUrl(
                            id: m.id.isNotEmpty ? m.id : m.url,
                            url: m.url,
                            fileName: m.url.split('/').last,
                            thumbnailUrl: m.thumbnail,
                          ),
                        )
                        .toList(),
                    config: MediaDisplayConfig(
                      layoutMode: post.media.length == 1
                          ? MediaLayoutMode.single
                          : MediaLayoutMode.carousel,
                      mediaBucket: post.mediaBucket,
                      allowFullScreen: true,
                      allowDelete: false,
                      showDate: false,
                      showFileName: false,
                      showFileSize: false,
                      maxHeight: 280,
                      borderRadius: 12,
                    ),
                  ),
                ),

              // User's custom message text with the share (if any)
              if (widget.message.textContent != null &&
                  widget.message.textContent!.isNotEmpty &&
                  widget.message.textContent != post.caption)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Text(
                    widget.message.textContent!,
                    style: TextStyle(
                      fontSize: 13,
                      color: secondaryTextColor,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),

              // ── OPTIONAL POLL PREVIEW ──
              if (post.pollData != null) _buildPollPreview(post.pollData!),

              // ── STATS & VIEW ACTION FOOTER ──
              Container(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.04),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        // "View post" action link
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _openPostInFeed(context, post),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'View post',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: accentColor,
                                      decoration: TextDecoration.underline,
                                      decorationColor: accentColor.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 3),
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

                        const Spacer(),

                        // Likes / Total Reactions
                        _buildStatChip(
                          icon: Icons.favorite_rounded,
                          iconColor: totalLikes > 0
                              ? Colors.redAccent
                              : secondaryTextColor,
                          label: '$totalLikes',
                          labelColor: secondaryTextColor,
                        ),
                        const SizedBox(width: 10),

                        // Comments
                        _buildStatChip(
                          icon: Icons.chat_bubble_outline_rounded,
                          iconColor: commentsCount > 0
                              ? accentColor
                              : secondaryTextColor,
                          label: '$commentsCount',
                          labelColor: secondaryTextColor,
                        ),
                        const SizedBox(width: 10),

                        // Views Count
                        _buildStatChip(
                          icon: Icons.remove_red_eye_outlined,
                          iconColor: secondaryTextColor,
                          label: '$viewsCount',
                          labelColor: secondaryTextColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),

                    // Embedded message timestamp and delivery ticks inside the card
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (widget.message.isPinned)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.push_pin_rounded,
                              size: 10,
                              color: Colors.amber.withValues(alpha: 0.9),
                            ),
                          ),
                        if (widget.message.isStarred)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.star_rounded,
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
                                fontSize: 9,
                                fontStyle: FontStyle.italic,
                                color: metaColor.withValues(alpha: 0.7),
                              ),
                            ),
                          ),
                        Text(
                          ChatDateUtils.formatMessageTime(
                            widget.message.sentAt,
                          ),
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
                            status: _mapMessageStatus(widget.message.status),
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

  Widget _buildStatChip({
    required IconData icon,
    required Color iconColor,
    required String label,
    Color? labelColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: iconColor),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: labelColor ?? Colors.white70,
          ),
        ),
      ],
    );
  }

  ({String label, IconData icon, Color color}) _getPostTypeInfo(
    PostModel post,
  ) {
    if (post.postType == PostType.reel ||
        (post.media.isNotEmpty && post.media.first.type == 'reel')) {
      return (
        label: 'REEL',
        icon: Icons.movie_filter_rounded,
        color: const Color(0xFFFF3366),
      );
    }
    if (post.postType == PostType.story ||
        (post.media.isNotEmpty && post.media.first.type == 'story')) {
      return (
        label: 'STORY',
        icon: Icons.history_toggle_off_rounded,
        color: const Color(0xFFFF85A1),
      );
    }
    switch (post.postType) {
      case PostType.bucket_model:
        return (
          label: 'BUCKET LIST',
          icon: Icons.star_rounded,
          color: const Color(0xFFFFB300),
        );
      case PostType.day_task:
        return (
          label: 'DAILY TASK',
          icon: Icons.check_circle_outline_rounded,
          color: const Color(0xFF00B4D8),
        );
      case PostType.weekly_task:
        return (
          label: 'WEEKLY GOAL',
          icon: Icons.calendar_view_week_rounded,
          color: const Color(0xFF7B2CBF),
        );
      case PostType.long_goal:
        return (
          label: 'LONG GOAL',
          icon: Icons.flag_rounded,
          color: const Color(0xFF9D4EDD),
        );
      case PostType.diary_entry:
        return (
          label: 'DIARY',
          icon: Icons.book_rounded,
          color: const Color(0xFFFF758F),
        );
      case PostType.article:
        return (
          label: 'ARTICLE',
          icon: Icons.article_rounded,
          color: const Color(0xFF2EC4B6),
        );
      case PostType.video:
        return (
          label: 'VIDEO',
          icon: Icons.play_circle_filled_rounded,
          color: const Color(0xFFFF6B6B),
        );
      case PostType.poll:
        return (
          label: 'POLL',
          icon: Icons.poll_rounded,
          color: const Color(0xFF4895EF),
        );
      case PostType.advertisement:
        return (
          label: 'SPONSORED',
          icon: Icons.campaign_rounded,
          color: const Color(0xFFFF9E00),
        );
      default:
        if (post.sourceType == 'bucket_model') {
          return (
            label: 'BUCKET LIST',
            icon: Icons.star_rounded,
            color: const Color(0xFFFFB300),
          );
        } else if (post.sourceType == 'day_task') {
          return (
            label: 'DAILY TASK',
            icon: Icons.check_circle_outline_rounded,
            color: const Color(0xFF00B4D8),
          );
        } else if (post.sourceType == 'weekly_task') {
          return (
            label: 'WEEKLY GOAL',
            icon: Icons.calendar_view_week_rounded,
            color: const Color(0xFF7B2CBF),
          );
        } else if (post.sourceType == 'long_goal') {
          return (
            label: 'LONG GOAL',
            icon: Icons.flag_rounded,
            color: const Color(0xFF9D4EDD),
          );
        } else if (post.sourceType == 'diary_entry') {
          return (
            label: 'DIARY',
            icon: Icons.book_rounded,
            color: const Color(0xFFFF758F),
          );
        }
        return (
          label: 'POST',
          icon: Icons.public_rounded,
          color: const Color(0xFF00A884),
        );
    }
  }

  Widget _buildPollPreview(PollData poll) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.poll_rounded,
                size: 14,
                color: Color(0xFF4895EF),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  poll.question,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...poll.options.take(3).map((opt) {
            final total = poll.totalVotes;
            final pct = total > 0 ? (opt.votes / total) : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Stack(
                  children: [
                    Container(
                      height: 24,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                    FractionallySizedBox(
                      widthFactor: pct,
                      child: Container(
                        height: 24,
                        color: const Color(0xFF4895EF).withValues(alpha: 0.25),
                      ),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                opt.text,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.white70,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '${(pct * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. EXTERNAL PLATFORM POST CARD (YouTube, Instagram, X, TikTok, Spotify, Web)
  // ---------------------------------------------------------------------------

  Widget _buildExternalPostCard(
    BuildContext context,
    _ExternalLinkInfo linkInfo, {
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
    final String? caption = widget.message.textContent;
    final String? thumbnail = linkInfo.thumbnailUrl;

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
        baseBg,
        Color.lerp(
              baseBg,
              isDark ? Colors.black : Colors.white,
              widget.isMe ? 0.12 : 0.08,
            ) ??
            baseBg,
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final primaryTextColor = widget.isMe
        ? outgoingTextColor
        : incomingTextColor;
    final secondaryTextColor = primaryTextColor.withValues(alpha: 0.75);
    final cardBorderColor = widget.isMe
        ? primaryTextColor.withValues(alpha: 0.16)
        : (isDark
              ? accentColor.withValues(alpha: 0.25)
              : accentColor.withValues(alpha: 0.15));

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
        constraints: const BoxConstraints(minWidth: 260, maxWidth: 315),
        decoration: BoxDecoration(
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cardBorderColor, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _openExternalUrl(linkInfo.url),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── SENDER NAME (Inside Card for Groups/Communities) ──
                  if (widget.showName &&
                      widget.senderName != null &&
                      !widget.isMe)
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
                            color: _getSenderColor(widget.senderName!),
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            letterSpacing: 0.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),

                  // Reply preview if any
                  if (widget.message.replyToId != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                      child: MessageReplyPreview(
                        replyToId: widget.message.replyToId!,
                        isMe: widget.isMe,
                      ),
                    ),

                  // ── PLATFORM HEADER ──
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      border: Border(
                        bottom: BorderSide(
                          color: Colors.white.withValues(alpha: 0.08),
                          width: 0.8,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: linkInfo.brandColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            linkInfo.icon,
                            size: 15,
                            color: linkInfo.brandColor,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            linkInfo.platformName,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              letterSpacing: 0.3,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(
                          Icons.open_in_new_rounded,
                          size: 14,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ),

                  // ── THUMBNAIL BANNER (IF AVAILABLE) ──
                  if (thumbnail != null && thumbnail.isNotEmpty)
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: CachedNetworkImage(
                            imageUrl: thumbnail,
                            fit: BoxFit.cover,
                            placeholder: (ctx, url) => Container(
                              color: Colors.black26,
                              child: const Center(
                                child: FuturisticLoadingIndicator(
                                  strokeWidth: 2,
                                  radius: 12,
                                ),
                              ),
                            ),
                            errorWidget: (ctx, url, error) => Container(
                              color: Colors.black38,
                              child: Icon(
                                linkInfo.icon,
                                color: Colors.white38,
                                size: 36,
                              ),
                            ),
                          ),
                        ),
                        if (linkInfo.isVideo)
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withValues(alpha: 0.6),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.4),
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                      ],
                    ),

                  // ── TITLE / CAPTION ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (linkInfo.title != null &&
                            linkInfo.title!.isNotEmpty) ...[
                          Text(
                            linkInfo.title!,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              height: 1.25,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                        ],
                        if (caption != null &&
                            caption.isNotEmpty &&
                            caption != linkInfo.url)
                          Text(
                            caption,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.85),
                              height: 1.3,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),

                  // ── LINK FOOTER ──
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.04),
                      border: Border(
                        top: BorderSide(
                          color: Colors.white.withValues(alpha: 0.08),
                          width: 0.8,
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                linkInfo.displayDomain,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: secondaryTextColor,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              'Open Link',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: linkInfo.brandColor,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 15,
                              color: linkInfo.brandColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (widget.message.isPinned)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Icon(
                                  Icons.push_pin_rounded,
                                  size: 10,
                                  color: Colors.amber.withValues(alpha: 0.9),
                                ),
                              ),
                            if (widget.message.isStarred)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Icon(
                                  Icons.star_rounded,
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
                                    fontSize: 9,
                                    fontStyle: FontStyle.italic,
                                    color: metaColor.withValues(alpha: 0.7),
                                  ),
                                ),
                              ),
                            Text(
                              ChatDateUtils.formatMessageTime(
                                widget.message.sentAt,
                              ),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: metaColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            if (widget.isMe) ...[
                              const SizedBox(width: 3),
                              ticks.MessageStatusTicks(
                                status: _mapMessageStatus(
                                  widget.message.status,
                                ),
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
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // HELPERS
  // ---------------------------------------------------------------------------

  _ExternalLinkInfo? _extractExternalLink() {
    final meta = widget.message.metadata;
    final text = widget.message.textContent ?? '';

    // Check if metadata explicitly has external url or site
    String? rawUrl = meta['url'] as String? ?? meta['link'] as String?;

    // If not in metadata, check if textContent is an external URL
    if (rawUrl == null || rawUrl.isEmpty) {
      final urlRegExp = RegExp(
        r'https?:\/\/(www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}\.[a-zA-Z0-9()]{1,6}\b([-a-zA-Z0-9()@:%_\+.~#?&//=]*)',
      );
      final match = urlRegExp.firstMatch(text);
      if (match != null) {
        rawUrl = match.group(0);
      }
    }

    if (rawUrl == null || rawUrl.isEmpty) return null;

    final lower = rawUrl.toLowerCase();

    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      return _ExternalLinkInfo(
        url: rawUrl,
        platformName: 'YouTube',
        displayDomain: 'youtube.com',
        brandColor: const Color(0xFFFF0000),
        icon: Icons.smart_display_rounded,
        isVideo: true,
        title: meta['title'] as String?,
        thumbnailUrl:
            meta['thumbnail_url'] as String? ?? _getYoutubeThumbnail(rawUrl),
      );
    } else if (lower.contains('instagram.com')) {
      return _ExternalLinkInfo(
        url: rawUrl,
        platformName: 'Instagram',
        displayDomain: 'instagram.com',
        brandColor: const Color(0xFFE1306C),
        icon: Icons.camera_alt_rounded,
        isVideo: lower.contains('/reel/') || lower.contains('/reels/'),
        title: meta['title'] as String? ?? 'Instagram Post',
        thumbnailUrl: meta['thumbnail_url'] as String?,
      );
    } else if (lower.contains('twitter.com') || lower.contains('x.com')) {
      return _ExternalLinkInfo(
        url: rawUrl,
        platformName: 'X (Twitter)',
        displayDomain: 'x.com',
        brandColor: Colors.white,
        icon: Icons.tag_rounded,
        title: meta['title'] as String? ?? 'Post on X',
        thumbnailUrl: meta['thumbnail_url'] as String?,
      );
    } else if (lower.contains('tiktok.com')) {
      return _ExternalLinkInfo(
        url: rawUrl,
        platformName: 'TikTok',
        displayDomain: 'tiktok.com',
        brandColor: const Color(0xFF00F2FE),
        icon: Icons.music_note_rounded,
        isVideo: true,
        title: meta['title'] as String? ?? 'TikTok Video',
        thumbnailUrl: meta['thumbnail_url'] as String?,
      );
    } else if (lower.contains('spotify.com')) {
      return _ExternalLinkInfo(
        url: rawUrl,
        platformName: 'Spotify',
        displayDomain: 'spotify.com',
        brandColor: const Color(0xFF1DB954),
        icon: Icons.graphic_eq_rounded,
        title: meta['title'] as String? ?? 'Spotify Track',
        thumbnailUrl: meta['thumbnail_url'] as String?,
      );
    } else if (meta['site_name'] != null || meta['title'] != null) {
      final domain = Uri.tryParse(rawUrl)?.host ?? 'web';
      return _ExternalLinkInfo(
        url: rawUrl,
        platformName: meta['site_name'] as String? ?? domain,
        displayDomain: domain,
        brandColor: const Color(0xFF53BDEB),
        icon: Icons.language_rounded,
        title: meta['title'] as String?,
        thumbnailUrl: meta['thumbnail_url'] as String?,
      );
    }

    return null;
  }

  String? _getYoutubeThumbnail(String url) {
    try {
      final uri = Uri.parse(url);
      String? videoId;
      if (uri.host.contains('youtu.be')) {
        videoId = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
      } else if (uri.queryParameters.containsKey('v')) {
        videoId = uri.queryParameters['v'];
      }
      if (videoId != null && videoId.isNotEmpty) {
        return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
      }
    } catch (_) {}
    return null;
  }

  void _openPostInFeed(BuildContext context, PostModel post) {
    HapticFeedback.lightImpact();
    context.pushNamed(
      'userPostFeed',
      extra: {'userId': post.userId, 'initialPostId': post.id},
    );
  }

  Future<void> _openExternalUrl(String url) async {
    HapticFeedback.lightImpact();
    try {
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  Widget _buildLoadingBubble({
    required bool isDark,
    required ColorScheme colorScheme,
  }) {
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
      showAvatar: widget.showAvatar,
      showTime: false,
      showStatus: false,
      senderName: widget.senderName,
      senderAvatar: widget.senderAvatar,
      padding: EdgeInsets.zero,
      sentColor: Colors.transparent,
      receivedColor: Colors.transparent,
      child: Container(
        width: 280,
        height: 120,
        decoration: BoxDecoration(
          color: widget.isMe ? outgoingColor : incomingColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: widget.isMe
                ? Colors.white.withValues(alpha: 0.16)
                : accentColor.withValues(alpha: 0.2),
            width: 1.2,
          ),
        ),
        child: const Center(
          child: FuturisticLoadingIndicator(strokeWidth: 2, radius: 14),
        ),
      ),
    );
  }

  Widget _buildUnavailableCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return MessageBubbleBase(
      message: widget.message,
      isMe: widget.isMe,
      onLongPress: widget.onLongPress,
      onDoubleTap: widget.onDoubleTap,
      showName: widget.showName,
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
              color: Colors.white.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.dynamic_feed_rounded,
              color: Colors.white70,
              size: 18,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: Colors.white,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ticks.MessageStatus _mapMessageStatus(dynamic chatMessageStatus) {
    if (chatMessageStatus is ticks.MessageStatus) return chatMessageStatus;
    final statusStr = chatMessageStatus.toString().split('.').last;
    return ticks.MessageStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => ticks.MessageStatus.sent,
    );
  }

  Color _getSenderColor(String name) {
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
}

class _ExternalLinkInfo {
  final String url;
  final String platformName;
  final String displayDomain;
  final Color brandColor;
  final IconData icon;
  final bool isVideo;
  final String? title;
  final String? thumbnailUrl;

  _ExternalLinkInfo({
    required this.url,
    required this.platformName,
    required this.displayDomain,
    required this.brandColor,
    required this.icon,
    this.isVideo = false,
    this.title,
    this.thumbnailUrl,
  });
}
