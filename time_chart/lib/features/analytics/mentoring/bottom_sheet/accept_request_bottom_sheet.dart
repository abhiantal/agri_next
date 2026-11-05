// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/accept_request_bottom_sheet.dart
// Bottom sheet for accepting a mentorship request with customization options
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

import '../../../chats/widgets/common/user_avatar_cached.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../models/mentorship_model.dart';
import '../providers/mentorship_provider.dart';
import '../widgets/mentoring_common_widgets.dart';
import '../../../../widgets/standard_bottom_sheet_header.dart';

/// Bottom sheet modal for accepting a mentorship request with customization options
class AcceptRequestBottomSheet extends StatefulWidget {
  final MentorshipConnection request;
  final String? requesterName;
  final String? requesterAvatar;
  final Future<bool> Function({
    MentorshipPermissions? customPermissions,
    List<AccessibleScreen>? customScreens,
    String? responseMessage,
  })
  onAccept;

  const AcceptRequestBottomSheet({
    super.key,
    required this.request,
    this.requesterName,
    this.requesterAvatar,
    required this.onAccept,
  });

  /// Displays the accept request bottom sheet
  static Future<bool?> show(
    BuildContext context, {
    required MentorshipConnection request,
    String? requesterName,
    String? requesterAvatar,
    required Future<bool> Function({
      MentorshipPermissions? customPermissions,
      List<AccessibleScreen>? customScreens,
      String? responseMessage,
    })
    onAccept,
  }) {
    int count = 0;
    try {
      final prov = context.read<MentorshipProvider>();
      count = prov.activeConnectionsCount;
    } catch (_) {}
    if (!EntitlementGuard.canAddMentorOrMentee(
      context: context,
      currentConnections: count,
    )) {
      return Future.value(null);
    }

    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => AcceptRequestBottomSheet(
        request: request,
        requesterName: requesterName,
        requesterAvatar: requesterAvatar,
        onAccept: onAccept,
      ),
    );
  }

  @override
  State<AcceptRequestBottomSheet> createState() =>
      _AcceptRequestBottomSheetState();
}

/// Backward compatibility alias
typedef AcceptRequestDialog = AcceptRequestBottomSheet;

class _AcceptRequestBottomSheetState extends State<AcceptRequestBottomSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late List<AccessibleScreen> _selectedScreens;
  late MentorshipPermissions _permissions;
  final TextEditingController _messageController = TextEditingController();
  bool _isLoading = false;
  bool _showCustomize = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    final ent = EntitlementGuard.getEntitlements(context);
    final reqScreens = widget.request.allowedScreens.screens;
    if (!ent.hasMentorshipDetailScreens) {
      _selectedScreens = reqScreens.where((s) => s.isOverview).toList();
      if (_selectedScreens.isEmpty) {
        _selectedScreens = [
          AccessibleScreen.dashboard,
          AccessibleScreen.today,
          AccessibleScreen.streaks,
        ];
      }
    } else {
      _selectedScreens = List.from(reqScreens);
    }
    _permissions = widget.request.permissions;
  }

  @override
  void dispose() {
    _tabController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDarkMode = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    final bgColor = colorScheme.surface;

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: bgColor,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                top: false,
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    StandardBottomSheetHeader.sliver(
                      title: 'Accept Mentorship Request',
                      subtitle: 'Configure screen access and duration permissions',
                      icon: Icons.how_to_reg_rounded,
                      showDivider: true,
                    ),

                    // Content
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Request Summary Card
                            _buildRequestSummary(
                              theme,
                              colorScheme,
                              isDarkMode,
                            ),

                            const SizedBox(height: 8),

                            // Customize Toggle
                            if (!_showCustomize)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    if (!EntitlementGuard.canCustomizeMentorshipPermissions(
                                      context: context,
                                    )) {
                                      return;
                                    }
                                    setState(() => _showCustomize = true);
                                  },
                                  icon: const Icon(Icons.tune),
                                  label: const Text(
                                    'Customize Before Accepting',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(
                                      double.infinity,
                                      48,
                                    ),
                                    side: BorderSide(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                            if (_showCustomize) ...[
                              const SizedBox(height: 8),
                              _buildCustomizeSection(
                                theme,
                                colorScheme,
                                isDarkMode,
                              ),
                            ],

                            const SizedBox(height: 20),

                            // Response Message
                            _buildResponseMessage(theme, colorScheme),

                            const SizedBox(height: 28),

                            // Action Buttons
                            _buildActionButtons(theme, colorScheme),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRequestSummary(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDarkMode,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.15),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Requester Info
            Row(
              children: [
                UserAvatarCached(
                  name: widget.requesterName ?? 'Unknown User',
                  imageUrl: widget.requesterAvatar,
                  size: 52,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.requesterName ?? 'Unknown User',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      RelationshipBadge(
                        type: widget.request.relationshipType,
                        customLabel: widget.request.relationshipLabel,
                        compact: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),
            Divider(color: colorScheme.outline.withValues(alpha: 0.2)),
            const SizedBox(height: 12),

            // Details
            _buildDetailRow(
              theme,
              colorScheme,
              icon: Icons.phone_android,
              label: 'Screens Requested',
              child: PermissionChips(
                screens: widget.request.allowedScreens.screens,
                size: PermissionChipSize.small,
              ),
            ),

            const SizedBox(height: 12),

            _buildDetailRow(
              theme,
              colorScheme,
              icon: Icons.timer_outlined,
              label: 'Duration',
              value: widget.request.duration.label,
            ),

            if (widget.request.requestMessage?.isNotEmpty ?? false) ...[
              const SizedBox(height: 12),
              _buildDetailRow(
                theme,
                colorScheme,
                icon: Icons.chat_bubble_outline,
                label: 'Message',
                value: widget.request.requestMessage!,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    ThemeData theme,
    ColorScheme colorScheme, {
    required IconData icon,
    required String label,
    String? value,
    Widget? child,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              if (value != null)
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                )
              else
                ?child,
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCustomizeSection(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDarkMode,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune, size: 18, color: colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Customize Access',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => setState(() => _showCustomize = false),
                child: const Text('Hide'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tab Bar
          Container(
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(12),
              ),
              labelColor: colorScheme.onPrimary,
              unselectedLabelColor: colorScheme.onSurfaceVariant,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              padding: const EdgeInsets.all(4),
              tabs: const [
                Tab(text: 'Screens'),
                Tab(text: 'Details'),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Tab Content — use fixed height to avoid nested scroll issues
          SizedBox(
            height: 240,
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildScreensTab(theme, colorScheme),
                _buildDetailsTab(theme, colorScheme),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScreensTab(ThemeData theme, ColorScheme colorScheme) {
    final allScreens = AccessibleScreen.values;
    final hasAll =
        _selectedScreens.length == allScreens.length &&
        allScreens.every((s) => _selectedScreens.contains(s));

    return SingleChildScrollView(
      child: Column(
        children: [
          _buildCheckboxTile(
            theme,
            colorScheme,
            title: 'All Screens',
            subtitle: 'Full access to everything',
            icon: Icons.apps,
            isChecked: hasAll,
            onChanged: (value) {
              if (value == true &&
                  !EntitlementGuard.canAccessMentorshipDetailScreen(
                    context: context,
                    screen: AccessibleScreen.activeItems,
                  )) {
                return;
              }
              setState(() {
                if (value == true) {
                  _selectedScreens = List.from(AccessibleScreen.values);
                } else {
                  _selectedScreens = [];
                }
              });
            },
          ),
          if (!hasAll) ...[
            Divider(
              height: 16,
              color: colorScheme.outline.withValues(alpha: 0.2),
            ),
            ...allScreens.map(
              (screen) {
                final isLocked = !screen.isOverview &&
                    !EntitlementGuard.getEntitlements(
                      context,
                    ).hasMentorshipDetailScreens;
                return _buildCheckboxTile(
                  theme,
                  colorScheme,
                  title: screen.label,
                  subtitle: screen.description,
                  icon: screen.icon,
                  isLocked: isLocked,
                  isChecked: _selectedScreens.contains(screen),
                  onChanged: (value) {
                    if (isLocked) {
                      EntitlementGuard.canAccessMentorshipDetailScreen(
                        context: context,
                        screen: screen,
                      );
                      return;
                    }
                    setState(() {
                      if (value == true) {
                        _selectedScreens.add(screen);
                      } else {
                        _selectedScreens.remove(screen);
                      }
                    });
                  },
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetailsTab(ThemeData theme, ColorScheme colorScheme) {
    return SingleChildScrollView(
      child: Column(
        children: [
          _buildSwitchTile(
            theme,
            colorScheme,
            title: 'Points & Scores',
            icon: Icons.stars,
            value: _permissions.showPoints,
            onChanged: (v) => setState(() {
              _permissions = _permissions.copyWith(showPoints: v);
            }),
          ),
          _buildSwitchTile(
            theme,
            colorScheme,
            title: 'Streaks',
            icon: Icons.local_fire_department,
            value: _permissions.showStreak,
            onChanged: (v) => setState(() {
              _permissions = _permissions.copyWith(showStreak: v);
            }),
          ),
          _buildSwitchTile(
            theme,
            colorScheme,
            title: 'Rank',
            icon: Icons.leaderboard,
            value: _permissions.showRank,
            onChanged: (v) => setState(() {
              _permissions = _permissions.copyWith(showRank: v);
            }),
          ),
          _buildSwitchTile(
            theme,
            colorScheme,
            title: 'Task Names',
            icon: Icons.task_alt,
            value: _permissions.showTasks,
            onChanged: (v) => setState(() {
              _permissions = _permissions.copyWith(showTasks: v);
            }),
          ),
          _buildSwitchTile(
            theme,
            colorScheme,
            title: 'Goal Details',
            icon: Icons.flag,
            value: _permissions.showGoals,
            onChanged: (v) => setState(() {
              _permissions = _permissions.copyWith(showGoals: v);
            }),
          ),
          _buildSwitchTile(
            theme,
            colorScheme,
            title: 'Mood Data',
            icon: Icons.mood,
            value: _permissions.showMood,
            onChanged: (v) => setState(() {
              _permissions = _permissions.copyWith(showMood: v);
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildCheckboxTile(
    ThemeData theme,
    ColorScheme colorScheme, {
    required String title,
    String? subtitle,
    required IconData icon,
    required bool isChecked,
    required ValueChanged<bool?> onChanged,
    bool isLocked = false,
  }) {
    return InkWell(
      onTap: () => onChanged(!isChecked),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Checkbox(
              value: isChecked,
              onChanged: onChanged,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Icon(
              icon,
              size: 20,
              color: isChecked
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (isLocked) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withAlpha(
                              (255 * 0.2).toInt(),
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock,
                                size: 10,
                                color: Colors.amber,
                              ),
                              SizedBox(width: 2),
                              Text(
                                'PRO',
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchTile(
    ThemeData theme,
    ColorScheme colorScheme, {
    required String title,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: value ? colorScheme.primary : colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _buildResponseMessage(ThemeData theme, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: 18,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Response Message',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '(Optional)',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _messageController,
            maxLines: 3,
            maxLength: 200,
            decoration: InputDecoration(
              hintText:
                  'Add a message for ${widget.requesterName ?? 'them'}...',
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.5,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(
                  color: colorScheme.primary.withValues(alpha: 0.5),
                ),
              ),
              contentPadding: const EdgeInsets.all(16),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(ThemeData theme, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          // Accept Button
          FilledButton.icon(
            onPressed: _isLoading ? null : _handleAccept,
            icon: _isLoading
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: FuturisticLoadingIndicator(
                      strokeWidth: 2,
                      color: colorScheme.onPrimary,
                    ),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(_isLoading ? 'Accepting...' : 'Accept Request'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              backgroundColor: Colors.green,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),

          const SizedBox(height: 10),

          // Cancel Button
          OutlinedButton(
            onPressed: _isLoading ? null : () => Navigator.pop(context, false),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleAccept() async {
    final prov = context.read<MentorshipProvider>();
    if (!EntitlementGuard.canAddMentorOrMentee(
      context: context,
      currentConnections: prov.activeConnectionsCount,
    )) {
      return;
    }

    final ent = EntitlementGuard.getEntitlements(context);
    List<AccessibleScreen>? customScreens =
        _showCustomize ? _selectedScreens : null;
    MentorshipPermissions? customPermissions =
        _showCustomize ? _permissions : null;

    if (!ent.hasMentorshipDetailScreens) {
      if (customScreens != null) {
        customScreens = customScreens.where((s) => s.isOverview).toList();
        if (customScreens.isEmpty) {
          customScreens = [
            AccessibleScreen.dashboard,
            AccessibleScreen.today,
            AccessibleScreen.streaks,
          ];
        }
      } else {
        customScreens = widget.request.allowedScreens.screens
            .where((s) => s.isOverview)
            .toList();
        if (customScreens.isEmpty) {
          customScreens = [
            AccessibleScreen.dashboard,
            AccessibleScreen.today,
            AccessibleScreen.streaks,
          ];
        }
      }
    }

    if (!ent.canCustomizeMentorshipPermissions) {
      customPermissions = null;
    }

    setState(() => _isLoading = true);

    try {
      final success = await widget.onAccept(
        customPermissions: customPermissions,
        customScreens: customScreens,
        responseMessage: _messageController.text.isNotEmpty
            ? _messageController.text
            : null,
      );

      if (mounted) {
        Navigator.pop(context, success);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}
