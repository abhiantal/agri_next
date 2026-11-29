// ============================================================
// FILE: lib/features/chats/bottom_sheets/nova_chat_copilot_bottom_sheet.dart
// PURPOSE: Futuristic Nova AI Assistant Bottom Sheet for Chat
// STYLE: Standard separated header container theme
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/ai_services/features/social/chat_ai_service.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/providers/day_task_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class NovaChatCopilotBottomSheet extends StatefulWidget {
  final String chatId;
  final String chatTitle;
  final List<ChatMessageModel> recentMessages;
  final Function(String replyText)? onSelectReply;

  const NovaChatCopilotBottomSheet({
    super.key,
    required this.chatId,
    required this.chatTitle,
    required this.recentMessages,
    this.onSelectReply,
  });

  static Future<void> show(
    BuildContext context, {
    required String chatId,
    required String chatTitle,
    required List<ChatMessageModel> recentMessages,
    Function(String replyText)? onSelectReply,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NovaChatCopilotBottomSheet(
        chatId: chatId,
        chatTitle: chatTitle,
        recentMessages: recentMessages,
        onSelectReply: onSelectReply,
      ),
    );
  }

  @override
  State<NovaChatCopilotBottomSheet> createState() =>
      _NovaChatCopilotBottomSheetState();
}

typedef NovaChatCopilotSheet = NovaChatCopilotBottomSheet;

class _NovaChatCopilotBottomSheetState
    extends State<NovaChatCopilotBottomSheet> {
  bool _isLoading = true;
  String _summary = '';
  List<String> _keyPoints = [];
  List<String> _actionItems = [];
  String _sentiment = 'Constructive';
  List<String> _smartReplies = [];

  final Set<String> _addedActionItems = <String>{};

  @override
  void initState() {
    super.initState();
    _analyzeThread();
  }

  Future<void> _analyzeThread() async {
    setState(() => _isLoading = true);

    final texts = widget.recentMessages
        .where((m) => m.textContent != null && m.textContent!.trim().isNotEmpty)
        .map((m) => '${m.senderName ?? 'User'}: ${m.textContent!}')
        .toList();

    if (texts.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _summary =
              'No textual messages found in the recent window to synthesize.';
          _keyPoints = [];
          _actionItems = [];
          _smartReplies = [
            'Understood',
            'Sounds good!',
            'Let\'s catch up later',
          ];
        });
      }
      return;
    }

    try {
      final aiService = ChatAIService();
      final result = await aiService.summarizeThread(
        topicTitle: widget.chatTitle,
        messageTexts: texts,
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
          _summary =
              result['summary'] as String? ?? 'Thread summarized successfully.';
          _keyPoints = List<String>.from(result['keyPoints'] ?? []);
          _actionItems = List<String>.from(result['actionItems'] ?? []);
          _sentiment = result['sentiment'] as String? ?? 'Constructive';
          _smartReplies = List<String>.from(result['smartReplies'] ?? []);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _summary =
              'Recent conversation centers on updates and ongoing tasks in ${widget.chatTitle}.';
          _keyPoints = ['Thread context captured', 'Ready for responses'];
          _actionItems = [];
          _smartReplies = [
            'Thanks for the update!',
            'Working on this now',
            'Let me check and get back',
          ];
        });
      }
    }
  }

  Future<void> _addDayTask(String actionItemText) async {
    HapticFeedback.mediumImpact();
    try {
      final dayTaskProvider = context.read<DayTaskProvider>();
      final now = DateTime.now();
      await dayTaskProvider.createTask(
        taskName: actionItemText,
        taskDescription: 'Auto-extracted from chat: ${widget.chatTitle}',
        taskDate: now,
        startTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 15))),
        endTime: TimeOfDay.fromDateTime(now.add(const Duration(minutes: 60))),
        priority: 'medium',
      );

      if (!mounted) return;
      setState(() {
        _addedActionItems.add(actionItemText);
      });

      AppSnackbar.success('Synced "$actionItemText" to your Day Tasks!');
    } catch (e) {
      if (mounted) {
        AppSnackbar.error('Unable to create task. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Nova Chat Copilot',
                    subtitle: widget.chatTitle.isNotEmpty
                        ? widget.chatTitle
                        : 'Thread synthesis & smart actions',
                    icon: Icons.auto_awesome_rounded,
                    badge: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'AI 2.0',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        Icons.refresh_rounded,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      tooltip: 'Re-analyze',
                      visualDensity: VisualDensity.compact,
                      onPressed: _analyzeThread,
                    ),
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Scrollable body
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                      children: [
                        if (_isLoading) ...[
                          const SizedBox(height: 40),
                          Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Nova is synthesizing messages & extracting tasks...',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 40),
                        ] else ...[
                          // 1. Thread Summary (TL;DR)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.bolt_rounded,
                                      size: 18,
                                      color: colorScheme.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Executive Summary (TL;DR)',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.primary,
                                      ),
                                    ),
                                    const Spacer(),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.primaryContainer,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _sentiment,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _summary,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    height: 1.4,
                                  ),
                                ),
                                if (_keyPoints.isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  ..._keyPoints.map(
                                    (pt) => Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '• ',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              pt,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                    height: 1.3,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),

                          // 2. Action Items
                          if (_actionItems.isNotEmpty) ...[
                            Row(
                              children: [
                                Icon(
                                  Icons.task_alt_rounded,
                                  size: 16,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Action Items Extracted',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  'Tap + to sync to Day Tasks',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ..._actionItems.map((item) {
                              final isAdded = _addedActionItems.contains(item);
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isAdded
                                        ? colorScheme.primary
                                        : colorScheme.outlineVariant,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          decoration: isAdded
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: isAdded
                                          ? null
                                          : () => _addDayTask(item),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isAdded
                                              ? colorScheme.primaryContainer
                                              : colorScheme.primary,
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              isAdded
                                                  ? Icons.done_rounded
                                                  : Icons.add_task_rounded,
                                              size: 14,
                                              color: isAdded
                                                  ? colorScheme.primary
                                                  : colorScheme.onPrimary,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              isAdded ? 'Synced' : 'Add Task',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: isAdded
                                                    ? colorScheme.primary
                                                    : colorScheme.onPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            const SizedBox(height: 14),
                          ],

                          // 3. Smart Quick Replies
                          if (_smartReplies.isNotEmpty) ...[
                            Row(
                              children: [
                                Icon(
                                  Icons.reply_all_rounded,
                                  size: 16,
                                  color: colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Nova Quick Replies',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _smartReplies.map((reply) {
                                return ActionChip(
                                  avatar: Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 13,
                                    color: colorScheme.primary,
                                  ),
                                  label: Text(
                                    reply,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  backgroundColor:
                                      colorScheme.surfaceContainerLow,
                                  side: BorderSide(
                                    color: colorScheme.outlineVariant,
                                    width: 1,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    Navigator.pop(context);
                                    widget.onSelectReply?.call(reply);
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
