import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../providers/chat_provider.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import '../widgets/common/user_avatar_cached.dart';

class ChatPickerBottomSheet extends StatefulWidget {
  final String title;
  final bool multiSelect;
  final String? messageToForward;

  const ChatPickerBottomSheet({
    super.key,
    this.title = 'Send to...',
    this.multiSelect = false,
    this.messageToForward,
  });

  @override
  State<ChatPickerBottomSheet> createState() => _ChatPickerBottomSheetState();
}

typedef ChatPickerSheet = ChatPickerBottomSheet;

class _ChatPickerBottomSheetState extends State<ChatPickerBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _selectedChatIds = {};
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<ChatProvider>();
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null && (!provider.initialized || provider.chats.isEmpty)) {
        provider.initialize(userId: uid);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final provider = context.watch<ChatProvider>();
    final chats = provider.chats.where((c) {
      if (_searchQuery.isEmpty) return true;
      return c.displayName.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.45,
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
                    title: widget.title,
                    subtitle: widget.multiSelect
                        ? (_selectedChatIds.isEmpty
                              ? 'Select chats to send'
                              : '${_selectedChatIds.length} chats selected')
                        : 'Choose a conversation',
                    icon: Icons.send_rounded,
                    trailing:
                        (widget.multiSelect && _selectedChatIds.isNotEmpty)
                        ? Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilledButton(
                              onPressed: () => Navigator.pop(
                                context,
                                _selectedChatIds.toList(),
                              ),
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text('Send (${_selectedChatIds.length})'),
                            ),
                          )
                        : null,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Search Field
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: CustomTextField(
                      controller: _searchController,
                      hint: 'Search chats...',
                      prefixIcon: Icons.search_rounded,
                      suffixIcon: _searchController.text.isNotEmpty
                          ? Icons.clear
                          : null,
                      onSuffixIconTap: _searchController.text.isNotEmpty
                          ? () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            }
                          : null,
                      onChanged: (val) => setState(() => _searchQuery = val),
                    ),
                  ),

                  // Chat List
                  Expanded(
                    child: provider.isLoading && chats.isEmpty
                        ? const Center(child: FuturisticLoadingIndicator())
                        : chats.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 48,
                                    color: colorScheme.outline.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    _searchQuery.isEmpty
                                        ? 'No chats found'
                                        : 'No results for "$_searchQuery"',
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                            itemCount: chats.length,
                            itemBuilder: (context, index) {
                              final chat = chats[index];
                              final isSelected = _selectedChatIds.contains(
                                chat.id,
                              );

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Material(
                                  color: isSelected
                                      ? colorScheme.primaryContainer.withValues(
                                          alpha: 0.35,
                                        )
                                      : colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(14),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      if (widget.multiSelect) {
                                        setState(() {
                                          if (isSelected) {
                                            _selectedChatIds.remove(chat.id);
                                          } else {
                                            _selectedChatIds.add(chat.id);
                                          }
                                        });
                                      } else {
                                        Navigator.pop(context, [chat.id]);
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          UserAvatarCached(
                                            imageUrl: chat.avatar,
                                            name: chat.displayName,
                                            size: 44,
                                            isGroup: !chat.isOneOnOne,
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  chat.displayName,
                                                  style: theme
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  chat.type == ChatType.oneOnOne
                                                      ? 'Personal Chat'
                                                      : 'Group / Community',
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (widget.multiSelect)
                                            Container(
                                              width: 24,
                                              height: 24,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: isSelected
                                                    ? colorScheme.primary
                                                    : Colors.transparent,
                                                border: isSelected
                                                    ? null
                                                    : Border.all(
                                                        color:
                                                            colorScheme.outline,
                                                        width: 2,
                                                      ),
                                              ),
                                              child: isSelected
                                                  ? Icon(
                                                      Icons.check_rounded,
                                                      size: 16,
                                                      color:
                                                          colorScheme.onPrimary,
                                                    )
                                                  : null,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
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

/// Helper to show the chat picker
Future<List<String>?> showChatPicker(
  BuildContext context, {
  String title = 'Send to...',
  bool multiSelect = false,
  String? messageToForward,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => ChatPickerBottomSheet(
      title: title,
      multiSelect: multiSelect,
      messageToForward: messageToForward,
    ),
  );
}
