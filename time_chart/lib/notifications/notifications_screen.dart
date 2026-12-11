// ============================================================
// FILE: lib/notifications/notifications_screen.dart
// Consistent with ChatHubScreen / AppTheme:
//   • Top surface header block (Status bar + Title + Filter Chips + Divider)
//   • Scaffold background body (#FAFAFA light / #121212 dark)
//   • Clean, seamless list items matching ChatListTile style
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:time_chart/notifications/presentation/providers/notification_provider.dart';
import 'package:time_chart/notifications/presentation/widgets/notification_item.dart';
import 'package:time_chart/notifications/presentation/models/notification_model.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  Widget build(BuildContext context) {
    return const NotificationsView();
  }
}

class NotificationsView extends StatefulWidget {
  const NotificationsView({super.key});

  @override
  State<NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<NotificationsView> {
  String _selectedFilter = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<NotificationProvider>().refresh();
      }
    });
  }

  final List<Map<String, dynamic>> _filters = [
    {'name': 'All', 'icon': Icons.notifications_rounded, 'color': Colors.blue},
    {
      'name': 'Tasks',
      'icon': Icons.checklist_rtl_rounded,
      'color': Colors.green,
    },
    {'name': 'Diary', 'icon': Icons.menu_book_rounded, 'color': Colors.amber},
    {'name': 'Chats', 'icon': Icons.chat_bubble_rounded, 'color': Colors.teal},
    {'name': 'Social', 'icon': Icons.favorite_rounded, 'color': Colors.pink},
    {
      'name': 'Battles',
      'icon': Icons.emoji_events_rounded,
      'color': Colors.deepOrange,
    },
    {
      'name': 'Mentorship',
      'icon': Icons.school_rounded,
      'color': Colors.indigo,
    },
    {
      'name': 'System & AI',
      'icon': Icons.auto_awesome_rounded,
      'color': Colors.purple,
    },
  ];

  bool _matchesFilter(String type, String filter) {
    final t = type.toLowerCase();

    if (filter == 'All') return true;

    if (filter == 'Tasks') {
      return (t.contains('task') ||
              t.contains('remind') ||
              t.contains('overdue') ||
              t.contains('goal') ||
              t.contains('milestone') ||
              t.contains('bucket')) &&
          !t.contains('diary') &&
          !t.contains('mentee');
    }

    if (filter == 'Diary') {
      return t.contains('diary');
    }

    if (filter == 'Chats') {
      return t.contains('chat') ||
          t.contains('message') ||
          t.contains('msg') ||
          t.contains('invite');
    }

    if (filter == 'Social') {
      return (t.contains('like') ||
              t.contains('comment') ||
              t.contains('reply') ||
              t.contains('follow') ||
              t.contains('reaction') ||
              t.contains('post') ||
              (t.contains('social') && !t.contains('chat'))) &&
          !t.contains('competition') &&
          !t.contains('battle');
    }

    if (filter == 'Battles') {
      return t.contains('competition') ||
          t.contains('battle') ||
          t.contains('leaderboard') ||
          t.contains('rank');
    }

    if (filter == 'Mentorship') {
      return t.contains('mentor') ||
          t.contains('mentee') ||
          t.contains('guidance');
    }

    if (filter == 'System & AI') {
      return t.contains('ai') ||
          t.contains('gpt') ||
          t.contains('token') ||
          t.contains('system') ||
          t.contains('subscription') ||
          t.contains('announcement') ||
          t.contains('alert') ||
          t.contains('maintenance') ||
          t.contains('dashboard') ||
          t.contains('expir');
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final provider = context.watch<NotificationProvider>();
    final statusBarHeight = MediaQuery.of(context).padding.top;

    final filteredNotifications = provider.notifications
        .where((notif) => _matchesFilter(notif.type, _selectedFilter))
        .toList();
    final hasUnreadInView = filteredNotifications.any((n) => !n.isRead);
    final hasNotificationsInView = filteredNotifications.isNotEmpty;
    final grouped = _getFilteredAndGroupedNotifications(provider.notifications);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: colorScheme.surface,
      ),
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- Header Block (Surface Color) ---
            Container(
              color: colorScheme.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: statusBarHeight),
                  // App Bar Row
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        if (Navigator.canPop(context))
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        Expanded(
                          child: Text(
                            'Notifications',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 20,
                              color: colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasUnreadInView)
                          IconButton(
                            onPressed: () async {
                              HapticFeedback.lightImpact();
                              if (_selectedFilter == 'All') {
                                await provider.markAllAsRead();
                                if (context.mounted) {
                                  AppSnackbar.success(
                                    'Marked as read',
                                    description:
                                        'All notifications marked as read',
                                  );
                                }
                              } else {
                                final unreadIds = filteredNotifications
                                    .where((n) => !n.isRead)
                                    .map((n) => n.id)
                                    .toList();
                                await provider.markAllAsRead(
                                  specificIds: unreadIds,
                                );
                                if (context.mounted) {
                                  AppSnackbar.success(
                                    'Marked as read',
                                    description:
                                        '$_selectedFilter notifications marked as read',
                                  );
                                }
                              }
                            },
                            tooltip: _selectedFilter == 'All'
                                ? 'Mark All as Read'
                                : 'Mark $_selectedFilter as Read',
                            icon: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.done_all_rounded,
                                size: 20,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        if (hasNotificationsInView)
                          IconButton(
                            onPressed: () => _confirmClear(
                              context,
                              provider,
                              filteredNotifications,
                            ),
                            tooltip: _selectedFilter == 'All'
                                ? 'Clear All'
                                : 'Clear $_selectedFilter',
                            icon: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: colorScheme.error.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.delete_sweep_rounded,
                                size: 20,
                                color: colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Filter Row
                  _buildFilterRow(provider.notifications, colorScheme),

                  const SizedBox(height: 8),

                  // Hairline separator
                  Container(
                    height: 0.5,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ],
              ),
            ),

            // --- Content Block (Scaffold Background) ---
            Expanded(
              child: provider.isLoading && provider.notifications.isEmpty
                  ? const Center(child: FuturisticLoadingIndicator())
                  : _buildNotificationsList(
                      grouped,
                      provider,
                      theme,
                      colorScheme,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Color _accessibleLightFilterColor(Color color) {
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness > 0.32) {
      return hsl.withLightness(0.30).toColor();
    }
    return color;
  }

  Widget _buildFilterRow(
    List<NotificationModel> allNotifications,
    ColorScheme colorScheme,
  ) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool disableAnimations = MediaQuery.disableAnimationsOf(context);
    final double scale = MediaQuery.textScalerOf(
      context,
    ).scale(1.0).clamp(1.0, 1.6);

    return SizedBox(
      height: 40 * scale,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _filters.length,
        itemBuilder: (context, index) {
          final filter = _filters[index];
          final String name = filter['name'] as String;
          final IconData icon = filter['icon'] as IconData;
          final Color rawColor = filter['color'] as Color;
          final Color filterColor = isDark
              ? rawColor
              : _accessibleLightFilterColor(rawColor);
          final Color badgeTextColor =
              ThemeData.estimateBrightnessForColor(filterColor) ==
                  Brightness.light
              ? const Color(0xFF0F172A)
              : Colors.white;
          final isSelected = _selectedFilter == name;

          final count = _getFilterCount(allNotifications, name);

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _selectedFilter = name;
                  });
                },
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? filterColor.withValues(alpha: 0.15)
                        : colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.6,
                          ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected
                          ? filterColor.withValues(alpha: 0.4)
                          : colorScheme.outlineVariant.withValues(alpha: 0.3),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 16,
                        color: isSelected
                            ? filterColor
                            : colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        name,
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? colorScheme.onSurface
                              : colorScheme.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                      if (count > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? filterColor
                                : colorScheme.onSurfaceVariant.withValues(
                                    alpha: 0.2,
                                  ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$count',
                            style: TextStyle(
                              color: isSelected
                                  ? badgeTextColor
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Map<String, List<NotificationModel>> _getFilteredAndGroupedNotifications(
    List<NotificationModel> notifications,
  ) {
    if (notifications.isEmpty) return {};

    final filtered = notifications
        .where((notif) => _matchesFilter(notif.type, _selectedFilter))
        .toList();

    return NotificationProvider.groupChronologically(filtered);
  }

  int _getFilterCount(List<NotificationModel> notifications, String filter) {
    if (filter == 'All') return notifications.length;
    return notifications
        .where((notif) => _matchesFilter(notif.type, filter))
        .length;
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme colorScheme) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      children: [
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.45,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.notifications_none_rounded,
                      size: 56,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'No notifications',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _selectedFilter == 'All'
                        ? 'You are all caught up!'
                        : 'No items in the "$_selectedFilter" category.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationsList(
    Map<String, List<NotificationModel>> grouped,
    NotificationProvider provider,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return RefreshIndicator(
      onRefresh: () => provider.refresh(),
      child: grouped.isEmpty
          ? _buildEmptyState(context, colorScheme)
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.only(
                bottom: 120 + MediaQuery.of(context).padding.bottom,
              ),
              itemCount: grouped.keys.length,
              itemBuilder: (context, index) {
                final groupTitles = grouped.keys.toList();
                final groupTitle = groupTitles[index];
                final items = grouped[groupTitle]!;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Row(
                        children: [
                          Text(
                            groupTitle.toUpperCase(),
                            style: TextStyle(
                              color: groupTitle == 'Upcoming'
                                  ? colorScheme.tertiary
                                  : colorScheme.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  (groupTitle == 'Upcoming'
                                          ? colorScheme.tertiary
                                          : colorScheme.primary)
                                      .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${items.length}',
                              style: TextStyle(
                                color: groupTitle == 'Upcoming'
                                    ? colorScheme.tertiary
                                    : colorScheme.primary,
                                fontWeight: FontWeight.w700,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...items.map(
                      (notif) => NotificationItem(
                        notification: notif,
                        onTap: () => provider.handleTap(context, notif),
                        onDelete: () => provider.deleteNotification(notif.id),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Future<void> _confirmClear(
    BuildContext context,
    NotificationProvider provider,
    List<NotificationModel> filteredNotifications,
  ) async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isAll = _selectedFilter == 'All';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isAll
              ? 'Clear All Notifications?'
              : 'Clear $_selectedFilter Notifications?',
        ),
        content: Text(
          isAll
              ? 'All notifications will be permanently deleted from your inbox.'
              : 'All ${filteredNotifications.length} notification${filteredNotifications.length == 1 ? '' : 's'} in "$_selectedFilter" will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            child: Text(isAll ? 'Clear All' : 'Clear $_selectedFilter'),
          ),
        ],
      ),
    );

    if (result == true) {
      HapticFeedback.heavyImpact();
      if (isAll) {
        await provider.clearAllNotifications();
        if (context.mounted) {
          AppSnackbar.success('Cleared', description: 'Inbox fully cleared');
        }
      } else {
        final ids = filteredNotifications.map((n) => n.id).toList();
        await provider.deleteFilteredNotifications(ids);
        if (context.mounted) {
          AppSnackbar.success(
            'Cleared',
            description: '$_selectedFilter notifications cleared',
          );
        }
      }
    }
  }
}
