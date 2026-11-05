import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../providers/chat_message_provider.dart';
import 'package:agri_next/features/chats/model/chat_message_model.dart';
import 'message_bubble_base.dart';
import '../components/message_reply_preview.dart';
import '../components/message_status_ticks.dart' as ticks;
import 'package:agri_next/widgets/app_snackbar.dart';
import 'package:agri_next/widgets/logger.dart';
import '../../../utils/chat_text_utils.dart';

import '../../../providers/chat_ui_provider.dart';

class ChatPollBubble extends StatefulWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;

  const ChatPollBubble({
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
  State<ChatPollBubble> createState() => _ChatPollBubbleState();
}

class _ChatPollBubbleState extends State<ChatPollBubble> {
  // Set of selected option IDs for optimistic UI updates
  Set<String>? _optimisticSelectedIds;
  bool _isVoting = false;

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.message.metadata;
    final question = (snapshot['question'] as String?)?.isNotEmpty == true
        ? snapshot['question'] as String
        : (widget.message.textContent?.isNotEmpty == true
            ? widget.message.textContent!
            : 'Poll');

    final List<Map<String, dynamic>> options = [];
    final rawOptions = snapshot['options'] as List?;
    if (rawOptions != null) {
      for (var i = 0; i < rawOptions.length; i++) {
        final opt = rawOptions[i];
        if (opt is Map) {
          options.add(Map<String, dynamic>.from(opt));
        } else if (opt is String) {
          options.add({'id': 'legacy_$i', 'text': opt, 'votes': 0});
        }
      }
    }

    final endsAtStr = snapshot['ends_at'] as String?;
    final durationMinutes = snapshot['duration_minutes'] as int?;
    final allowMultiple = snapshot['allow_multiple'] ?? false;
    final totalVotes = snapshot['total_votes'] ?? 0;

    // Check if ended
    DateTime? endsAt;
    bool isEnded = false;
    if (endsAtStr != null) {
      endsAt = DateTime.tryParse(endsAtStr);
    } else if (durationMinutes != null) {
      endsAt = widget.message.createdAt.add(Duration(minutes: durationMinutes));
    }
    if (endsAt != null && DateTime.now().isAfter(endsAt)) {
      isEnded = true;
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final uiProvider = context.watch<ChatUIProvider>();
    final chatId = widget.message.chatId;
    final outgoingColor = uiProvider.getOutgoingColor(isDark, chatId: chatId);
    final incomingColor = uiProvider.getIncomingColor(isDark, chatId: chatId);
    final outgoingTextColor = uiProvider.getOutgoingTextColor(isDark, chatId: chatId);
    final incomingTextColor = uiProvider.getIncomingTextColor(isDark, chatId: chatId);
    final metaColor = widget.isMe
        ? uiProvider.getOutgoingMetaColor(isDark, chatId: chatId)
        : uiProvider.getIncomingMetaColor(isDark, chatId: chatId);
    final themeData = uiProvider.getThemeData(chatId: chatId);
    final accentGreen = (themeData['accentColor'] as Color?) ??
        (isDark ? themeData['color'] as Color : themeData['lightColor'] as Color);
    final accentCyan = accentGreen;

    final baseBg = widget.isMe ? outgoingColor : incomingColor;
    final bgGradient = LinearGradient(
      colors: [
        baseBg.withValues(alpha: isDark ? 0.88 : 0.93),
        (Color.lerp(baseBg, isDark ? Colors.black : Colors.white, widget.isMe ? 0.12 : 0.08) ?? baseBg)
            .withValues(alpha: isDark ? 0.80 : 0.88),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    final textColor = widget.isMe ? outgoingTextColor : incomingTextColor;
    final subtextColor = textColor.withValues(alpha: 0.72);
    final cardBorderColor = widget.isMe
        ? textColor.withValues(alpha: 0.16)
        : (isDark
            ? accentGreen.withValues(alpha: 0.25)
            : accentGreen.withValues(alpha: 0.15));

    return MessageBubbleBase(
      message: widget.message,
      isMe: widget.isMe,
      onLongPress: widget.onLongPress,
      onDoubleTap: widget.onDoubleTap,
      showName: widget.showName,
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
        constraints: const BoxConstraints(minWidth: 260, maxWidth: 310),
        decoration: BoxDecoration(
          gradient: bgGradient,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: cardBorderColor,
            width: 1.2,
          ),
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
              // Reply preview
              if (widget.message.replyToId != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: MessageReplyPreview(
                    replyToId: widget.message.replyToId!,
                    isMe: widget.isMe,
                  ),
                ),

              // Header Badge & Timer
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accentGreen.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: accentGreen.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.poll_rounded,
                            size: 13,
                            color: accentGreen,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            allowMultiple ? 'POLL • MULTI' : 'POLL',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: accentGreen,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (isEnded)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.redAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_clock_rounded,
                              size: 11,
                              color: Colors.redAccent,
                            ),
                            SizedBox(width: 3),
                            Text(
                              'Ended',
                              style: TextStyle(
                                color: Colors.redAccent,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (endsAt != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.access_time_rounded,
                            size: 12,
                            color: subtextColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _timeLeft(endsAt),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: subtextColor,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),

              // Main Body: Question & Options
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Question Title
                    Text(
                      ChatTextUtils.cleanMentions(question),
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                        height: 1.3,
                        letterSpacing: -0.2,
                      ),
                    ),

                    const SizedBox(height: 4),

                    Text(
                      allowMultiple
                          ? 'Select one or more options'
                          : 'Select one option',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: subtextColor,
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Options List
                    if (options.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          'No options available',
                          style: TextStyle(
                            fontSize: 13,
                            fontStyle: FontStyle.italic,
                            color: subtextColor,
                          ),
                        ),
                      )
                    else
                      Column(
                        children: options.map<Widget>((opt) {
                          final optId = opt['id']?.toString() ?? '';
                          final text = opt['text']?.toString() ?? '';
                          final voters =
                              List<String>.from(opt['voter_ids'] ?? []);

                          final currentUserId = context
                              .read<ChatMessageProvider>()
                              .currentUserId;
                          final isVotedByUser = currentUserId != null &&
                              voters.contains(currentUserId);

                          final isSelected = _optimisticSelectedIds != null
                              ? _optimisticSelectedIds!.contains(optId)
                              : isVotedByUser;

                          final int votes = opt['votes'] ?? voters.length;
                          final int displayTotalVotes = totalVotes;
                          final double percentage = displayTotalVotes > 0
                              ? (votes / displayTotalVotes).clamp(0.0, 1.0)
                              : 0.0;
                          final int pctInt = (percentage * 100).round();

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Material(
                              color: Colors.transparent,
                              child: InkWell(
                                onTap: isEnded || _isVoting
                                    ? null
                                    : () => _vote(
                                          optId,
                                          allowMultiple: allowMultiple,
                                          currentlySelected: isSelected,
                                        ),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? accentGreen.withValues(alpha: isDark ? 0.16 : 0.12)
                                        : (isDark
                                            ? Colors.white.withValues(alpha: 0.05)
                                            : Colors.black.withValues(alpha: 0.03)),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isSelected
                                          ? accentGreen.withValues(alpha: isDark ? 0.45 : 0.35)
                                          : (isDark
                                              ? Colors.white.withValues(alpha: 0.09)
                                              : Colors.black.withValues(alpha: 0.06)),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Top row: Radio/check + Text + Vote count
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          _buildSelectionIndicator(
                                            isSelected: isSelected,
                                            isMultiple: allowMultiple,
                                            accentGreen: accentGreen,
                                            isDark: isDark,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              ChatTextUtils.cleanMentions(text),
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: textColor,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (displayTotalVotes > 0) ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              '$votes ${votes == 1 ? 'vote' : 'votes'}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: isSelected
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: isSelected
                                                    ? (widget.isMe
                                                        ? Colors.white
                                                        : accentGreen)
                                                    : subtextColor,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),

                                      // Bottom row: Sleek progress bar + Percentage
                                      if (displayTotalVotes > 0) ...[
                                        const SizedBox(height: 6),
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 29,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                  child: Container(
                                                    height: 5,
                                                    color: Colors.white
                                                        .withValues(
                                                      alpha:
                                                          isDark ? 0.15 : 0.1,
                                                    ),
                                                    child:
                                                        AnimatedFractionallySizedBox(
                                                      duration: const Duration(
                                                        milliseconds: 400,
                                                      ),
                                                      curve:
                                                          Curves.easeOutCubic,
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      widthFactor: percentage,
                                                      child: Container(
                                                        decoration:
                                                            BoxDecoration(
                                                          color: isSelected
                                                              ? accentGreen
                                                              : Colors.white
                                                                  .withValues(
                                                                  alpha: 0.5,
                                                                ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(4),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 10),
                                              Text(
                                                '$pctInt%',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: isSelected
                                                      ? (widget.isMe
                                                          ? Colors.white
                                                          : accentGreen)
                                                      : subtextColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                  ],
                ),
              ),

              // Bottom Bar: View Votes Button & Embedded Timestamp
              Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.03),
                  border: Border(
                    top: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 12,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _showVotesBottomSheet(
                              context,
                              question: question,
                              options: options,
                              totalVotes: totalVotes,
                            ),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 2,
                                horizontal: 4,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.how_to_vote_outlined,
                                    size: 14,
                                    color: widget.isMe ? textColor.withValues(alpha: 0.85) : accentCyan,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      totalVotes > 0
                                          ? 'View $totalVotes ${totalVotes == 1 ? 'vote' : 'votes'}'
                                          : 'View votes',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: widget.isMe ? textColor : accentCyan,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 14,
                                    color: widget.isMe ? textColor.withValues(alpha: 0.85) : accentCyan,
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
                            DateFormat('hh:mm a').format(widget.message.sentAt.toLocal()),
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
                              status: _mapMessageStatus(widget.message.status),
                              size: 13,
                              color: metaColor,
                              readColor: accentCyan,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ticks.MessageStatus _mapMessageStatus(dynamic chatMessageStatus) {
    if (chatMessageStatus == null) return ticks.MessageStatus.sent;
    final name = chatMessageStatus.toString().split('.').last.toLowerCase();
    switch (name) {
      case 'sending':
        return ticks.MessageStatus.sending;
      case 'sent':
        return ticks.MessageStatus.sent;
      case 'delivered':
        return ticks.MessageStatus.delivered;
      case 'read':
        return ticks.MessageStatus.read;
      case 'failed':
        return ticks.MessageStatus.failed;
      default:
        return ticks.MessageStatus.sent;
    }
  }

  Widget _buildSelectionIndicator({
    required bool isSelected,
    required bool isMultiple,
    required Color accentGreen,
    required bool isDark,
  }) {
    if (isMultiple) {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 19,
        height: 19,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          color: isSelected ? accentGreen : Colors.transparent,
          border: Border.all(
            color: isSelected
                ? accentGreen
                : Colors.white.withValues(alpha: 0.5),
            width: 1.5,
          ),
        ),
        child: isSelected
            ? const Icon(
                Icons.check_rounded,
                size: 13,
                color: Colors.white,
              )
            : null,
      );
    } else {
      return AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 19,
        height: 19,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected
                ? accentGreen
                : Colors.white.withValues(alpha: 0.5),
            width: 1.5,
          ),
        ),
        child: isSelected
            ? Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accentGreen,
                ),
              )
            : null,
      );
    }
  }

  String _timeLeft(DateTime endsAt) {
    final diff = endsAt.difference(DateTime.now());
    if (diff.isNegative) return 'Ended';
    if (diff.inHours > 24) return '${diff.inDays}d left';
    if (diff.inHours > 0) return '${diff.inHours}h left';
    return '${diff.inMinutes}m left';
  }

  void _vote(
    String optionId, {
    required bool allowMultiple,
    required bool currentlySelected,
  }) async {
    if (_isVoting) return;

    HapticFeedback.selectionClick();

    setState(() {
      _isVoting = true;
      if (allowMultiple) {
        final current = Set<String>.from(_optimisticSelectedIds ?? {});
        if (currentlySelected) {
          current.remove(optionId);
        } else {
          current.add(optionId);
        }
        _optimisticSelectedIds = current;
      } else {
        if (currentlySelected) {
          _optimisticSelectedIds = {};
        } else {
          _optimisticSelectedIds = {optionId};
        }
      }
    });

    try {
      final provider = context.read<ChatMessageProvider>();
      await provider.voteInPoll(
        messageId: widget.message.id,
        optionId: optionId,
      );
    } catch (e) {
      logE('Poll voting error', error: e);
      if (mounted) {
        AppSnackbar.error('Failed to submit vote. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isVoting = false;
        });
      }
    }
  }

  void _showVotesBottomSheet(
    BuildContext context, {
    required String question,
    required List<Map<String, dynamic>> options,
    required int totalVotes,
  }) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        const accentGreen = Color(0xFF00A884);

        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              child: Material(
                color: isDark ? Colors.black : theme.scaffoldBackgroundColor,
                child: SafeArea(
                  child: CustomScrollView(
                    controller: scrollController,
                    slivers: [
                      // Drag Handle
                      SliverToBoxAdapter(
                        child: Center(
                          child: Container(
                            margin: const EdgeInsets.only(top: 12, bottom: 4),
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),

                      // Pinned AppBar
                      const SliverAppBar(
                        title: Text('Poll Results'),
                        centerTitle: true,
                        pinned: true,
                        automaticallyImplyLeading: false,
                      ),

                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate([
                            // Question Card
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white10
                                      : Colors.black12,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    ChatTextUtils.cleanMentions(question),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.how_to_vote_rounded,
                                        size: 16,
                                        color: accentGreen,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '$totalVotes ${totalVotes == 1 ? 'vote' : 'votes'} total',
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: accentGreen,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 16),

                            // Option vote breakdown
                            ...options.map((opt) {
                              final text = opt['text']?.toString() ?? '';
                              final voters =
                                  List<String>.from(opt['voter_ids'] ?? []);
                              final votes = opt['votes'] ?? voters.length;
                              final pct = totalVotes > 0
                                  ? ((votes / totalVotes) * 100).toInt()
                                  : 0;

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.05)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white10
                                          : Colors.black12,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              text,
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black87,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: accentGreen
                                                  .withValues(alpha: 0.15),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              '$votes ($pct%)',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold,
                                                color: accentGreen,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: LinearProgressIndicator(
                                          value: totalVotes > 0
                                              ? votes / totalVotes
                                              : 0.0,
                                          backgroundColor: isDark
                                              ? Colors.white10
                                              : Colors.grey.shade200,
                                          valueColor:
                                              const AlwaysStoppedAnimation<
                                                  Color>(
                                            accentGreen,
                                          ),
                                          minHeight: 8,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),

                            const SizedBox(height: 20),
                          ]),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
