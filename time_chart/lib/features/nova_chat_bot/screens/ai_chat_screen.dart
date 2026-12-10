// lib/ai_services/features/ai_chat/screens/ai_chat_screen.dart
// NOVA AI CHAT - 100% APP-THEME DRIVEN WITH LOCAL CHAT HISTORY & MEDIA UTILITY

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/ai_services/features/ai_chat/ai_chat_history_service.dart';
import 'package:time_chart/ai_services/features/ai_chat/ai_chat_service.dart';
import 'package:time_chart/features/nova_chat_bot/widgets/ai_chat_bubble.dart';
import 'package:time_chart/features/nova_chat_bot/bottom_sheets/ai_chat_history_bottom_sheet.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/logger.dart';

class AiChatScreen extends StatefulWidget {
  final String? initialPrompt;
  final String? initialSessionId;

  const AiChatScreen({super.key, this.initialPrompt, this.initialSessionId});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();

  final AiChatService _chatService = AiChatService();
  final AiChatHistoryService _historyService = AiChatHistoryService();

  final List<AiChatMessage> _messages = [];
  String? _currentSessionId;
  String _currentSessionTitle = 'New Conversation';
  bool _isLoading = false;
  bool _memPalaceActive = true;
  String? _attachedMediaPath;
  String? _attachedMediaType;
  AiChatMessage? _replyingToMessage;

  final List<String> _suggestions = [
    '⚡ Give me an executive motivation push',
    '🎯 Plan my schedule today',
    '🧠 What did I record in MemPalace?',
    '📊 Review my task consistency',
    '💡 Brainstorm high-impact habits',
    '📝 Draft a reflective diary entry',
  ];

  @override
  void initState() {
    super.initState();
    _initSession();

    if (widget.initialPrompt != null &&
        widget.initialPrompt!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleSendMessage(widget.initialPrompt!);
      });
    }
  }

  Future<void> _initSession() async {
    // If an explicit session was requested (e.g. via deep link or navigation), load it
    if (widget.initialSessionId != null) {
      try {
        final savedMessages = await _historyService.getMessages(
          widget.initialSessionId!,
        );
        if (mounted) {
          setState(() {
            _currentSessionId = widget.initialSessionId;
            _messages.clear();
            if (savedMessages.isNotEmpty) {
              _messages.addAll(savedMessages);
            }
          });
          _scrollToBottom();
          return;
        }
      } catch (e) {
        logW(
          'Failed restoring initialSessionId ${widget.initialSessionId}: $e',
        );
      }
    }

    // Default: Open a fresh new conversation by default when opening AI chats screen
    await _startNewConversation(silent: true);
  }

  Future<void> _startNewConversation({bool silent = false}) async {
    // If the current screen is already on an empty session, don't create duplicates
    if (_messages.isEmpty && _currentSessionId != null) {
      if (!silent) {
        AppSnackbar.info(
          title: 'New Conversation',
          message: 'Already in a fresh conversation',
        );
      }
      return;
    }

    try {
      final session = await _historyService.createSession(
        isMemPalaceActive: _memPalaceActive,
      );

      if (mounted) {
        setState(() {
          _currentSessionId = session.id;
          _currentSessionTitle = session.title;
          _messages.clear();
          _attachedMediaPath = null;
          _attachedMediaType = null;
        });
        _scrollToBottom();
        if (!silent) {
          AppSnackbar.info(
            title: 'New Conversation',
            message: 'Started fresh AI session',
          );
        }
      }
    } catch (e) {
      logE('Error creating new conversation: $e');
      if (mounted) {
        setState(() {
          _messages.clear();
        });
      }
    }
  }

  Future<void> _loadSession(AiChatSession session) async {
    try {
      final savedMessages = await _historyService.getMessages(session.id);
      if (mounted) {
        setState(() {
          _currentSessionId = session.id;
          _currentSessionTitle = session.title;
          _memPalaceActive = session.isMemPalaceActive;
          _attachedMediaPath = null;
          _attachedMediaType = null;
          _messages.clear();
          if (savedMessages.isNotEmpty) {
            _messages.addAll(savedMessages);
          }
        });
        _scrollToBottom();
      }
    } catch (e) {
      logE('Error loading session ${session.id}: $e');
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutQuad,
        );
      }
    });
    // Secondary scroll to catch images / markdown late layout expansions
    Future.delayed(const Duration(milliseconds: 100), () {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutQuad,
        );
      }
    });
  }

  Future<void> _handleSendMessage([
    String? overrideText,
    String? attachedMedia,
    String? detectedType,
  ]) async {
    final rawText = overrideText ?? _inputController.text;
    final text = rawText.trim();
    final mediaPath = attachedMedia ?? _attachedMediaPath;
    final mediaType = detectedType ?? _attachedMediaType;

    if ((text.isEmpty && mediaPath == null) || _isLoading) return;

    final replyContext = _replyingToMessage;
    final replySnippet = replyContext != null
        ? (replyContext.text.length > 90
              ? '${replyContext.text.substring(0, 90).replaceAll('\n', ' ')}...'
              : replyContext.text.replaceAll('\n', ' '))
        : null;

    // Immediately clear input controller, attached media, and reply state
    _inputController.clear();
    setState(() {
      _attachedMediaPath = null;
      _attachedMediaType = null;
      _replyingToMessage = null;
    });

    if (_currentSessionId == null) {
      final session = await _historyService.createSession(
        isMemPalaceActive: _memPalaceActive,
      );
      _currentSessionId = session.id;
      _currentSessionTitle = session.title;
    }

    final promptText = text.isNotEmpty
        ? text
        : (mediaType == 'image'
              ? 'Please inspect and analyze this attached image in detail.'
              : (mediaType == 'audio'
                    ? 'Please transcribe and summarize this audio recording.'
                    : 'Please analyze this video proof demonstration.'));

    final userMessage = AiChatMessage(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}_user',
      text: promptText,
      isUser: true,
      timestamp: DateTime.now(),
      mediaPath: mediaPath,
      mediaType: mediaType,
      replyToText: replySnippet,
    );

    // Update session title in state if it's the initial prompt
    if (_currentSessionTitle == 'New Conversation') {
      String cleanTitle = promptText
          .trim()
          .replaceFirst(RegExp(r'^#+\s*'), '')
          .replaceAll(RegExp(r'\*\*|__'), '')
          .replaceAll('\n', ' ');
      if (cleanTitle.length > 38) {
        cleanTitle = '${cleanTitle.substring(0, 38).trim()}...';
      }
      if (cleanTitle.isNotEmpty) {
        _currentSessionTitle = cleanTitle;
      }
    }

    setState(() {
      _messages.add(userMessage);
      _isLoading = true;
    });
    _scrollToBottom();

    // Persist user query locally
    await _historyService.saveMessage(
      sessionId: _currentSessionId!,
      message: userMessage,
    );

    // If this prompt is replying to an AI statement, include context for accurate conversational flow
    final queryForAi = replySnippet != null
        ? '[Replying to previous statement: "$replySnippet"]\n\n$promptText'
        : promptText;

    // Prior session messages before the current prompt (ChatGPT multi-turn context)
    final priorHistory = _messages.length > 1
        ? _messages.sublist(0, _messages.length - 1)
        : const <AiChatMessage>[];

    // Call free unlimited online / local router
    try {
      final reply = await _chatService.sendMessage(
        prompt: queryForAi,
        enableMemPalace: _memPalaceActive,
        mediaPath: mediaPath,
        mediaType: mediaType,
        conversationHistory: priorHistory,
      );

      if (mounted) {
        setState(() {
          _messages.add(reply);
          _isLoading = false;
        });
        _scrollToBottom();

        // Persist AI reply locally
        await _historyService.saveMessage(
          sessionId: _currentSessionId!,
          message: reply,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbar.error('Unable to get AI response. Please try again.');
      }
    }
  }

  /// Handle Thumbs Up / Thumbs Down message reactions
  Future<void> _handleReaction(String messageId, bool? isLiked) async {
    setState(() {
      final index = _messages.indexWhere((m) => m.id == messageId);
      if (index != -1) {
        _messages[index] = _messages[index].copyWith(isLiked: isLiked);
      }
    });

    await _historyService.updateMessageReaction(messageId, isLiked);

    if (isLiked == true) {
      AppSnackbar.success('Marked as helpful 👍');
    } else if (isLiked == false) {
      AppSnackbar.info(
        title: 'Feedback Recorded',
        message: 'Marked as not helpful 👎',
      );
    }
  }

  /// ChatGPT-style inline prompt editing: updates prompt, discards subsequent turns, and regenerates response
  Future<void> _handleSaveEdit(String messageId, String newText) async {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index == -1 || _isLoading) return;

    final originalMsg = _messages[index];
    final updatedMsg = originalMsg.copyWith(text: newText);

    setState(() {
      _messages[index] = updatedMsg;
      // Discard subsequent messages from this point onward (ChatGPT branching behavior)
      if (index + 1 < _messages.length) {
        _messages.removeRange(index + 1, _messages.length);
      }
      _isLoading = true;
    });
    _scrollToBottom();

    // Sync deletion and update to SQLite
    if (_currentSessionId != null) {
      await _historyService.deleteMessagesAfter(
        _currentSessionId!,
        originalMsg.timestamp,
      );
      await _historyService.saveMessage(
        sessionId: _currentSessionId!,
        message: updatedMsg,
      );
    }

    // Prior session messages before the edited prompt
    final priorHistory = _messages.length > 1
        ? _messages.sublist(0, _messages.length - 1)
        : const <AiChatMessage>[];

    // Call free unlimited online AI router
    try {
      final reply = await _chatService.sendMessage(
        prompt: newText,
        enableMemPalace: _memPalaceActive,
        mediaPath: updatedMsg.mediaPath,
        mediaType: updatedMsg.mediaType,
        conversationHistory: priorHistory,
      );

      if (mounted) {
        setState(() {
          _messages.add(reply);
          _isLoading = false;
        });
        _scrollToBottom();

        if (_currentSessionId != null) {
          await _historyService.saveMessage(
            sessionId: _currentSessionId!,
            message: reply,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbar.error('Unable to regenerate response. Please try again.');
      }
    }
  }

  /// Load user query into input box for quick editing and re-asking
  void _handleEditPrompt(String promptText) {
    _inputController.text = promptText;
    _inputController.selection = TextSelection.fromPosition(
      TextPosition(offset: promptText.length),
    );
    _focusNode.requestFocus();
    AppSnackbar.info(
      title: 'Edit Prompt',
      message: 'Modify your prompt and hit send to retry.',
    );
  }

  /// Set up reply banner above input bar
  void _handleReply(AiChatMessage message) {
    setState(() {
      _replyingToMessage = message;
    });
    _focusNode.requestFocus();
  }

  /// Regenerate answer for the preceding prompt
  Future<void> _handleRegenerate(AiChatMessage aiMessage) async {
    final aiIndex = _messages.indexWhere((m) => m.id == aiMessage.id);
    String promptToRetry = '';
    String? mediaPath;
    String? mediaType;

    if (aiIndex > 0) {
      for (int i = aiIndex - 1; i >= 0; i--) {
        if (_messages[i].isUser) {
          promptToRetry = _messages[i].text;
          mediaPath = _messages[i].mediaPath;
          mediaType = _messages[i].mediaType;
          break;
        }
      }
    }

    if (promptToRetry.isEmpty) {
      AppSnackbar.info(
        title: 'Regenerate',
        message: 'No preceding prompt found to regenerate.',
      );
      return;
    }

    AppSnackbar.info(
      title: 'Regenerating',
      message: 'Asking NOVA for a fresh response...',
    );

    await _handleSendMessage(promptToRetry, mediaPath, mediaType);
  }

  /// Use EnhancedMediaPicker from lib/media_utility
  Future<void> _pickMediaAttachment() async {
    try {
      final picked = await EnhancedMediaPicker.pickMedia(
        context,
        config: const MediaPickerConfig(
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          allowAudio: true,
          autoCompress: true,
          fixRotation: true,
        ),
      );

      if (picked != null && mounted) {
        final ext = p.extension(picked.path).toLowerCase();
        String detectedType = 'image';
        if (['.mp4', '.mov', '.avi', '.mkv', '.webm', '.3gp'].contains(ext)) {
          detectedType = 'video';
        } else if ([
          '.m4a',
          '.mp3',
          '.wav',
          '.aac',
          '.ogg',
          '.flac',
        ].contains(ext)) {
          detectedType = 'audio';
        }

        setState(() {
          _attachedMediaPath = picked.path;
          _attachedMediaType = detectedType;
        });

        AppSnackbar.success(
          'Attached ${detectedType.toUpperCase()}: ${p.basename(picked.path)}',
        );
      }
    } catch (e) {
      logE('Error picking media with EnhancedMediaPicker: $e');
      AppSnackbar.error('Could not attach selected media. Please try again.');
    }
  }

  void _clearChat(ColorScheme colorScheme) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colorScheme.surface,
        title: Text(
          'Clear Conversation?',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'This will reset your current screen chat. Past conversations remain saved in Chat History.',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.roseAccent,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _messages.clear();
              });
              AppSnackbar.info(
                title: 'Chat Reset',
                message: 'Current conversation view cleared',
              );
            },
            child: const Text('Clear', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  /// Displays the standalone Chat History viewer bottom sheet
  Future<void> _showHistorySheet() async {
    final selectedSession = await AiChatHistoryBottomSheet.show(
      context,
      currentSessionId: _currentSessionId,
      historyService: _historyService,
      onStartNewConversation: () => _startNewConversation(),
    );
    if (selectedSession != null && mounted) {
      _loadSession(selectedSession);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: colorScheme.surface,
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: colorScheme.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 8,
          leadingWidth: 54,
          leading: Padding(
            padding: const EdgeInsets.only(left: 14),
            child: Center(
              child: _IconBtn(
                icon: Icons.arrow_back_rounded,
                onTap: () => Navigator.maybePop(context),
                colorScheme: colorScheme,
              ),
            ),
          ),
          title: Row(
            children: [
              // ── AI Glow Icon Button ──
              _AiGlowIcon(colorScheme: colorScheme),
              const SizedBox(width: 10),
              Text(
                'NOVA AI',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                  letterSpacing: -0.2,
                  color: colorScheme.onSurface,
                ),
              ),
            ],
          ),

          actions: [
            // ── Options Menu (_IconBtn style) ──
            Material(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 40,
                height: 40,
                child: PopupMenuButton<String>(
                  tooltip: 'Options',
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  color: colorScheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  onSelected: (value) {
                    if (value == 'new_chat') {
                      _startNewConversation();
                    } else if (value == 'history') {
                      _showHistorySheet();
                    } else if (value == 'toggle_memory') {
                      setState(() => _memPalaceActive = !_memPalaceActive);
                      if (_memPalaceActive) {
                        AppSnackbar.success(
                          'Personal Memory Active: NOVA searches your local SQLite diaries/tasks to personalize answers based on your actual life and goals.',
                        );
                      } else {
                        AppSnackbar.info(
                          title: 'Standard Fresh AI',
                          message:
                              'NOVA answers general questions normally without reading your personal diary or task database.',
                        );
                      }
                    } else if (value == 'clear') {
                      _clearChat(colorScheme);
                    }
                  },
                  itemBuilder: (ctx) => [
                    PopupMenuItem(
                      value: 'new_chat',
                      child: Row(
                        children: [
                          const Icon(
                            Icons.add_comment_outlined,
                            size: 18,
                            color: AppTheme.emeraldAccent,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'New Conversation',
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'history',
                      child: Row(
                        children: [
                          Icon(
                            Icons.history_rounded,
                            size: 18,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Chat History',
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                    // ── Memory Toggle Item with Note ──
                    PopupMenuItem(
                      value: 'toggle_memory',
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: SizedBox(
                        width: 290,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: _memPalaceActive
                                        ? const Color(
                                            0xFF00F2FE,
                                          ).withValues(alpha: 0.15)
                                        : colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    Icons.psychology_rounded,
                                    size: 18,
                                    color: _memPalaceActive
                                        ? const Color(0xFF00F2FE)
                                        : colorScheme.onSurfaceVariant
                                              .withValues(alpha: 0.6),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Personal Memory',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: colorScheme.onSurface,
                                        ),
                                      ),
                                      Text(
                                        _memPalaceActive
                                            ? 'ON (Cyan Sparkle 🧠)'
                                            : 'OFF (Grey)',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: _memPalaceActive
                                              ? (isDark
                                                    ? const Color(0xFF00F2FE)
                                                    : const Color(0xFF0369A1))
                                              : colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IgnorePointer(
                                  child: SizedBox(
                                    height: 24,
                                    width: 34,
                                    child: Transform.scale(
                                      scale: 0.75,
                                      child: Switch(
                                        value: _memPalaceActive,
                                        activeThumbColor: isDark
                                            ? const Color(0xFF00F2FE)
                                            : const Color(0xFF0284C7),
                                        activeTrackColor:
                                            (isDark
                                                    ? const Color(0xFF00F2FE)
                                                    : const Color(0xFF0284C7))
                                                .withValues(alpha: 0.35),
                                        inactiveThumbColor: colorScheme
                                            .onSurfaceVariant
                                            .withValues(alpha: 0.6),
                                        inactiveTrackColor: colorScheme
                                            .outlineVariant
                                            .withValues(alpha: 0.3),
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        onChanged: (_) {},
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: _memPalaceActive
                                    ? (isDark
                                              ? const Color(0xFF00F2FE)
                                              : const Color(0xFF0284C7))
                                          .withValues(alpha: 0.08)
                                    : colorScheme.surfaceContainerHighest
                                          .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _memPalaceActive
                                      ? (isDark
                                                ? const Color(0xFF00F2FE)
                                                : const Color(0xFF0284C7))
                                            .withValues(alpha: 0.3)
                                      : colorScheme.outlineVariant.withValues(
                                          alpha: 0.2,
                                        ),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.info_outline_rounded,
                                        size: 13,
                                        color: _memPalaceActive
                                            ? (isDark
                                                  ? const Color(0xFF00F2FE)
                                                  : const Color(0xFF0369A1))
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'How AI Works:',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: _memPalaceActive
                                              ? (isDark
                                                    ? const Color(0xFF00F2FE)
                                                    : const Color(0xFF0369A1))
                                              : colorScheme.onSurface,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '• ON (Cyan Sparkle 🧠): Personal Memory Active: NOVA searches your local SQLite diaries/tasks to personalize answers based on your actual life and goals.',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      height: 1.35,
                                      fontWeight: _memPalaceActive
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      color: _memPalaceActive
                                          ? colorScheme.onSurface
                                          : colorScheme.onSurfaceVariant
                                                .withValues(alpha: 0.7),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '• OFF (Grey): Standard Fresh AI (ChatGPT style): NOVA answers general questions normally without reading your personal diary or task database.',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      height: 1.35,
                                      fontWeight: !_memPalaceActive
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                      color: !_memPalaceActive
                                          ? colorScheme.onSurface
                                          : colorScheme.onSurfaceVariant
                                                .withValues(alpha: 0.7),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'clear',
                      child: Row(
                        children: const [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: AppTheme.roseAccent,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Clear View',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.roseAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.only(
                    left: 14,
                    right: 14,
                    top: 12,
                    bottom: 24,
                  ),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final message = _messages[index];
                    return AiChatMessageTile(
                      message: message,
                      isDark: theme.brightness == Brightness.dark,
                      onReaction: _handleReaction,
                      onEditPrompt: _handleEditPrompt,
                      onSaveEdit: _handleSaveEdit,
                      onReply: _handleReply,
                      onRegenerate: _handleRegenerate,
                    );
                  },
                ),
              ),
              if (_isLoading) _buildTypingIndicator(colorScheme),
              if (_messages.length <= 1) _buildSuggestions(colorScheme),
              _buildInputBar(colorScheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'NOVA is thinking...',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestions(ColorScheme colorScheme) {
    return Container(
      height: 44,
      margin: const EdgeInsets.only(bottom: 6),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: _suggestions.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final prompt = _suggestions[index];
          return ActionChip(
            label: Text(
              prompt,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            backgroundColor: colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.6,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
            onPressed: () => _handleSendMessage(prompt),
          );
        },
      ),
    );
  }

  Widget _buildInputBar(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            width: 0.8,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Quoted Reply Banner ──
          if (_replyingToMessage != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.65,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border(
                  left: BorderSide(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF00F2FE)
                        : const Color(0xFF0284C7),
                    width: 3,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.reply_rounded,
                    size: 16,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF00F2FE)
                        : const Color(0xFF0284C7),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Replying to NOVA AI',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF00F2FE)
                                : const Color(0xFF0369A1),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _replyingToMessage!.text.replaceAll('\n', ' '),
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    color: colorScheme.onSurfaceVariant,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => setState(() => _replyingToMessage = null),
                  ),
                ],
              ),
            ),
          ],

          if (_attachedMediaPath != null) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.4),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    _attachedMediaType == 'audio'
                        ? Icons.audiotrack_rounded
                        : (_attachedMediaType == 'video'
                              ? Icons.videocam_rounded
                              : Icons.image_rounded),
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _attachedMediaPath!.split(RegExp(r'[\\/]')).last,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    color: colorScheme.onSurfaceVariant,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      setState(() {
                        _attachedMediaPath = null;
                        _attachedMediaType = null;
                      });
                    },
                  ),
                ],
              ),
            ),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // ── Attach Button (_IconBtn style) ──
              _IconBtn(
                icon: Icons.attach_file_rounded,
                tooltip: 'Attach Image / Video / Audio',
                onTap: _pickMediaAttachment,
                colorScheme: colorScheme,
              ),
              const SizedBox(width: 8),

              // ── Text Input ──
              Expanded(
                child: CustomTextField(
                  controller: _inputController,
                  focusNode: _focusNode,
                  hint: _attachedMediaPath != null
                      ? 'Add instructions for attached media...'
                      : 'Ask NOVA AI anything...',
                  maxLines: 4,
                  minLines: 1,
                  showBorder: true,
                  filled: true,
                  fillColor: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.6,
                  ),
                  borderColor: colorScheme.outlineVariant.withValues(
                    alpha: 0.45,
                  ),
                  focusedBorderColor: colorScheme.primary,
                  borderRadius: BorderRadius.circular(18),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 14.5,
                    color: colorScheme.onSurface,
                  ),
                  hintStyle: TextStyle(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                    fontSize: 14,
                  ),
                  onSubmitted: (_) => _handleSendMessage(),
                ),
              ),
              const SizedBox(width: 8),

              // ── Send Button (Matches glowing gradient & 12px radius) ──
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: _isLoading
                      ? null
                      : const LinearGradient(
                          colors: [Color(0xFF00F2FE), Color(0xFF4FACFE)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  color: _isLoading
                      ? colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.6,
                        )
                      : null,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: _isLoading
                      ? null
                      : [
                          BoxShadow(
                            color: const Color(
                              0xFF00F2FE,
                            ).withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _isLoading ? null : () => _handleSendMessage(),
                    child: Center(
                      child: Icon(
                        _isLoading
                            ? Icons.hourglass_top_rounded
                            : Icons.send_rounded,
                        color: _isLoading
                            ? colorScheme.onSurfaceVariant
                            : Colors.white,
                        size: 19,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// THEME-MATCHED BUTTON WIDGETS (Identical to chat_hub_screen.dart)
// ============================================================

/// 40x40 Rounded-12 Icon Button matching ChatHubScreen
class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.onTap,
    required this.colorScheme,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final ColorScheme colorScheme;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    Widget btn = Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 20, color: colorScheme.onSurfaceVariant),
        ),
      ),
    );

    if (tooltip != null) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}

/// 40x40 Glowing Futuristic Gradient Icon matching _AiChatBtn in chat_hub_screen.dart
class _AiGlowIcon extends StatelessWidget {
  const _AiGlowIcon({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF00F2FE), Color(0xFF4FACFE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF00F2FE).withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Center(
        child: Icon(Icons.auto_awesome_rounded, size: 20, color: Colors.white),
      ),
    );
  }
}
