import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import '../../providers/chat_provider.dart';
import 'package:agri_next/features/chats/model/chat_model.dart';
import '../common/user_avatar_cached.dart';

class ChatPickerSheet extends StatefulWidget {
  final String title;
  final bool multiSelect;
  final String? messageToForward;

  const ChatPickerSheet({
    super.key,
    this.title = 'Send to...',
    this.multiSelect = false,
    this.messageToForward,
  });

  @override
  State<ChatPickerSheet> createState() => _ChatPickerSheetState();
}

class _ChatPickerSheetState extends State<ChatPickerSheet> {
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
    final isDark = theme.brightness == Brightness.dark;
    final provider = context.watch<ChatProvider>();
    final chats = provider.chats.where((c) {
      if (_searchQuery.isEmpty) return true;
      return c.displayName.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    const accentGreen = Color(0xFF00A884);

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Scaffold(
            backgroundColor: isDark ? Colors.black : theme.scaffoldBackgroundColor,
            resizeToAvoidBottomInset: true,
            bottomNavigationBar: widget.multiSelect
                ? SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: FilledButton(
                        onPressed: _selectedChatIds.isEmpty
                            ? null
                            : () => Navigator.pop(
                                context,
                                _selectedChatIds.toList(),
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: accentGreen,
                          disabledBackgroundColor: accentGreen.withValues(alpha: 0.3),
                          minimumSize: const Size(double.infinity, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 4,
                        ),
                        child: Text(
                          _selectedChatIds.isEmpty
                              ? 'Select chats to send'
                              : 'Send to ${_selectedChatIds.length} chats',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
            body: SafeArea(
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

                  // Pinned Header AppBar matching chat_poll_bubble
                  SliverAppBar(
                    title: Text(
                      widget.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    centerTitle: true,
                    pinned: true,
                    automaticallyImplyLeading: false,
                    actions: [
                      if (widget.multiSelect && _selectedChatIds.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 16),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: accentGreen.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: accentGreen.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                '${_selectedChatIds.length}',
                                style: const TextStyle(
                                  color: accentGreen,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),

                  // Search Field
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: Container(
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.05)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark ? Colors.white10 : Colors.black12,
                          ),
                        ),
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) =>
                              setState(() => _searchQuery = val),
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search chats...',
                            hintStyle: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Chat List
                  if (provider.isLoading && chats.isEmpty)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: FuturisticLoadingIndicator()),
                    )
                  else if (chats.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 48,
                              color: theme.colorScheme.outline
                                  .withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _searchQuery.isEmpty
                                  ? 'No chats found'
                                  : 'No results for "$_searchQuery"',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final chat = chats[index];
                            final isSelected =
                                _selectedChatIds.contains(chat.id);

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Material(
                                color: isSelected
                                    ? accentGreen.withValues(alpha: 0.12)
                                    : (isDark
                                        ? Colors.white.withValues(alpha: 0.05)
                                        : Colors.white),
                                borderRadius: BorderRadius.circular(16),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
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
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius:
                                          BorderRadius.circular(16),
                                      border: Border.all(
                                        color: isSelected
                                            ? accentGreen
                                            : (isDark
                                                ? Colors.white10
                                                : Colors.black12),
                                        width: isSelected ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        UserAvatarCached(
                                          imageUrl: chat.avatar,
                                          name: chat.displayName,
                                          size: 42,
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
                                                style: theme.textTheme.bodyLarge
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                  color: isDark
                                                      ? Colors.white
                                                      : Colors.black87,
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
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (widget.multiSelect)
                                          Checkbox(
                                            value: isSelected,
                                            activeColor: accentGreen,
                                            checkColor: Colors.white,
                                            onChanged: (val) {
                                              HapticFeedback.lightImpact();
                                              setState(() {
                                                if (val == true) {
                                                  _selectedChatIds.add(chat.id);
                                                } else {
                                                  _selectedChatIds
                                                      .remove(chat.id);
                                                }
                                              });
                                            },
                                            shape: const CircleBorder(),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                          childCount: chats.length,
                        ),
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
    builder: (context) => ChatPickerSheet(
      title: title,
      multiSelect: multiSelect,
      messageToForward: messageToForward,
    ),
  );
}
