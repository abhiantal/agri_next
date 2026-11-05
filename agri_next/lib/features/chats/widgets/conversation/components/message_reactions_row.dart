// ============================================================
// FILE: lib/features/chats/widgets/conversation/components/message_reactions_row.dart
// PURPOSE: WhatsApp-style single reaction pill with detailed reactions sheet
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../../user_profile/create_edit_profile/profile_models.dart';
import '../../../../../user_profile/create_edit_profile/profile_repository.dart';
import '../../../model/chat_message_model.dart';
import '../../../providers/chat_message_provider.dart';

class MessageReactionsRow extends StatelessWidget {
  final MessageReactions reactions;
  final String messageId;
  final bool isMe;

  const MessageReactionsRow({
    super.key,
    required this.reactions,
    required this.messageId,
    required this.isMe,
  });

  @override
  Widget build(BuildContext context) {
    if (reactions.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final reactionsList = reactions.userIds.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    int totalCount = 0;
    for (var entry in reactionsList) {
      totalCount += entry.value.length;
    }

    final topEmojis = reactionsList.take(3).map((e) => e.key).toList();

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        _showReactionDetailsSheet(context, reactions, messageId);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1F2C34) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.black.withValues(alpha: 0.08),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
              blurRadius: 4,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Emojis grouped together seamlessly without double boxes
            for (var emoji in topEmojis)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Text(
                  emoji,
                  style: const TextStyle(fontSize: 13, height: 1.1),
                ),
              ),
            if (totalCount > 1) ...[
              const SizedBox(width: 3),
              Text(
                '$totalCount',
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black87,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showReactionDetailsSheet(
    BuildContext context,
    MessageReactions reactions,
    String messageId,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) =>
          _ReactionDetailsSheet(reactions: reactions, messageId: messageId),
    );
  }
}

class _ReactionDetailsSheet extends StatefulWidget {
  final MessageReactions reactions;
  final String messageId;

  const _ReactionDetailsSheet({
    required this.reactions,
    required this.messageId,
  });

  @override
  State<_ReactionDetailsSheet> createState() => _ReactionDetailsSheetState();
}

class _ReactionDetailsSheetState extends State<_ReactionDetailsSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<String> _tabs;

  @override
  void initState() {
    super.initState();
    final reactionsList = widget.reactions.userIds.entries.toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));

    _tabs = ['All', ...reactionsList.map((e) => e.key)];
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    const accentGreen = Color(0xFF00A884);
    final provider = context.watch<ChatMessageProvider>();
    final currentUserId = provider.currentUserId;

    // Collect list of items per tab
    final Map<String, List<MapEntry<String, String>>> tabUsers = {'All': []};
    for (var entry in widget.reactions.userIds.entries) {
      final emoji = entry.key;
      final users = List<String>.from(entry.value);
      tabUsers[emoji] = [];
      for (var uid in users) {
        final pair = MapEntry(uid, emoji);
        tabUsers['All']!.add(pair);
        tabUsers[emoji]!.add(pair);
      }
    }

    final totalCount = tabUsers['All']?.length ?? 0;

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: isDark ? Colors.black : theme.scaffoldBackgroundColor,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Elevated Header Bar matching poll results sheet
                  Container(
                    color: theme.appBarTheme.backgroundColor ??
                        (isDark ? const Color(0xFF1E2228) : colorScheme.surface),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Drag Handle
                        Center(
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

                        // Centered Header Title & Badge
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text(
                                'Reactions',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: accentGreen.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: accentGreen.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  '$totalCount',
                                  style: const TextStyle(
                                    color: accentGreen,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Tab Bar
                        TabBar(
                          controller: _tabController,
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          indicatorColor: const Color(0xFF00A884),
                          labelColor: const Color(0xFF00A884),
                          unselectedLabelColor:
                              isDark ? Colors.white54 : Colors.black54,
                          tabs: _tabs.map((tab) {
                            if (tab == 'All') {
                              return Tab(text: 'All $totalCount');
                            }
                            final count =
                                widget.reactions.counts[tab] ??
                                (widget.reactions.userIds[tab]?.length ?? 0);
                            return Tab(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(tab, style: const TextStyle(fontSize: 16)),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$count',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: isDark ? Colors.white10 : Colors.black12,
                  ),

                  // Tab Bar View with smooth scrollController
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: _tabs.map((tab) {
                        final list = tabUsers[tab] ?? [];
                        if (list.isEmpty) {
                          return const Center(child: Text('No reactions'));
                        }

                        return ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          itemCount: list.length,
                          separatorBuilder: (_, _) => Divider(
                            height: 1,
                            indent: 56,
                            color: isDark ? Colors.white10 : Colors.black12,
                          ),
                          itemBuilder: (context, index) {
                            final userId = list[index].key;
                            final emoji = list[index].value;
                            final isCurrentUser = userId == currentUserId;

                            return FutureBuilder<UserProfile?>(
                              future: ProfileRepository().getProfileById(userId),
                              builder: (context, snapshot) {
                                if (snapshot.hasError) {
                                  return const SizedBox.shrink();
                                }
                                final profile = snapshot.data;
                                final displayName = isCurrentUser
                                    ? 'You'
                                    : (profile?.displayName.isNotEmpty == true
                                          ? profile!.displayName
                                          : (profile?.username ?? 'User'));
                                final avatarUrl = profile?.profileUrl;

                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  leading: CircleAvatar(
                                    radius: 20,
                                    backgroundColor: colorScheme.primary
                                        .withValues(alpha: 0.15),
                                    backgroundImage:
                                        avatarUrl != null && avatarUrl.isNotEmpty
                                            ? NetworkImage(avatarUrl)
                                            : null,
                                    child:
                                        avatarUrl == null || avatarUrl.isEmpty
                                            ? Text(
                                                displayName.isNotEmpty
                                                    ? displayName[0].toUpperCase()
                                                    : '?',
                                                style: TextStyle(
                                                  color: colorScheme.primary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              )
                                            : null,
                                  ),
                                  title: Text(
                                    displayName,
                                    style: TextStyle(
                                      fontWeight: isCurrentUser
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black87,
                                    ),
                                  ),
                                  subtitle: isCurrentUser
                                      ? Text(
                                          'Tap to remove reaction',
                                          style: TextStyle(
                                            color: colorScheme.primary,
                                            fontSize: 12,
                                          ),
                                        )
                                      : null,
                                  trailing: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : Colors.black.withValues(alpha: 0.05),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Text(
                                      emoji,
                                      style: const TextStyle(fontSize: 18),
                                    ),
                                  ),
                                  onTap: isCurrentUser
                                      ? () {
                                          HapticFeedback.lightImpact();
                                          Navigator.pop(context);
                                          provider.toggleReaction(
                                            widget.messageId,
                                            emoji,
                                          );
                                        }
                                      : null,
                                );
                              },
                            );
                          },
                        );
                      }).toList(),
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
