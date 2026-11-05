import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../widgets/settings_widgets.dart';

class ModulesSettingsScreen extends StatefulWidget {
  const ModulesSettingsScreen({super.key});

  @override
  State<ModulesSettingsScreen> createState() => _ModulesSettingsScreenState();
}

class _ModulesSettingsScreenState extends State<ModulesSettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('App Modules'), centerTitle: true),
        body: Consumer<SettingsProvider>(
          builder: (context, provider, child) {
            final tasks = provider.tasks;
            final goals = provider.goals;

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                // 1. Day Task
                _buildSectionHeader('Day Task', Icons.today_rounded, theme),
                SettingsCard(
                  children: [
                    SettingsSwitchTile(
                      icon: Icons.notifications_active_rounded,
                      title: '10 Min Reminder',
                      subtitle: 'Notify me 10 minutes before tasks',
                      value: tasks.dayTaskReminder10Min,
                      onChanged: (val) => provider.updateTasks(
                        tasks.copyWith(dayTaskReminder10Min: val),
                      ),
                    ),
                    SettingsSwitchTile(
                      icon: Icons.insights_rounded,
                      title: 'Daily Feedback Insights',
                      subtitle: 'AI analysis on daily performance',
                      value: tasks.dayTaskFeedbackInsights,
                      onChanged: (val) => provider.updateTasks(
                        tasks.copyWith(dayTaskFeedbackInsights: val),
                      ),
                    ),
                  ],
                ),

                // 2. Weekly Task
                _buildSectionHeader(
                  'Weekly Task',
                  Icons.calendar_view_week_rounded,
                  theme,
                ),
                SettingsCard(
                  children: [
                    SettingsSwitchTile(
                      icon: Icons.notifications_active_rounded,
                      title: '10 Min Reminder',
                      subtitle: 'Notify me 10 minutes before tasks',
                      value: tasks.weeklyTaskReminder10Min,
                      onChanged: (val) => provider.updateTasks(
                        tasks.copyWith(weeklyTaskReminder10Min: val),
                      ),
                    ),
                    SettingsSwitchTile(
                      icon: Icons.insights_rounded,
                      title: 'Weekly Feedback Insights',
                      subtitle: 'AI analysis on weekly performance',
                      value: tasks.weeklyTaskFeedbackInsights,
                      onChanged: (val) => provider.updateTasks(
                        tasks.copyWith(weeklyTaskFeedbackInsights: val),
                      ),
                    ),
                  ],
                ),

                // 3. Long Goal
                _buildSectionHeader('Long Goal', Icons.flag_rounded, theme),
                SettingsCard(
                  children: [
                    SettingsSwitchTile(
                      icon: Icons.notifications_active_rounded,
                      title: '10 Min Reminder',
                      subtitle: 'Notify me 10 minutes before goals',
                      value: goals.longGoalReminder10Min,
                      onChanged: (val) => provider.updateGoals(
                        goals.copyWith(longGoalReminder10Min: val),
                      ),
                    ),
                    SettingsSwitchTile(
                      icon: Icons.insights_rounded,
                      title: 'Goal Feedback Insights',
                      subtitle: 'AI analysis on goal progress',
                      value: goals.longGoalFeedbackInsights,
                      onChanged: (val) => provider.updateGoals(
                        goals.copyWith(longGoalFeedbackInsights: val),
                      ),
                    ),
                  ],
                ),

                // 4. Bucket List
                _buildSectionHeader(
                  'Bucket List',
                  Icons.shopping_bag_rounded,
                  theme,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.public_rounded,
                      title: 'Inspiration Feed',
                      onTap: () {},
                    ),
                  ],
                ),

                // 5. Diary
                _buildSectionHeader('Diary', Icons.book_rounded, theme),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.edit_note_rounded,
                      title: 'Daily Prompt Settings',
                      onTap: () {},
                    ),
                  ],
                ),

                // 6. Dashboard
                _buildSectionHeader(
                  'Dashboard',
                  Icons.dashboard_rounded,
                  theme,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.pie_chart_rounded,
                      title: 'Analytics Preferences',
                      onTap: () {},
                    ),
                  ],
                ),

                // 7. Competitions
                _buildSectionHeader(
                  'Competitions',
                  Icons.emoji_events_rounded,
                  theme,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.group_add_rounded,
                      title: 'Matchmaking Settings',
                      onTap: () {},
                    ),
                  ],
                ),

                // 8. Leaderboard
                _buildSectionHeader(
                  'Leaderboard',
                  Icons.leaderboard_rounded,
                  theme,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.public_rounded,
                      title: 'Global Visibility',
                      onTap: () {},
                    ),
                  ],
                ),

                // 9. Mentorship
                _buildSectionHeader(
                  'Mentorship',
                  Icons.handshake_rounded,
                  theme,
                ),
                SettingsCard(
                  children: [
                    SettingsTile(
                      icon: Icons.star_rounded,
                      title: 'Mentor Preferences',
                      onTap: () {},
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

  Widget _buildSectionHeader(String title, IconData icon, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 8, top: 16),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
