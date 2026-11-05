import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_repository.dart';

class MessageReactionsBottomSheet extends StatefulWidget {
  final MessageReactions reactions;
  final String messageId;

  const MessageReactionsBottomSheet({
    super.key,
    required this.reactions,
    required this.messageId,
  });

  static Future<void> show(
    BuildContext context, {
    required MessageReactions reactions,
    required String messageId,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => MessageReactionsBottomSheet(
        reactions: reactions,
        messageId: messageId,
      ),
    );
  }

  @override
  State<MessageReactionsBottomSheet> createState() =>
      _MessageReactionsBottomSheetState();
}

class _MessageReactionsBottomSheetState
    extends State<MessageReactionsBottomSheet>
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
    final colorScheme = theme.colorScheme;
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
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Reactions',
                    subtitle:
                        '$totalCount ${totalCount == 1 ? 'reaction' : 'reactions'} recorded',
                    icon: Icons.add_reaction_outlined,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Tab Bar
                  TabBar(
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    indicatorColor: colorScheme.primary,
                    labelColor: colorScheme.primary,
                    unselectedLabelColor: colorScheme.onSurfaceVariant,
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

                  // Tab Bar View
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: _tabs.map((tab) {
                        final list = tabUsers[tab] ?? [];
                        if (list.isEmpty) {
                          return Center(
                            child: Text(
                              'No reactions',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          );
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
                            color: colorScheme.outlineVariant,
                          ),
                          itemBuilder: (context, index) {
                            final userId = list[index].key;
                            final emoji = list[index].value;
                            final isCurrentUser = userId == currentUserId;

                            return FutureBuilder<UserProfile?>(
                              future: ProfileRepository().getProfileById(
                                userId,
                              ),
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
                                    backgroundColor:
                                        colorScheme.primaryContainer,
                                    backgroundImage:
                                        avatarUrl != null &&
                                            avatarUrl.isNotEmpty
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
                                      color:
                                          colorScheme.surfaceContainerHighest,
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
