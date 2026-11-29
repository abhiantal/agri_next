// ============================================================
// FILE: lib/features/chats/widgets/conversation/bubbles/chat_shared_bubble.dart
// PURPOSE: Dedicated, ultra-professional bubble for shared Day Tasks, Weekly Tasks,
//          Long Goals, Bucket List items, and Diary Entries in chats.
// ============================================================
// ───────────────────────────────────────────────────────────────────────────
// 📊 DATABASE COLUMNS IN `chat_messages` TABLE:
// ───────────────────────────────────────────────────────────────────────────
// • id: Foreign key UUID of the chat message.
// • chat_id: UUID of the conversation room.
// • sender_id: UUID of the sender.
// • type: 'shared_content'
// • shared_content_id: Foreign key UUID of the item (e.g. bucket.id, task.id).
// • shared_content_type: Item type ('bucket_model', 'day_task', 'weekly_task', 'long_goal', 'diary_entry', 'profile').
// • metadata: Tiny JSONB snapshot (under 250 bytes) stored at moment of sharing for fast rendering / offline preview.
// • text_content: Custom user caption typed when sharing (e.g. "Take a look at my milestone").
//
// ───────────────────────────────────────────────────────────────────────────
// 📦 METADATA JSONB SNAPSHOT EXAMPLES:
// ───────────────────────────────────────────────────────────────────────────
//
// // Example: Shared Bucket Item ('bucket_model')
// {
//   "title": "app complete",
//   "category": "startup",
//   "date": "Sat, Sep 5, 2026",
//   "status": "in_progress",
//   "checklist_total": 3,
//   "checklist_done": 0,
//   "snippet": "optional short description"
// }
//
// // Example: Shared Day Task ('day_task')
// {
//   "title": "Fix Chat Navigation",
//   "category": "Development",
//   "date": "Today, 4:00 PM",
//   "priority": "High",
//   "status": "in_progress",
//   "snippet": "Resolve offline guard & snackbar"
// }
//
// // Example: Shared Weekly Task ('weekly_task')
// {
//   "title": "Sprint 34 Deliverables",
//   "category": "Work",
//   "date": "Sep 1 - Sep 7",
//   "priority": "Medium",
//   "status": "in_progress",
//   "checklist_total": 5,
//   "checklist_done": 2,
//   "snippet": "Finish chat bubble redesign and RLS policies"
// }
//
// // Example: Shared Long Goal ('long_goal')
// {
//   "title": "Launch Time Chart v2.0",
//   "category": "Startup",
//   "date": "Dec 31, 2026",
//   "priority": "High",
//   "status": "in_progress",
//   "progress": 45,
//   "snippet": "Full production release on App Store & Play Store"
// }
//
// // Example: Shared Diary Entry ('diary_entry')
// {
//   "title": "Reflections on Architecture",
//   "category": "Personal",
//   "date": "Sat, Sep 5, 2026",
//   "mood": "Inspired",
//   "snippet": "Today we refactored the chat bubbles into specialized modular widgets..."
// }
//
// // Example: Shared User Profile ('profile')
// {
//   "title": "Abhi Kumar",
//   "category": "@abhikumar",
//   "avatar_url": "https://...",
//   "snippet": "Building Time Chart App"
// }
//
// ───────────────────────────────────────────────────────────────────────────
// 🎨 UI CARD SECTIONS & DATA DISPLAY MAPPING:
// ───────────────────────────────────────────────────────────────────────────
// • 1. Header Badge:
//      - Icon & Type Label: `shared_content_type` (e.g. "BUCKET LIST", "DAILY TASK")
//      - Category Pill: `categoryType` / `@username`
// • 2. Name / Title:
//      - `title` / `taskName` / `username` (Bold hero text)
// • 3. Date / Timeline:
//      - `timeline.dueDate` / `timeline.taskDate` / `entryDate` (Calendar formatted)
// • 4. Adaptive Metadata Chips:
//      - Priority: `indicators.priority` (Color-coded High/Med/Low)
//      - Status: `indicators.status` / `metadata.status` (e.g. IN PROGRESS, COMPLETED)
//      - Progress/Checklist: `checklist.length` & completed count (e.g. 0/3 checklist)
//      - Mood: `mood.label` for Diary entries
// • 5. Description / Snippet:
//      - `details.description` / `aboutTask.taskDescription` / `feedbackText`
// • 6. Sender's Message:
//      - `text_content` (Italic caption underneath description if present)
// • 7. Action Link Footer:
//      - "View [Type] >" with GoRouter navigation to the exact live detail screen.
//      - Blocked with `AppSnackbar.warning` when offline to prevent blank screens.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import '../components/message_status_ticks.dart' as ticks;
import '../../../providers/chat_ui_provider.dart';
import 'message_bubble_base.dart';
import '../components/message_reply_preview.dart';

import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/repositories/day_task_repository.dart';

import 'package:time_chart/features/personal/task_model/week_task/models/week_task_model.dart';
import 'package:time_chart/features/personal/task_model/week_task/repositories/week_task_repository.dart';

import 'package:time_chart/features/personal/task_model/long_goal/models/long_goal_model.dart';
import 'package:time_chart/features/personal/task_model/long_goal/repositories/long_goals_repository.dart';

import 'package:time_chart/features/personal/bucket_model/models/bucket_model.dart';
import 'package:time_chart/features/personal/bucket_model/repositories/bucket_repository.dart';

import 'package:time_chart/features/personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/features/personal/diary_model/repositories/diary_repository.dart';

class ChatSharedBubble extends StatefulWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;
  final Future<dynamic>? dataFuture;

  const ChatSharedBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onLongPress,
    this.onDoubleTap,
    this.senderName,
    this.senderAvatar,
    this.showName = false,
    this.showAvatar = false,
    this.dataFuture,
  });

  @override
  State<ChatSharedBubble> createState() => _ChatSharedBubbleState();
}

/// Backwards compatibility alias
typedef ChatSharedItemBubble = ChatSharedBubble;

class _ChatSharedBubbleState extends State<ChatSharedBubble> {
  Future<dynamic>? _dataFuture;

  static MediaBucket _resolveBucketForMedia(
    String path,
    SharedContentType? type,
  ) {
    final lower = path.toLowerCase();
    if (lower.contains('weekly-task-media')) return MediaBucket.weeklyTaskMedia;
    if (lower.contains('daily-task-media')) return MediaBucket.dailyTaskMedia;
    if (lower.contains('bucket-media')) return MediaBucket.bucketMedia;
    if (lower.contains('long-goals-media')) return MediaBucket.longGoalsMedia;
    if (lower.contains('diary-media')) return MediaBucket.diaryMedia;
    switch (type) {
      case SharedContentType.weeklyTask:
        return MediaBucket.weeklyTaskMedia;
      case SharedContentType.dayTask:
        return MediaBucket.dailyTaskMedia;
      case SharedContentType.bucketModel:
        return MediaBucket.bucketMedia;
      case SharedContentType.longGoal:
        return MediaBucket.longGoalsMedia;
      case SharedContentType.diaryEntry:
        return MediaBucket.diaryMedia;
      default:
        return MediaBucket.socialMedia;
    }
  }

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  @override
  void didUpdateWidget(covariant ChatSharedBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.sharedContentId != widget.message.sharedContentId ||
        oldWidget.message.sharedContentType !=
            widget.message.sharedContentType ||
        oldWidget.dataFuture != widget.dataFuture) {
      _fetchData();
    }
  }

  void _fetchData() {
    if (widget.dataFuture != null) {
      _dataFuture = widget.dataFuture;
      return;
    }

    final type = widget.message.sharedContentType;
    final id = widget.message.sharedContentId;

    if (id == null || id.isEmpty) return;

    try {
      switch (type) {
        case SharedContentType.dayTask:
          _dataFuture = DayTaskRepository()
              .getTaskById(id)
              .catchError((_) => null);
          break;
        case SharedContentType.weeklyTask:
          _dataFuture = WeekTaskRepository()
              .getTaskById(id)
              .catchError((_) => null);
          break;
        case SharedContentType.longGoal:
          _dataFuture = LongGoalsRepository()
              .getGoalById(id: id)
              .catchError((_) => null);
          break;
        case SharedContentType.bucketModel:
          _dataFuture = BucketRepository()
              .getBucket(id)
              .catchError((_) => null);
          break;
        case SharedContentType.diaryEntry:
          _dataFuture = DiaryRepository()
              .getEntryById(id)
              .catchError((_) => null);
          break;
        default:
          _dataFuture = null;
      }
    } catch (_) {
      _dataFuture = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_dataFuture == null) {
      return _buildFallback(context, isDark: isDark);
    }

    return FutureBuilder<dynamic>(
      future: _dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          // If message metadata is available, show instantly from metadata
          if (widget.message.metadata.isNotEmpty) {
            final parsedItem = _parseFromMetadata();
            if (parsedItem != null) {
              return _buildCard(context, parsedItem, isDark: isDark);
            }
          }
          return _buildLoadingBubble(isDark: isDark);
        }

        if (snapshot.hasError) {
          return _buildFallback(context, isDark: isDark);
        }

        if (snapshot.hasData && snapshot.data != null) {
          final item = _extractItemData(snapshot.data);
          if (item != null) {
            return _buildCard(context, item, isDark: isDark);
          }
        }

        return _buildFallback(context, isDark: isDark);
      },
    );
  }

  Widget _buildFallback(BuildContext context, {required bool isDark}) {
    final parsed = _parseFromMetadata();
    if (parsed != null) {
      return _buildCard(context, parsed, isDark: isDark);
    }

    final uiProvider = context.watch<ChatUIProvider>();
    final textColor = widget.isMe
        ? uiProvider.getOutgoingTextColor(isDark, chatId: widget.message.chatId)
        : uiProvider.getIncomingTextColor(
            isDark,
            chatId: widget.message.chatId,
          );
    final mutedColor = textColor.withValues(alpha: 0.7);
    final typeTitle = _getFallbackTitle(widget.message.sharedContentType);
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
              color: textColor.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.help_outline_rounded,
              color: mutedColor,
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
                  '$typeTitle unavailable',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: textColor,
                  ),
                ),
                Text(
                  'Item details could not be loaded.',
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
  // MAIN CARD BUILDER
  // ---------------------------------------------------------------------------

  Widget _buildCard(
    BuildContext context,
    _SharedItemData item, {
    required bool isDark,
  }) {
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
    final themeAccent =
        (themeData['accentColor'] as Color?) ??
        (isDark
            ? themeData['color'] as Color
            : themeData['lightColor'] as Color);

    final accentColor = item.accentColor;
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
    final secondaryTextColor = primaryTextColor.withValues(alpha: 0.75);
    final cardBorderColor = widget.isMe
        ? primaryTextColor.withValues(alpha: 0.16)
        : (isDark
              ? accentColor.withValues(alpha: 0.28)
              : accentColor.withValues(alpha: 0.2));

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
        width: double.infinity,
        constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
        decoration: BoxDecoration(
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cardBorderColor, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: accentColor.withValues(alpha: isDark ? 0.12 : 0.08),
              blurRadius: 14,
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
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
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

              // ── 1. TYPE HEADER ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.08),
                  border: Border(
                    bottom: BorderSide(
                      color: accentColor.withValues(alpha: 0.15),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(item.icon, size: 15, color: accentColor),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.typeLabel.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: widget.isMe ? primaryTextColor : accentColor,
                          letterSpacing: 0.8,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (item.categoryBadge != null &&
                        item.categoryBadge!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: primaryTextColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: primaryTextColor.withValues(alpha: 0.16),
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          item.categoryBadge!,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: primaryTextColor.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // ── 2. NAME / TITLE ──
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: Text(
                  item.name,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: primaryTextColor,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // ── 3. DATE / TIMELINE ──
              if (item.dateFormatted != null && item.dateFormatted!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 13,
                        color: secondaryTextColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          item.dateFormatted!,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: secondaryTextColor,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

              // ── 4. OPTIONAL METADATA CHIPS ──
              if (item.metadataChips.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: item.metadataChips.map((chip) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: chip.color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: chip.color.withValues(alpha: 0.35),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (chip.icon != null) ...[
                              Icon(chip.icon, size: 11, color: chip.color),
                              const SizedBox(width: 4),
                            ],
                            Text(
                              chip.label,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: chip.color,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),

              // ── 5. OPTIONAL DESCRIPTION / NOTES ──
              if (item.description != null && item.description!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                  child: Text(
                    item.description!,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: secondaryTextColor,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

              // ── MEDIA BANNER ──
              if (item.mediaUrl != null && item.mediaUrl!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: EnhancedMediaDisplay(
                        mediaFiles: convertUrlsToEnhancedMedia([
                          item.mediaUrl!,
                        ]),
                        config: MediaDisplayConfig(
                          layoutMode: MediaLayoutMode.single,
                          borderRadius: 10,
                          allowDelete: false,
                          allowFullScreen: true,
                          showFileName: false,
                          showFileSize: false,
                          showDate: false,
                          imageFit: BoxFit.cover,
                          showDetails: false,
                          transparentBackground: true,
                          mediaBucket: _resolveBucketForMedia(
                            item.mediaUrl!,
                            widget.message.sharedContentType,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // ── 6. SENDER'S CUSTOM MESSAGE (IF ANY) ──
              if (widget.message.textContent != null &&
                  widget.message.textContent!.trim().isNotEmpty &&
                  widget.message.textContent!.trim().toLowerCase() !=
                      item.name.toLowerCase() &&
                  widget.message.textContent!.trim().toLowerCase() !=
                      'weekly task: ${item.name.toLowerCase()}' &&
                  widget.message.textContent!.trim().toLowerCase() !=
                      'daily task: ${item.name.toLowerCase()}' &&
                  widget.message.textContent!.trim().toLowerCase() !=
                      'goal: ${item.name.toLowerCase()}' &&
                  widget.message.textContent!.trim().toLowerCase() !=
                      'bucket: ${item.name.toLowerCase()}' &&
                  widget.message.textContent!.trim().toLowerCase() !=
                      'diary: ${item.name.toLowerCase()}' &&
                  widget.message.textContent!.trim().toLowerCase() !=
                      '${item.shortTypeName.toLowerCase()}: ${item.name.toLowerCase()}')
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
                  child: Text(
                    widget.message.textContent!.trim(),
                    style: TextStyle(
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                      color: secondaryTextColor,
                    ),
                  ),
                ),

              // ── 7. LINK / ACTION FOOTER ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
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
                          onTap: () => _handleItemNavigation(context, item),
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
                                    'View ${item.shortTypeName}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: themeAccent,
                                      decoration: TextDecoration.underline,
                                      decorationColor: themeAccent.withValues(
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
                                  color: themeAccent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Embedded Timestamp & Message Status Ticks inside bubble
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
                            status: _mapMessageStatus(widget.message.status),
                            size: 12,
                            color: metaColor,
                            readColor: themeAccent,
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
  // DATA EXTRACTORS
  // ---------------------------------------------------------------------------

  _SharedItemData? _extractItemData(dynamic raw) {
    final type = widget.message.sharedContentType;

    switch (type) {
      case SharedContentType.dayTask:
        if (raw is DayTaskModel) {
          final priority = raw.indicators.priority;
          final dateStr = raw.timeline.taskDate.isNotEmpty
              ? raw.timeline.taskDate
              : _formatDate(raw.timeline.startingTime);

          return _SharedItemData(
            typeLabel: 'Daily Task',
            shortTypeName: 'Task',
            name: raw.aboutTask.taskName.isNotEmpty
                ? raw.aboutTask.taskName
                : 'Untitled Task',
            description: raw.aboutTask.taskDescription,
            dateFormatted: dateStr,
            mediaUrl: raw.aboutTask.mediaUrl?.isNotEmpty == true
                ? raw.aboutTask.mediaUrl
                : null,
            icon: Icons.check_circle_outline_rounded,
            accentColor: const Color(0xFF00A3FF),
            categoryBadge: raw.categoryType.isNotEmpty
                ? raw.categoryType
                : null,
            metadataChips: [
              _MetadataChip(
                label: priority,
                color: _getPriorityColor(priority),
                icon: Icons.flag_rounded,
              ),
              if (raw.indicators.status.isNotEmpty)
                _MetadataChip(
                  label: _formatStatus(raw.indicators.status),
                  color: _getStatusColor(raw.indicators.status),
                ),
            ],
            onTap: (ctx) {
              HapticFeedback.lightImpact();
              ctx.pushNamed(
                'dayTaskDetailScreen',
                pathParameters: {'taskId': raw.id},
                extra: raw,
              );
            },
          );
        }
        break;

      case SharedContentType.weeklyTask:
        if (raw is WeekTaskModel) {
          final name = raw.aboutTask?.taskName ?? 'Weekly Task';
          final priority = raw.indicators?.priority ?? 'Medium';
          final dateStr = _formatWeekRange(
            raw.timeline?.startDate,
            raw.timeline?.endDate,
            weekNum: raw.weeklyInfo?.currentWeek != null
                ? int.tryParse(raw.weeklyInfo!.currentWeek!)
                : null,
          );

          return _SharedItemData(
            typeLabel: 'Weekly Task',
            shortTypeName: 'Weekly Task',
            name: name,
            description: raw.aboutTask?.taskDescription,
            dateFormatted: dateStr,
            mediaUrl: raw.aboutTask?.mediaUrl?.isNotEmpty == true
                ? raw.aboutTask?.mediaUrl
                : null,
            icon: Icons.view_week_rounded,
            accentColor: const Color(0xFF8A2BE2),
            categoryBadge: raw.categoryType?.isNotEmpty == true
                ? raw.categoryType
                : null,
            metadataChips: [
              _MetadataChip(
                label: priority,
                color: _getPriorityColor(priority),
                icon: Icons.flag_rounded,
              ),
              if (raw.indicators?.status != null &&
                  raw.indicators!.status!.isNotEmpty)
                _MetadataChip(
                  label: _formatStatus(raw.indicators!.status!),
                  color: _getStatusColor(raw.indicators!.status!),
                ),
            ],
            onTap: (ctx) {
              HapticFeedback.lightImpact();
              ctx.pushNamed(
                'weekTaskDetailScreen',
                pathParameters: {'taskId': raw.id ?? ''},
                extra: raw,
              );
            },
          );
        }
        break;

      case SharedContentType.longGoal:
        if (raw is LongGoalModel) {
          final title = raw.title?.isNotEmpty == true
              ? raw.title!
              : 'Long Term Goal';
          final dateStr = raw.timeline?.endDate != null
              ? 'Target: ${_formatDateStr(raw.timeline!.endDate!)}'
              : (raw.createdAt != null
                    ? 'Created: ${_formatDateStr(raw.createdAt!)}'
                    : null);

          return _SharedItemData(
            typeLabel: 'Long Term Goal',
            shortTypeName: 'Goal',
            name: title,
            description: raw.description?.need,
            dateFormatted: dateStr,
            mediaUrl: raw.description?.mediaUrl?.isNotEmpty == true
                ? raw.description?.mediaUrl
                : null,
            icon: Icons.track_changes_rounded,
            accentColor: const Color(0xFFFF9F43),
            categoryBadge: raw.categoryType?.isNotEmpty == true
                ? raw.categoryType
                : null,
            metadataChips: [
              if (raw.indicators?.status != null &&
                  raw.indicators!.status!.isNotEmpty)
                _MetadataChip(
                  label: _formatStatus(raw.indicators!.status!),
                  color: _getStatusColor(raw.indicators!.status!),
                  icon: Icons.lens_rounded,
                ),
            ],
            onTap: (ctx) {
              HapticFeedback.lightImpact();
              ctx.pushNamed(
                'longGoalDetailScreen',
                pathParameters: {'goalId': raw.id ?? ''},
                extra: raw,
              );
            },
          );
        }
        break;

      case SharedContentType.bucketModel:
        if (raw is BucketModel) {
          final dateStr = raw.timeline.dueDate != null
              ? 'Target: ${_formatDate(raw.timeline.dueDate!)}'
              : 'Added: ${_formatDate(raw.timeline.addedDate)}';

          return _SharedItemData(
            typeLabel: 'Bucket List',
            shortTypeName: 'Bucket Item',
            name: raw.title.isNotEmpty ? raw.title : 'Bucket Item',
            description: raw.details.description,
            dateFormatted: dateStr,
            mediaUrl: raw.details.mediaUrl.isNotEmpty
                ? raw.details.mediaUrl.first
                : null,
            icon: Icons.inventory_2_rounded,
            accentColor: const Color(0xFF00B894),
            categoryBadge: raw.categoryType?.isNotEmpty == true
                ? raw.categoryType
                : null,
            metadataChips: [
              _MetadataChip(
                label: _formatStatus(raw.status),
                color: _getStatusColor(raw.status),
              ),
              if (raw.checklist.isNotEmpty)
                _MetadataChip(
                  label:
                      '${raw.checklist.where((c) => c.done).length}/${raw.checklist.length} checklist',
                  color: const Color(0xFF00CEC9),
                  icon: Icons.checklist_rounded,
                ),
            ],
            onTap: (ctx) {
              HapticFeedback.lightImpact();
              ctx.pushNamed(
                'bucketDetailScreen',
                pathParameters: {'bucketId': raw.id},
                extra: raw,
              );
            },
          );
        }
        break;

      case SharedContentType.diaryEntry:
        if (raw is DiaryEntryModel) {
          final title = raw.title?.isNotEmpty == true
              ? raw.title!
              : 'Diary Reflection';
          final dateStr = _formatDate(raw.entryDate);

          return _SharedItemData(
            typeLabel: 'Diary Entry',
            shortTypeName: 'Diary',
            name: title,
            description: raw.content?.feedbackText,
            dateFormatted: dateStr,
            mediaUrl: null,
            icon: Icons.auto_stories_rounded,
            accentColor: const Color(0xFFFD79A8),
            metadataChips: [
              if (raw.mood?.label != null && raw.mood!.label!.isNotEmpty)
                _MetadataChip(
                  label: raw.mood!.label!,
                  color: const Color(0xFFFD79A8),
                  icon: Icons.sentiment_satisfied_alt_rounded,
                ),
            ],
            onTap: (ctx) {
              HapticFeedback.lightImpact();
              ctx.pushNamed(
                'diaryEntryDetailScreen',
                pathParameters: {'entryId': raw.id},
                extra: raw,
              );
            },
          );
        }
        break;

      default:
        return null;
    }

    return null;
  }

  // ---------------------------------------------------------------------------
  // FALLBACK PARSING FROM MESSAGE METADATA
  // ---------------------------------------------------------------------------

  _SharedItemData? _parseFromMetadata() {
    final meta = widget.message.metadata;
    final type = widget.message.sharedContentType;
    if (meta.isEmpty && widget.message.sharedContentId == null) return null;

    switch (type) {
      case SharedContentType.dayTask:
        if (meta.containsKey('about_task')) {
          try {
            final task = DayTaskModel.fromJson(meta);
            final item = _extractItemData(task);
            if (item != null) return item;
          } catch (_) {}
        }

        final name =
            meta['title'] as String? ??
            meta['task_name'] as String? ??
            meta['name'] as String? ??
            'Daily Task';
        final category =
            meta['category'] as String? ?? meta['category_type'] as String?;
        final date = meta['date'] as String? ?? meta['task_date'] as String?;
        final priority = meta['priority'] as String?;
        final status = meta['status'] as String?;
        final snippet =
            meta['snippet'] as String? ?? meta['description'] as String?;
        final mediaUrl =
            meta['day_task_url'] as String? ??
            meta['media_url'] as String? ??
            (meta['about_task'] is Map
                ? meta['about_task']['media_url'] as String?
                : null);

        final chips = <_MetadataChip>[];
        if (priority != null && priority.isNotEmpty) {
          chips.add(
            _MetadataChip(
              label: priority,
              color: _getPriorityColor(priority),
              icon: Icons.flag_rounded,
            ),
          );
        }
        if (status != null && status.isNotEmpty) {
          chips.add(
            _MetadataChip(
              label: _formatStatus(status),
              color: _getStatusColor(status),
            ),
          );
        }

        return _SharedItemData(
          typeLabel: 'Daily Task',
          shortTypeName: 'Task',
          name: name,
          description: snippet,
          dateFormatted: date,
          categoryBadge: category,
          mediaUrl: mediaUrl?.isNotEmpty == true ? mediaUrl : null,
          icon: Icons.check_circle_outline_rounded,
          accentColor: const Color(0xFF00A3FF),
          metadataChips: chips,
          onTap: (ctx) {
            final id =
                widget.message.sharedContentId ?? meta['id'] as String? ?? '';
            if (id.isNotEmpty) {
              ctx.pushNamed(
                'dayTaskDetailScreen',
                pathParameters: {'taskId': id},
              );
            }
          },
        );

      case SharedContentType.weeklyTask:
        if (meta.containsKey('about_task')) {
          try {
            final task = WeekTaskModel.fromJson(meta);
            final item = _extractItemData(task);
            if (item != null) return item;
          } catch (_) {}
        }

        final name =
            meta['title'] as String? ??
            meta['task_name'] as String? ??
            meta['name'] as String? ??
            'Weekly Task';
        final category =
            meta['category'] as String? ?? meta['category_type'] as String?;
        final date = meta['date'] as String? ?? meta['task_date'] as String?;
        final priority = meta['priority'] as String?;
        final status = meta['status'] as String?;
        final snippet =
            meta['snippet'] as String? ?? meta['description'] as String?;
        final mediaUrl =
            meta['weekly_task_url'] as String? ??
            meta['media_url'] as String? ??
            (meta['about_task'] is Map
                ? meta['about_task']['media_url'] as String?
                : null);

        final chips = <_MetadataChip>[];
        if (priority != null && priority.isNotEmpty) {
          chips.add(
            _MetadataChip(
              label: priority,
              color: _getPriorityColor(priority),
              icon: Icons.flag_rounded,
            ),
          );
        }
        if (status != null && status.isNotEmpty) {
          chips.add(
            _MetadataChip(
              label: _formatStatus(status),
              color: _getStatusColor(status),
            ),
          );
        }

        return _SharedItemData(
          typeLabel: 'Weekly Task',
          shortTypeName: 'Weekly Task',
          name: name,
          description: snippet,
          dateFormatted: date,
          categoryBadge: category,
          mediaUrl: mediaUrl?.isNotEmpty == true ? mediaUrl : null,
          icon: Icons.view_week_rounded,
          accentColor: const Color(0xFF8A2BE2),
          metadataChips: chips,
          onTap: (ctx) {
            final id =
                widget.message.sharedContentId ?? meta['id'] as String? ?? '';
            if (id.isNotEmpty) {
              ctx.pushNamed(
                'weekTaskDetailScreen',
                pathParameters: {'taskId': id},
              );
            }
          },
        );

      case SharedContentType.longGoal:
        if (meta.containsKey('timeline') && meta['timeline'] is Map) {
          try {
            final goal = LongGoalModel.fromJson(meta);
            final item = _extractItemData(goal);
            if (item != null) return item;
          } catch (_) {}
        }

        final name = meta['title'] as String? ?? 'Long Term Goal';
        final category =
            meta['category'] as String? ?? meta['category_type'] as String?;
        final date = meta['date'] as String? ?? meta['end_date'] as String?;
        final status = meta['status'] as String?;
        final snippet =
            meta['snippet'] as String? ?? meta['description'] as String?;
        final mediaUrl =
            meta['long_goal_url'] as String? ??
            meta['media_url'] as String? ??
            (meta['description'] is Map
                ? meta['description']['media_url'] as String?
                : null);

        final chips = <_MetadataChip>[];
        if (status != null && status.isNotEmpty) {
          chips.add(
            _MetadataChip(
              label: _formatStatus(status),
              color: _getStatusColor(status),
              icon: Icons.lens_rounded,
            ),
          );
        }

        return _SharedItemData(
          typeLabel: 'Long Term Goal',
          shortTypeName: 'Goal',
          name: name,
          description: snippet,
          dateFormatted: date,
          categoryBadge: category,
          mediaUrl: mediaUrl?.isNotEmpty == true ? mediaUrl : null,
          icon: Icons.track_changes_rounded,
          accentColor: const Color(0xFFFF9F43),
          metadataChips: chips,
          onTap: (ctx) {
            final id =
                widget.message.sharedContentId ?? meta['id'] as String? ?? '';
            if (id.isNotEmpty) {
              ctx.pushNamed(
                'longGoalDetailScreen',
                pathParameters: {'goalId': id},
              );
            }
          },
        );

      case SharedContentType.bucketModel:
        if (meta.containsKey('details') && meta['details'] is Map) {
          try {
            final bucket = BucketModel.fromJson(meta);
            final item = _extractItemData(bucket);
            if (item != null) return item;
          } catch (_) {}
        }

        final name = meta['title'] as String? ?? 'Bucket Item';
        final category =
            meta['category'] as String? ?? meta['category_type'] as String?;
        final date = meta['date'] as String? ?? meta['due_date'] as String?;
        final status = meta['status'] as String?;
        final snippet =
            meta['snippet'] as String? ?? meta['description'] as String?;
        final total = meta['checklist_total'] as int?;
        final done = meta['checklist_done'] as int?;
        final mediaUrl =
            meta['bucket_url'] as String? ??
            meta['media_url'] as String? ??
            (meta['details'] is Map &&
                    meta['details']['media_url'] is List &&
                    (meta['details']['media_url'] as List).isNotEmpty
                ? (meta['details']['media_url'] as List).first.toString()
                : null);

        final chips = <_MetadataChip>[];
        if (status != null && status.isNotEmpty) {
          chips.add(
            _MetadataChip(
              label: _formatStatus(status),
              color: _getStatusColor(status),
            ),
          );
        }
        if (total != null && total > 0) {
          chips.add(
            _MetadataChip(
              label: '${done ?? 0}/$total checklist',
              color: const Color(0xFF00CEC9),
              icon: Icons.checklist_rounded,
            ),
          );
        }

        return _SharedItemData(
          typeLabel: 'Bucket List',
          shortTypeName: 'Bucket Item',
          name: name,
          description: snippet,
          dateFormatted: date,
          categoryBadge: category,
          mediaUrl: mediaUrl?.isNotEmpty == true ? mediaUrl : null,
          icon: Icons.inventory_2_rounded,
          accentColor: const Color(0xFF00B894),
          metadataChips: chips,
          onTap: (ctx) {
            final id =
                widget.message.sharedContentId ?? meta['id'] as String? ?? '';
            if (id.isNotEmpty) {
              ctx.pushNamed(
                'bucketDetailScreen',
                pathParameters: {'bucketId': id},
              );
            }
          },
        );

      case SharedContentType.diaryEntry:
        if (meta.containsKey('content') && meta['content'] is Map) {
          try {
            final entry = DiaryEntryModel.fromJson(meta);
            final item = _extractItemData(entry);
            if (item != null) return item;
          } catch (_) {}
        }

        final name = meta['title'] as String? ?? 'Diary Reflection';
        final date = meta['date'] as String? ?? meta['entry_date'] as String?;
        final mood = meta['mood'] as String?;
        final snippet =
            meta['feedback_text'] as String? ??
            meta['snippet'] as String? ??
            meta['content'] as String?;

        final chips = <_MetadataChip>[];
        if (mood != null && mood.isNotEmpty) {
          chips.add(
            _MetadataChip(
              label: mood,
              color: const Color(0xFFFD79A8),
              icon: Icons.sentiment_satisfied_alt_rounded,
            ),
          );
        }

        return _SharedItemData(
          typeLabel: 'Diary Entry',
          shortTypeName: 'Diary',
          name: name,
          description: snippet,
          dateFormatted: date,
          mediaUrl: null,
          icon: Icons.auto_stories_rounded,
          accentColor: const Color(0xFFFD79A8),
          metadataChips: chips,
          onTap: (ctx) {
            final id =
                widget.message.sharedContentId ?? meta['id'] as String? ?? '';
            if (id.isNotEmpty) {
              ctx.pushNamed(
                'diaryEntryDetailScreen',
                pathParameters: {'entryId': id},
              );
            }
          },
        );

      default:
        return null;
    }
  }

  // ---------------------------------------------------------------------------
  // HELPERS & OFFLINE GUARD
  // ---------------------------------------------------------------------------

  void _handleItemNavigation(BuildContext context, _SharedItemData item) {
    HapticFeedback.lightImpact();
    bool isConnected = true;
    try {
      isConnected = context.read<ChatMessageProvider>().isConnected;
    } catch (_) {}
    if (!isConnected) {
      HapticFeedback.mediumImpact();
      AppSnackbar.warning(
        'Offline Mode',
        description: 'Live item details require an active internet connection.',
      );
      return;
    }
    item.onTap(context);
  }

  String _formatDate(DateTime dt) {
    return DateFormat('EEE, MMM d, yyyy').format(dt);
  }

  String _formatDateStr(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt != null) return _formatDate(dt);
    return raw;
  }

  String _formatWeekRange(String? start, String? end, {int? weekNum}) {
    if (weekNum != null && weekNum > 0) {
      return 'Week $weekNum';
    }
    if (start != null && end != null) {
      final s = DateTime.tryParse(start);
      final e = DateTime.tryParse(end);
      if (s != null && e != null) {
        return '${DateFormat('MMM d').format(s)} - ${DateFormat('MMM d, yyyy').format(e)}';
      }
    }
    if (start != null) return _formatDateStr(start);
    return 'Weekly Schedule';
  }

  String _formatStatus(String status) {
    return status.replaceAll('_', ' ').toUpperCase();
  }

  Color _getPriorityColor(String priority) {
    final lower = priority.toLowerCase();
    if (lower.contains('high') ||
        lower.contains('urgent') ||
        lower.contains('p1')) {
      return const Color(0xFFFF5252);
    } else if (lower.contains('medium') || lower.contains('p2')) {
      return const Color(0xFFFFAB00);
    }
    return const Color(0xFF40C4FF);
  }

  Color _getStatusColor(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('completed') ||
        lower.contains('achieved') ||
        lower.contains('done')) {
      return const Color(0xFF00E676);
    } else if (lower.contains('in_progress') ||
        lower.contains('progress') ||
        lower.contains('active')) {
      return const Color(0xFF2979FF);
    } else if (lower.contains('overdue') || lower.contains('missed')) {
      return const Color(0xFFFF5252);
    }
    return const Color(0xFFB0BEC5);
  }

  String _getFallbackTitle(SharedContentType? type) {
    switch (type) {
      case SharedContentType.dayTask:
        return 'Daily Task';
      case SharedContentType.weeklyTask:
        return 'Weekly Task';
      case SharedContentType.longGoal:
        return 'Long Term Goal';
      case SharedContentType.bucketModel:
        return 'Bucket Item';
      case SharedContentType.diaryEntry:
        return 'Diary Entry';
      default:
        return 'Item';
    }
  }

  Widget _buildLoadingBubble({required bool isDark}) {
    final uiProvider = context.watch<ChatUIProvider>();
    final chatId = widget.message.chatId;
    final outgoingColor = uiProvider.getOutgoingColor(isDark, chatId: chatId);
    final incomingColor = uiProvider.getIncomingColor(isDark, chatId: chatId);
    final themeData = uiProvider.getThemeData(chatId: chatId);
    final themeAccent =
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
        width: 280,
        height: 110,
        decoration: BoxDecoration(
          color: widget.isMe ? outgoingColor : incomingColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: themeAccent.withValues(alpha: 0.25),
            width: 1.2,
          ),
        ),
        child: Center(
          child: FuturisticLoadingIndicator(
            strokeWidth: 2,
            radius: 14,
            color: themeAccent,
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime date) =>
      TimePickerHelper.formatTimeString(date, lowercaseAmPm: true);

  Color _getSenderColor(String name) {
    final colors = [
      const Color(0xFF1F6FEB), // Blue
      const Color(0xFFD97706), // Amber/Orange
      const Color(0xFF7C3AED), // Purple
      const Color(0xFF0D9488), // Teal
      const Color(0xFFDB2777), // Pink
      const Color(0xFF4F46E5), // Indigo
      const Color(0xFF0891B2), // Cyan
      const Color(0xFF16A34A), // Green
    ];
    return colors[name.hashCode.abs() % colors.length];
  }

  ticks.MessageStatus _mapMessageStatus(dynamic chatMessageStatus) {
    if (chatMessageStatus is ticks.MessageStatus) return chatMessageStatus;
    final statusStr = chatMessageStatus.toString().split('.').last;
    return ticks.MessageStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => ticks.MessageStatus.sent,
    );
  }
}

// -----------------------------------------------------------------------------
// INTERNAL DATA HOLDERS
// -----------------------------------------------------------------------------

class _SharedItemData {
  final String typeLabel;
  final String shortTypeName;
  final String name;
  final String? description;
  final String? dateFormatted;
  final IconData icon;
  final Color accentColor;
  final String? categoryBadge;
  final String? mediaUrl;
  final List<_MetadataChip> metadataChips;
  final void Function(BuildContext context) onTap;

  _SharedItemData({
    required this.typeLabel,
    required this.shortTypeName,
    required this.name,
    this.description,
    this.dateFormatted,
    required this.icon,
    required this.accentColor,
    this.categoryBadge,
    this.mediaUrl,
    this.metadataChips = const [],
    required this.onTap,
  });
}

class _MetadataChip {
  final String label;
  final Color color;
  final IconData? icon;

  const _MetadataChip({required this.label, required this.color, this.icon});
}
