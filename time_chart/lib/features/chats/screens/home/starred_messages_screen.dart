// ============================================================
// FILE: lib/features/chats/screens/home/starred_messages_screen.dart
// PURPOSE: Dedicated screen for browsing, searching, and managing starred messages
// STYLE: Clean app theme matching archived_chats_screen.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../model/chat_attachment_model.dart';
import '../../model/chat_message_model.dart';
import '../../repositories/chat_message_repository.dart';
import '../../utils/chat_date_utils.dart';
import '../../widgets/common/empty_state_illustration.dart';
import '../../widgets/common/user_avatar_cached.dart';
import '../../bottom_sheets/chat_picker_bottom_sheet.dart';

class StarredMessagesScreen extends StatefulWidget {
  const StarredMessagesScreen({super.key});

  @override
  State<StarredMessagesScreen> createState() => _StarredMessagesScreenState();
}

class _StarredMessagesScreenState extends State<StarredMessagesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ChatMessageRepository _messageRepo = ChatMessageRepository();
  bool _isSearching = false;
  bool _isMultiSelectMode = false;
  final Set<String> _selectedMessageIds = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleMultiSelectMode() {
    HapticFeedback.mediumImpact();
    setState(() {
      _isMultiSelectMode = !_isMultiSelectMode;
      if (!_isMultiSelectMode) _selectedMessageIds.clear();
    });
  }

  void _toggleMessageSelection(String messageId) {
    setState(() {
      if (_selectedMessageIds.contains(messageId)) {
        _selectedMessageIds.remove(messageId);
        if (_selectedMessageIds.isEmpty) _isMultiSelectMode = false;
      } else {
        _selectedMessageIds.add(messageId);
      }
    });
  }

  Future<void> _unstarSelected() async {
    final count = _selectedMessageIds.length;
    if (count == 0) return;

    for (final id in _selectedMessageIds) {
      await _messageRepo.toggleStarMessage(id, false);
    }
    setState(() {
      _selectedMessageIds.clear();
      _isMultiSelectMode = false;
    });
    if (mounted) {
      AppSnackbar.info(
        title: '$count message${count > 1 ? 's' : ''} unstarred',
      );
    }
  }

  Future<void> _unstarAll(List<ChatMessageModel> messages) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unstar all messages?'),
        content: const Text(
          'Are you sure you want to unstar all messages in your saved list?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Unstar All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      for (final msg in messages) {
        await _messageRepo.toggleStarMessage(msg.id, false);
      }
      if (mounted) {
        AppSnackbar.info(title: 'All starred messages removed');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return StreamBuilder<List<ChatMessageModel>>(
      stream: _messageRepo.watchStarredMessages(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Starred Messages')),
            body: const Center(child: Text('Error loading starred messages')),
          );
        }
        final allStarred = snapshot.data ?? [];
        final query = _searchController.text.trim().toLowerCase();

        final filtered = query.isEmpty
            ? allStarred
            : allStarred.where((m) {
                final text = (m.textContent ?? '').toLowerCase();
                final sender = (m.senderName ?? '').toLowerCase();
                final chatName = (m.metadata['chat_name']?.toString() ?? '')
                    .toLowerCase();
                final files = m.attachments
                    .map((a) => (a.fileName ?? '').toLowerCase())
                    .join(' ');

                return text.contains(query) ||
                    sender.contains(query) ||
                    chatName.contains(query) ||
                    files.contains(query);
              }).toList();

        return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          appBar: AppBar(
            backgroundColor: colorScheme.surface,
            elevation: 0,
            leading: _isMultiSelectMode
                ? IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: _toggleMultiSelectMode,
                  )
                : IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => context.pop(),
                  ),
            title: _isMultiSelectMode
                ? Text('${_selectedMessageIds.length} selected')
                : (_isSearching
                      ? TextField(
                          controller: _searchController,
                          autofocus: true,
                          decoration: InputDecoration(
                            hintText: 'Search starred messages...',
                            hintStyle: TextStyle(
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                            ),
                            border: InputBorder.none,
                          ),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                          onChanged: (_) => setState(() {}),
                        )
                      : const Text('Starred Messages')),
            actions: [
              if (_isMultiSelectMode)
                IconButton(
                  icon: const Icon(Icons.star_outline_rounded),
                  tooltip: 'Unstar Selected',
                  onPressed: _unstarSelected,
                )
              else ...[
                IconButton(
                  icon: Icon(
                    _isSearching ? Icons.close_rounded : Icons.search_rounded,
                  ),
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      if (_isSearching) {
                        _searchController.clear();
                      }
                      _isSearching = !_isSearching;
                    });
                  },
                ),
                if (allStarred.isNotEmpty && !_isSearching)
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (val) {
                      if (val == 'select') {
                        _toggleMultiSelectMode();
                      } else if (val == 'unstar_all') {
                        _unstarAll(allStarred);
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'select',
                        child: Row(
                          children: [
                            Icon(Icons.checklist_rounded, size: 20),
                            SizedBox(width: 12),
                            Text('Select'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'unstar_all',
                        child: Row(
                          children: [
                            Icon(Icons.star_outline_rounded, size: 20),
                            SizedBox(width: 12),
                            Text('Unstar All'),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ],
          ),
          body: _buildBody(
            context,
            snapshot: snapshot,
            messages: filtered,
            isSearching: _isSearching && query.isNotEmpty,
            query: query,
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context, {
    required AsyncSnapshot<List<ChatMessageModel>> snapshot,
    required List<ChatMessageModel> messages,
    required bool isSearching,
    required String query,
  }) {
    if (snapshot.connectionState == ConnectionState.waiting &&
        !snapshot.hasData) {
      return const Center(child: FuturisticLoadingIndicator());
    }

    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                'Failed to load starred messages',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                '${snapshot.error}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (messages.isEmpty) {
      if (isSearching) {
        return Center(
          child: EmptyStateIllustration(
            type: EmptyStateType.noSearchResults,
            title: 'No Matching Messages',
            description: 'No starred messages found matching "$query".',
          ),
        );
      }
      return const Center(
        child: EmptyStateIllustration(
          type: EmptyStateType.custom,
          icon: Icons.star_outline_rounded,
          title: 'No starred messages',
          description: 'Messages you star will appear here',
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: messages.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final message = messages[index];
        final isSelected = _selectedMessageIds.contains(message.id);

        return _StarredMessageCard(
          key: ValueKey(message.id),
          message: message,
          isSelected: isSelected,
          isMultiSelectMode: _isMultiSelectMode,
          onTap: () {
            if (_isMultiSelectMode) {
              _toggleMessageSelection(message.id);
            } else {
              HapticFeedback.selectionClick();
              context.pushNamed(
                'chatConversationScreen',
                pathParameters: {'chatId': message.chatId},
              );
            }
          },
          onLongPress: _toggleMultiSelectMode,
          onUnstar: () async {
            HapticFeedback.lightImpact();
            await _messageRepo.toggleStarMessage(message.id, false);
            if (context.mounted) {
              AppSnackbar.info(title: 'Message Unstarred');
            }
          },
        );
      },
    );
  }
}

// ============================================================
// STARRED MESSAGE CARD
// ============================================================

class _StarredMessageCard extends StatelessWidget {
  final ChatMessageModel message;
  final bool isSelected;
  final bool isMultiSelectMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onUnstar;

  const _StarredMessageCard({
    super.key,
    required this.message,
    this.isSelected = false,
    this.isMultiSelectMode = false,
    required this.onTap,
    required this.onLongPress,
    required this.onUnstar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final chatName = message.metadata['chat_name']?.toString() ?? 'Chat';
    final chatAvatar = message.metadata['chat_avatar']?.toString();
    final senderName = message.isMine ? 'You' : (message.senderName ?? 'User');
    final formattedTime = ChatDateUtils.formatDateTime(message.sentAt);

    return Material(
      color: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.3)
          : colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.25),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── HEADER: Chat Info, Sender, Time & Star/Actions ──
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (isMultiSelectMode) ...[
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                  ],
                  UserAvatar(imageUrl: chatAvatar, name: chatName, size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chatName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Text(
                              senderName,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.primary,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              ' • $formattedTime',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Star Button
                  if (!isMultiSelectMode) ...[
                    IconButton(
                      icon: const Icon(
                        Icons.star_rounded,
                        color: Colors.amber,
                        size: 22,
                      ),
                      tooltip: 'Unstar Message',
                      onPressed: onUnstar,
                      visualDensity: VisualDensity.compact,
                      splashRadius: 20,
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_horiz_rounded,
                        size: 20,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      onSelected: (val) async {
                        if (val == 'unstar') {
                          onUnstar();
                        } else if (val == 'forward') {
                          final chatIds = await showChatPicker(
                            context,
                            title: 'Forward to...',
                            multiSelect: true,
                          );
                          if (chatIds != null && chatIds.isNotEmpty) {
                            final repo = ChatMessageRepository();
                            for (var chatId in chatIds) {
                              await repo.forwardMessage(
                                messageId: message.id,
                                toChatId: chatId,
                              );
                            }
                            if (context.mounted) {
                              AppSnackbar.success('Forwarded successfully');
                            }
                          }
                        } else if (val == 'copy') {
                          if (message.textContent != null &&
                              message.textContent!.isNotEmpty) {
                            Clipboard.setData(
                              ClipboardData(text: message.textContent!),
                            );
                            AppSnackbar.info(title: 'Copied to clipboard');
                          }
                        }
                      },
                      itemBuilder: (ctx) => [
                        const PopupMenuItem(
                          value: 'unstar',
                          child: Row(
                            children: [
                              Icon(Icons.star_outline_rounded, size: 18),
                              SizedBox(width: 8),
                              Text('Unstar'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'forward',
                          child: Row(
                            children: [
                              Icon(Icons.forward_rounded, size: 18),
                              SizedBox(width: 8),
                              Text('Forward'),
                            ],
                          ),
                        ),
                        if (message.textContent != null &&
                            message.textContent!.isNotEmpty)
                          const PopupMenuItem(
                            value: 'copy',
                            child: Row(
                              children: [
                                Icon(Icons.copy_rounded, size: 18),
                                SizedBox(width: 8),
                                Text('Copy Text'),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 10),

              // ── CONTENT PREVIEW ──
              _buildMessageContent(context, colorScheme),

              const SizedBox(height: 6),

              // ── FOOTER: Open in chat hint ──
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Open in chat',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 14,
                      color: colorScheme.primary,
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

  Widget _buildMessageContent(BuildContext context, ColorScheme colorScheme) {
    final theme = Theme.of(context);

    // Text Message
    if (message.textContent != null && message.textContent!.isNotEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          message.textContent!,
          maxLines: 5,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurface,
            height: 1.35,
          ),
        ),
      );
    }

    // Media / Attachments
    if (message.attachments.isNotEmpty) {
      final firstAtt = message.attachments.first;
      final fileName =
          firstAtt.fileName ?? '${firstAtt.type.name.toUpperCase()} Attachment';
      final fileSizeText = (firstAtt.fileSize != null && firstAtt.fileSize! > 0)
          ? (firstAtt.fileSize! < 1024
                ? '${firstAtt.fileSize} B'
                : (firstAtt.fileSize! < 1024 * 1024
                      ? '${(firstAtt.fileSize! / 1024).toStringAsFixed(1)} KB'
                      : '${(firstAtt.fileSize! / (1024 * 1024)).toStringAsFixed(1)} MB'))
          : '';

      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              firstAtt.type == AttachmentType.image
                  ? Icons.photo_library_rounded
                  : (firstAtt.type == AttachmentType.video
                        ? Icons.videocam_rounded
                        : (firstAtt.type == AttachmentType.audio ||
                                  firstAtt.type == AttachmentType.voice
                              ? Icons.audiotrack_rounded
                              : Icons.insert_drive_file_rounded)),
              color: colorScheme.primary,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  if (fileSizeText.isNotEmpty)
                    Text(
                      fileSizeText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Shared content (Task, Poll, etc.)
    if (message.sharedContentType != null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.primary.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(
              message.sharedContentType == SharedContentType.chatTask
                  ? Icons.task_alt_rounded
                  : (message.sharedContentType == SharedContentType.chatPoll
                        ? Icons.poll_rounded
                        : Icons.share_rounded),
              color: colorScheme.primary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message.metadata['title']?.toString() ??
                    message.metadata['question']?.toString() ??
                    message.previewText,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Text(
      message.previewText,
      style: theme.textTheme.bodyMedium?.copyWith(
        fontStyle: FontStyle.italic,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }
}
