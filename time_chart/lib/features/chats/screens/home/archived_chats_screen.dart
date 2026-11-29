import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../providers/chat_provider.dart';
import '../../widgets/chat_list/chat_list_tile.dart';
import '../../widgets/common/empty_state_illustration.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

class ArchivedChatsScreen extends StatefulWidget {
  const ArchivedChatsScreen({super.key});
  @override
  State<ArchivedChatsScreen> createState() => _ArchivedChatsScreenState();
}

class _ArchivedChatsScreenState extends State<ArchivedChatsScreen> {
  bool _isMultiSelectMode = false;
  final Set<String> _selectedChatIds = {};

  void _toggleMultiSelectMode() {
    HapticFeedback.mediumImpact();
    setState(() {
      _isMultiSelectMode = !_isMultiSelectMode;
      if (!_isMultiSelectMode) _selectedChatIds.clear();
    });
  }

  void _toggleChatSelection(String chatId) {
    setState(() {
      if (_selectedChatIds.contains(chatId)) {
        _selectedChatIds.remove(chatId);
        if (_selectedChatIds.isEmpty) _isMultiSelectMode = false;
      } else {
        _selectedChatIds.add(chatId);
      }
    });
  }

  Future<void> _unarchiveSelected(ChatProvider provider) async {
    final ids = List<String>.from(_selectedChatIds);
    for (final id in ids) {
      await provider.toggleArchive(id, false);
    }
    if (!mounted) return;
    setState(() {
      _selectedChatIds.clear();
      _isMultiSelectMode = false;
    });
    AppSnackbar.success(
      'Unarchived ${ids.length} ${ids.length == 1 ? 'chat' : 'chats'}',
    );
  }

  Future<void> _deleteSelected(ChatProvider provider) async {
    final ids = List<String>.from(_selectedChatIds);
    for (final id in ids) {
      await provider.deleteChat(id);
    }
    if (!mounted) return;
    setState(() {
      _selectedChatIds.clear();
      _isMultiSelectMode = false;
    });
    AppSnackbar.success(
      'Removed ${ids.length} ${ids.length == 1 ? 'chat' : 'chats'}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.read<ChatProvider>();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        title: Text(
          _isMultiSelectMode
              ? '${_selectedChatIds.length} selected'
              : 'Archived Chats',
        ),
        actions: _isMultiSelectMode
            ? [
                IconButton(
                  tooltip: 'Unarchive Selected',
                  icon: const Icon(Icons.unarchive_rounded),
                  onPressed: _selectedChatIds.isEmpty
                      ? null
                      : () => _unarchiveSelected(provider),
                ),
                IconButton(
                  tooltip: 'Delete Selected',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: theme.colorScheme.error,
                  ),
                  onPressed: _selectedChatIds.isEmpty
                      ? null
                      : () => _deleteSelected(provider),
                ),
                IconButton(
                  tooltip: 'Cancel selection',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: _toggleMultiSelectMode,
                ),
              ]
            : null,
      ),
      body: Consumer<ChatProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.archivedChats.isEmpty) {
            return const Center(child: FuturisticLoadingIndicator());
          }
          if (provider.archivedChats.isEmpty) {
            return EmptyStateIllustration(
              type: EmptyStateType.custom,
              icon: Icons.archive_outlined,
              title: 'No archived chats',
              description: 'Chats you archive will appear here',
            );
          }
          return ListView.builder(
            itemCount: provider.archivedChats.length,
            itemBuilder: (context, index) {
              final chat = provider.archivedChats[index];
              return ChatListTile(
                item: chat,
                isSelected: _selectedChatIds.contains(chat.id),
                isMultiSelectMode: _isMultiSelectMode,
                onTap: () {
                  if (_isMultiSelectMode) {
                    _toggleChatSelection(chat.id);
                  } else {
                    provider.markChatAsRead(chat.id);
                    final routeName = chat.isCommunity
                        ? 'communityChatScreen'
                        : (chat.isGroup
                              ? 'groupChatScreen'
                              : 'personalChatScreen');
                    context.pushNamed(
                      routeName,
                      pathParameters: {'chatId': chat.id},
                    );
                  }
                },
                onLongPress: () {
                  if (!_isMultiSelectMode) {
                    _toggleMultiSelectMode();
                  }
                  _toggleChatSelection(chat.id);
                },
                onArchive: () => provider.toggleArchive(chat.id, false),
                onDelete: () => provider.deleteChat(chat.id),
              );
            },
          );
        },
      ),
    );
  }
}
