// lib/features/settings/screen/chat_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/settings_model.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_widgets.dart';
import '../bottom_sheets/community_picker_bottom_sheet.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

class ChatSettingsScreen extends StatelessWidget {
  const ChatSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Theme.of(context);

    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('Chat Settings'), centerTitle: true),
        body: Consumer<SettingsProvider>(
          builder: (context, provider, child) {
            final chat = provider.chat;

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                // Privacy
                SettingsSectionHeader(
                  title: 'Chat Privacy',
                  subtitle: 'Manage Chat Privacy',
                  icon: Icons.lock_outline,
                ),
                SettingsCard(
                  children: [
                    SettingsSwitchTile(
                      icon: Icons.done_all_outlined,
                      title: 'Read receipts',
                      subtitle: 'Show when you have read messages',
                      value: provider.privacy.showReadReceipts,
                      onChanged: (value) => provider.updatePrivacy(
                        provider.privacy.copyWith(showReadReceipts: value),
                      ),
                    ),
                    SettingsSwitchTile(
                      icon: Icons.online_prediction_outlined,
                      title: 'Last seen & online',
                      subtitle: 'Show your current activity status',
                      value: provider.privacy.showLastSeen,
                      onChanged: (value) => provider.updatePrivacy(
                        provider.privacy.copyWith(
                          showLastSeen: value,
                          showOnlineStatus: value,
                        ),
                      ),
                    ),
                    SettingsSwitchTile(
                      icon: Icons.text_fields_outlined,
                      title: 'Typing indicator',
                      subtitle: 'Show when you are typing',
                      value: provider.privacy.showTypingIndicator,
                      onChanged: (value) => provider.updatePrivacy(
                        provider.privacy.copyWith(showTypingIndicator: value),
                      ),
                    ),
                  ],
                ),

                SettingsSectionHeader(
                  title: 'Profile Availability',
                  subtitle: 'Manage Profile Availability',
                  icon: Icons.account_circle_outlined,
                ),
                SettingsCard(
                  children: [
                    SettingsSwitchTile(
                      icon: Icons.chat_bubble_outline,
                      title: 'Open to Chat',
                      subtitle: 'Allow others to start new chats with you',
                      value: (provider.chat.openToChat),
                      onChanged: (value) async {
                        final success = await provider.updateChat(
                          provider.chat.copyWith(openToChat: value),
                        );
                        if (success) {
                          AppSnackbar.success(
                            value
                                ? 'Direct chats enabled: Users can message you'
                                : 'Direct chats disabled: Users cannot message you',
                          );
                        }
                      },
                    ),
                  ],
                ),

                SettingsSectionHeader(
                  title: 'Community Promotion',
                  subtitle: 'Manage Community Promotion',
                  icon: Icons.campaign_outlined,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.star_outline,
                      title: 'Promoted Community',
                      subtitle: provider.social.promotedCommunityId != null
                          ? 'Community ID: ${provider.social.promotedCommunityId}'
                          : 'Select a community to feature on your profile',
                      onTap: () {
                        CommunityPicker.show(
                          context,
                          initialValue: provider.social.promotedCommunityId,
                          onSelected: (communityId) {
                            provider.updateSocialSettings(
                              provider.social.copyWith(
                                promotedCommunityId: communityId,
                              ),
                            );
                          },
                        );
                      },
                    ),
                    if (provider.social.createdCommunityId != null)
                      SettingsTile(
                        icon: Icons.create_new_folder_outlined,
                        title: 'Your Community',
                        subtitle: 'Manage the community you created',
                        onTap: () {
                          context.pushNamed(
                            'communityPreviewScreen',
                            pathParameters: {
                              'communityId':
                                  provider.social.createdCommunityId!,
                            },
                          );
                        },
                      ),
                  ],
                ),

                // Swipe Actions
                SettingsSectionHeader(
                  title: 'Swipe Actions',
                  subtitle: 'Manage Swipe Actions',
                  icon: Icons.swipe,
                ),
                SettingsCard(
                  children: [
                    SettingsDropdownTile<SwipeAction>(
                      icon: Icons.swipe_left,
                      title: 'Swipe left',
                      value: chat.swipeActions.left,
                      items: const [
                        DropdownMenuItem(
                          value: SwipeAction.reply,
                          child: Text('Reply'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.archive,
                          child: Text('Archive'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.delete,
                          child: Text('Delete'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.pin,
                          child: Text('Pin'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.mute,
                          child: Text('Mute'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          provider.updateChat(
                            chat.copyWith(
                              swipeActions: chat.swipeActions.copyWith(
                                left: value,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    SettingsDropdownTile<SwipeAction>(
                      icon: Icons.swipe_right,
                      title: 'Swipe right',
                      value: chat.swipeActions.right,
                      items: const [
                        DropdownMenuItem(
                          value: SwipeAction.reply,
                          child: Text('Reply'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.archive,
                          child: Text('Archive'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.delete,
                          child: Text('Delete'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.pin,
                          child: Text('Pin'),
                        ),
                        DropdownMenuItem(
                          value: SwipeAction.mute,
                          child: Text('Mute'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          provider.updateChat(
                            chat.copyWith(
                              swipeActions: chat.swipeActions.copyWith(
                                right: value,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),

                // Advanced
                SettingsSectionHeader(
                  title: 'Advanced',
                  subtitle: 'Manage Advanced',
                  icon: Icons.settings_applications_outlined,
                ),
                SettingsCard(
                  children: [
                    SettingsSliderTile(
                      icon: Icons.timer_off_outlined,
                      title: 'Default disappearing messages',
                      subtitle: 'Auto-delete messages after',
                      value: (chat.defaultDisappearing ?? 0).toDouble(),
                      min: 0,
                      max: 90,
                      divisions: 6,
                      valueLabel:
                          chat.defaultDisappearing == null ||
                              chat.defaultDisappearing == 0
                          ? 'Off'
                          : '${chat.defaultDisappearing} days',
                      onChanged: (value) {
                        provider.updateChat(
                          chat.copyWith(
                            defaultDisappearing: value == 0
                                ? null
                                : value.toInt(),
                          ),
                        );
                      },
                    ),
                  ],
                ),

                // Storage
                SettingsSectionHeader(
                  title: 'Storage',
                  subtitle: 'Manage Storage',
                  icon: Icons.storage_outlined,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.cleaning_services_outlined,
                      title: 'Clear chat cache',
                      subtitle: 'Free up storage space',
                      showChevron: false,
                      onTap: () => _showClearCacheDialog(context),
                    ),
                    SettingsTile(
                      icon: Icons.delete_outline,
                      title: 'Delete all chats',
                      subtitle: 'Permanently delete all messages',
                      iconColor: Theme.of(context).colorScheme.error,
                      isDestructive: true,
                      showChevron: false,
                      onTap: () => _showDeleteAllChatsDialog(context),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showClearCacheDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Clear Cache?'),
        content: const Text(
          'This will delete temporary files and free up storage space. Your messages will not be affected.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(dialogCtx)) Navigator.pop(dialogCtx);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (Navigator.canPop(dialogCtx)) Navigator.pop(dialogCtx);
              PaintingBinding.instance.imageCache.clear();
              PaintingBinding.instance.imageCache.clearLiveImages();
              AppSnackbar.success('Cache cleared');
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  void _showDeleteAllChatsDialog(BuildContext context) {
    final parentContext = context;
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning, color: colorScheme.error),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Delete All Chats?',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: const Text(
          'This will permanently delete all your chats and cannot be undone. Are you sure?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(dialogCtx)) Navigator.pop(dialogCtx);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (Navigator.canPop(dialogCtx)) Navigator.pop(dialogCtx);
              await _executeDeleteAllChats(parentContext);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
  }

  Future<void> _executeDeleteAllChats(BuildContext context) async {
    final chatProvider = context.read<ChatProvider>();
    final chatsToDelete = {
      for (final chat in [...chatProvider.chats, ...chatProvider.archivedChats])
        chat.id: chat,
    }.values.toList();

    if (chatsToDelete.isEmpty) {
      AppSnackbar.info(
        title: 'No Conversations',
        message: 'There are no active or archived chats to delete.',
      );
      return;
    }

    AppSnackbar.loading(title: 'Deleting conversations...');
    int deleted = 0;
    int failed = 0;

    for (final chat in chatsToDelete) {
      try {
        await chatProvider.dissolveOrDeleteChat(chat.id);
        deleted++;
      } catch (_) {
        failed++;
      }
    }

    AppSnackbar.hideLoading();
    if (failed == 0) {
      AppSnackbar.success(
        'All conversations deleted ($deleted removed)',
      );
    } else {
      AppSnackbar.warning(
        'Deleted $deleted conversation(s)',
        description: '$failed conversation(s) could not be removed.',
      );
    }
  }
}
