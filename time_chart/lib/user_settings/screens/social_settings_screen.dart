// lib/features/social/create_post_screens/social_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/settings_model.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_widgets.dart';
import '../bottom_sheets/muted_accounts_bottom_sheet.dart';
import '../bottom_sheets/muted_words_bottom_sheet.dart';

class SocialSettingsScreen extends StatelessWidget {
  const SocialSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('Social Settings'), centerTitle: true),
        body: Consumer<SettingsProvider>(
          builder: (context, provider, child) {
            final social = provider.social;

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                SettingsSectionHeader(
                  title: 'Visibility & Profile',
                  subtitle: 'Manage Visibility & Profile',
                  icon: Icons.public_outlined,
                ),
                SettingsCard(
                  children: [
                    SettingsDropdownTile<ProfileVisibility>(
                      icon: Icons.visibility_outlined,
                      title: 'Default Post Visibility',
                      value: social.defaultPostVisibility,
                      items: const [
                        DropdownMenuItem(
                          value: ProfileVisibility.public,
                          child: Text('Public'),
                        ),
                        DropdownMenuItem(
                          value: ProfileVisibility.friendsOnly,
                          child: Text('Friends Only'),
                        ),
                        DropdownMenuItem(
                          value: ProfileVisibility.private,
                          child: Text('Private'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          provider.updateSocialSettings(
                            social.copyWith(defaultPostVisibility: value),
                          );
                        }
                      },
                    ),
                    SettingsSwitchTile(
                      icon: Icons.emoji_events_outlined,
                      title: 'Auto-share Achievements',
                      value: social.autoShareAchievements,
                      onChanged: (value) => provider.updateSocialSettings(
                        social.copyWith(autoShareAchievements: value),
                      ),
                    ),
                    SettingsSwitchTile(
                      icon: Icons.history_outlined,
                      title: 'Show Activity on Profile',
                      value: social.showActivityOnProfile,
                      onChanged: (value) => provider.updateSocialSettings(
                        social.copyWith(showActivityOnProfile: value),
                      ),
                    ),
                  ],
                ),

                SettingsSectionHeader(
                  title: 'Feed Preferences',
                  subtitle: 'Manage Feed Preferences',
                  icon: Icons.dynamic_feed_outlined,
                ),
                SettingsCard(
                  children: [
                    SettingsDropdownTile<FeedShowFrom>(
                      icon: Icons.filter_alt_outlined,
                      title: 'Show Feed From',
                      value: social.feedPreferences.showFrom,
                      items: const [
                        DropdownMenuItem(
                          value: FeedShowFrom.all,
                          child: Text('Everyone'),
                        ),
                        DropdownMenuItem(
                          value: FeedShowFrom.following,
                          child: Text('Following'),
                        ),
                        DropdownMenuItem(
                          value: FeedShowFrom.friends,
                          child: Text('Friends Only'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          provider.updateSocialSettings(
                            social.copyWith(
                              feedPreferences: social.feedPreferences.copyWith(
                                showFrom: value,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    SettingsDropdownTile<FeedSortBy>(
                      icon: Icons.sort_outlined,
                      title: 'Sort Feed By',
                      value: social.feedPreferences.sortBy,
                      items: const [
                        DropdownMenuItem(
                          value: FeedSortBy.recent,
                          child: Text('Most Recent'),
                        ),
                        DropdownMenuItem(
                          value: FeedSortBy.popular,
                          child: Text('Most Popular'),
                        ),
                        DropdownMenuItem(
                          value: FeedSortBy.relevant,
                          child: Text('Most Relevant'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          provider.updateSocialSettings(
                            social.copyWith(
                              feedPreferences: social.feedPreferences.copyWith(
                                sortBy: value,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    SettingsSwitchTile(
                      icon: Icons.article_outlined,
                      title: 'Show Posts',
                      value: social.feedPreferences.contentTypes.contains(
                        'posts',
                      ),
                      onChanged: (value) {
                        final types = List<String>.from(
                          social.feedPreferences.contentTypes,
                        );
                        if (value && !types.contains('posts')) {
                          types.add('posts');
                        }
                        if (!value) types.remove('posts');
                        provider.updateSocialSettings(
                          social.copyWith(
                            feedPreferences: social.feedPreferences.copyWith(
                              contentTypes: types,
                            ),
                          ),
                        );
                      },
                    ),
                    SettingsSwitchTile(
                      icon: Icons.emoji_events_outlined,
                      title: 'Show Achievements',
                      value: social.feedPreferences.contentTypes.contains(
                        'achievements',
                      ),
                      onChanged: (value) {
                        final types = List<String>.from(
                          social.feedPreferences.contentTypes,
                        );
                        if (value && !types.contains('achievements')) {
                          types.add('achievements');
                        }
                        if (!value) types.remove('achievements');
                        provider.updateSocialSettings(
                          social.copyWith(
                            feedPreferences: social.feedPreferences.copyWith(
                              contentTypes: types,
                            ),
                          ),
                        );
                      },
                    ),
                    SettingsSwitchTile(
                      icon: Icons.flag_outlined,
                      title: 'Show Goals',
                      value: social.feedPreferences.contentTypes.contains(
                        'goals',
                      ),
                      onChanged: (value) {
                        final types = List<String>.from(
                          social.feedPreferences.contentTypes,
                        );
                        if (value && !types.contains('goals')) {
                          types.add('goals');
                        }
                        if (!value) types.remove('goals');
                        provider.updateSocialSettings(
                          social.copyWith(
                            feedPreferences: social.feedPreferences.copyWith(
                              contentTypes: types,
                            ),
                          ),
                        );
                      },
                    ),
                    SettingsSwitchTile(
                      icon: Icons.format_list_bulleted_outlined,
                      title: 'Show Bucket Lists',
                      value: social.feedPreferences.contentTypes.contains(
                        'buckets',
                      ),
                      onChanged: (value) {
                        final types = List<String>.from(
                          social.feedPreferences.contentTypes,
                        );
                        if (value && !types.contains('buckets')) {
                          types.add('buckets');
                        }
                        if (!value) types.remove('buckets');
                        provider.updateSocialSettings(
                          social.copyWith(
                            feedPreferences: social.feedPreferences.copyWith(
                              contentTypes: types,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),

                SettingsSectionHeader(
                  title: 'Muted Content',
                  subtitle: 'Manage Muted Content',
                  icon: Icons.volume_off_outlined,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.do_not_disturb_alt_outlined,
                      title: 'Muted Words',
                      subtitle: '${social.mutedWords.length} words muted',
                      onTap: () => MutedWordsBottomSheet.show(context),
                    ),
                    SettingsTile(
                      icon: Icons.person_off_outlined,
                      title: 'Muted Accounts',
                      subtitle: '${social.mutedAccounts.length} accounts muted',
                      onTap: () => MutedAccountsBottomSheet.show(context),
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
}
