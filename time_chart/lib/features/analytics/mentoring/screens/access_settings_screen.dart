// ============================================================
// FILE: lib/features/mentoring/screen/access_settings_screen.dart
// Screen for managing mentorship settings (permissions, screen, duration)
// Only accessible by the owner (person being monitored)
// ============================================================

import 'dart:math' as math;

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/mentorship_model.dart';
import '../providers/mentorship_provider.dart';
import '../widgets/mentoring_common_widgets.dart';
import '../widgets/mentoring_dialogs.dart';
import '../widgets/mentoring_utils.dart';
import '../bottom_sheet/screen_selector_bottom_sheet.dart';
import '../bottom_sheet/permission_selector_bottom_sheet.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../user_profile/create_edit_profile/profile_widgets.dart';
import '../../../../subscription/services/entitlement_guard.dart';

class AccessSettingsScreen extends StatefulWidget {
  final MentorshipConnection connection;

  const AccessSettingsScreen({super.key, required this.connection});

  @override
  State<AccessSettingsScreen> createState() => _AccessSettingsScreenState();
}

class _AccessSettingsScreenState extends State<AccessSettingsScreen> {
  late MentorshipConnection _connection;
  bool _isLoading = false;
  bool _isLiveEnabled = true;

  @override
  void initState() {
    super.initState();
    _connection = widget.connection;
    _isLiveEnabled = widget.connection.isLiveEnabled;

    // Ensure profile is loaded
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MentorshipProvider>().loadProfilesForUsers([
        _connection.mentorId,
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDarkMode = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: _buildAppBar(theme, colorScheme),
      body: Consumer<MentorshipProvider>(
        builder: (context, provider, _) {
          // Update connection from provider if it exists
          final updatedConnection = provider.myMentors.firstWhere(
            (m) => m.id == widget.connection.id,
            orElse: () => _connection,
          );
          _connection = updatedConnection;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Card
                _buildHeaderCard(theme, colorScheme, isDarkMode),

                const SizedBox(height: 14),

                // Allowed Screens
                _buildSectionTitle(
                  theme,
                  'ALLOWED SCREENS',
                  Icons.phone_android_rounded,
                ),
                const SizedBox(height: 8),
                _buildScreensSection(theme, colorScheme),

                const SizedBox(height: 14),

                // Visible Details
                _buildSectionTitle(
                  theme,
                  'VISIBLE DETAILS',
                  Icons.visibility_outlined,
                ),
                const SizedBox(height: 8),
                _buildPermissionsSection(theme, colorScheme),

                const SizedBox(height: 14),

                // Live Access
                _buildSectionTitle(theme, 'LIVE ACCESS', Icons.sensors_rounded),
                const SizedBox(height: 8),
                _buildLiveAccessSection(theme, colorScheme),

                const SizedBox(height: 14),

                // Duration
                _buildSectionTitle(theme, 'DURATION', Icons.timer_outlined),
                const SizedBox(height: 8),
                _buildDurationSection(theme, colorScheme),

                const SizedBox(height: 16),

                // Danger Zone
                _buildDangerZone(theme, colorScheme),

                const SizedBox(height: 16),
              ],
            ),
          );
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme, ColorScheme colorScheme) {
    return AppBar(
      title: const Text('Access Settings'),
      centerTitle: false,
      actions: [
        IconButton(
          onPressed: _isLoading ? null : _saveChanges,
          icon: _isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    color: colorScheme.primary,
                  ),
                )
              : const Icon(Icons.check),
          tooltip: 'Save Changes',
        ),
      ],
    );
  }

  String _getMentorName() {
    final provider = context.read<MentorshipProvider>();
    final profile = provider.getUserProfile(_connection.mentorId);

    // If profile has a display name, use that and maybe add relationship label
    if (profile?.displayName.isNotEmpty ?? false) {
      if (_connection.relationshipLabel?.isNotEmpty ?? false) {
        return '${profile!.displayName} (${_connection.relationshipLabel})';
      }
      return profile!.displayName;
    }

    // Fallback to relationship label if profile not available
    if (_connection.relationshipLabel?.isNotEmpty ?? false) {
      return _connection.relationshipLabel!;
    }

    return '${_connection.relationshipType.mentorLabel} (${_connection.mentorId.substring(0, math.min(6, _connection.mentorId.length))})';
  }

  Widget _buildHeaderCard(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDarkMode,
  ) {
    final mentorName = _getMentorName();
    final profile = context.read<MentorshipProvider>().getUserProfile(
      _connection.mentorId,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: MentoringHelpers.getCardDecoration(
        context: context,
        type: 'mentor',
        elevation: 4,
      ),
      child: Row(
        children: [
          ProfileAvatar(
            imageUrl: profile?.profileUrl,
            fallbackText: mentorName,
            size: 48,
            borderColor: Colors.white.withAlpha((255 * 0.3).toInt()),
            borderWidth: 2,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Managing Access For',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withAlpha((255 * 0.8).toInt()),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  mentorName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha((255 * 0.2).toInt()),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _connection.relationshipLabel ??
                        _connection.relationshipType.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  MentoringHelpers.getStatusIcon(_connection.accessStatus),
                  size: 14,
                  color: MentoringColors.getStatusColor(
                    _connection.accessStatus,
                    false, // Always use light mode color on white bg
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  _connection.accessStatus.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: MentoringColors.getStatusColor(
                      _connection.accessStatus,
                      false,
                    ),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(ThemeData theme, String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const Expanded(child: Divider(indent: 12)),
      ],
    );
  }

  Widget _buildScreensSection(ThemeData theme, ColorScheme colorScheme) {
    final screens = _connection.allowedScreens.screens;
    final allPossibleScreens = AccessibleScreen.values;
    final isAll =
        screens.length == allPossibleScreens.length &&
        allPossibleScreens.every((s) => screens.contains(s));

    return _SettingsCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (screens.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  'No screens currently allowed',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
            )
          else
            _buildScreensGrid(screens, colorScheme),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openScreenSelector,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: Text(
                isAll
                    ? 'Modify Screens (All ${screens.length} Allowed)'
                    : 'Modify Screens (${screens.length} Allowed)',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScreensGrid(
    List<AccessibleScreen> screens,
    ColorScheme colorScheme,
  ) {
    List<Widget> rows = [];
    for (int i = 0; i < screens.length; i += 2) {
      if (i + 1 < screens.length) {
        rows.add(
          Row(
            children: [
              Expanded(child: _buildScreenTile(screens[i], colorScheme)),
              const SizedBox(width: 8),
              Expanded(child: _buildScreenTile(screens[i + 1], colorScheme)),
            ],
          ),
        );
      } else {
        rows.add(_buildScreenTile(screens[i], colorScheme, fullWidth: true));
      }
      if (i + 2 < screens.length) {
        rows.add(const SizedBox(height: 8));
      }
    }

    return Column(children: rows);
  }

  Widget _buildScreenTile(
    AccessibleScreen screen,
    ColorScheme colorScheme, {
    bool fullWidth = false,
  }) {
    return InkWell(
      onTap: _openScreenSelector,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.15),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(screen.icon, size: 16, color: colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                screen.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (fullWidth) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Allowed',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionsSection(ThemeData theme, ColorScheme colorScheme) {
    final permissions = _connection.permissions;
    final items = [
      (label: 'Points & Scores', isEnabled: permissions.showPoints),
      (label: 'Tasks & Checklists', isEnabled: permissions.showTasks),
      (label: 'Daily Streak', isEnabled: permissions.showStreak),
      (label: 'Goals & Milestones', isEnabled: permissions.showGoals),
      (label: 'Leaderboard Rank', isEnabled: permissions.showRank),
      (label: 'Mood & Trends', isEnabled: permissions.showMood),
      (label: 'Rewards & Badges', isEnabled: permissions.showRewards),
      (label: 'Overall Progress', isEnabled: permissions.showProgress),
    ];

    return _SettingsCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          _buildPermissionsGrid(items, colorScheme),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _openPermissionSelector,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text(
                'Customize Details',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionsGrid(
    List<({String label, bool isEnabled})> items,
    ColorScheme colorScheme,
  ) {
    List<Widget> rows = [];
    for (int i = 0; i < items.length; i += 2) {
      rows.add(
        Row(
          children: [
            Expanded(
              child: _buildPermissionTile(
                items[i].label,
                items[i].isEnabled,
                colorScheme,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildPermissionTile(
                items[i + 1].label,
                items[i + 1].isEnabled,
                colorScheme,
              ),
            ),
          ],
        ),
      );
      if (i + 2 < items.length) {
        rows.add(const SizedBox(height: 8));
      }
    }
    return Column(children: rows);
  }

  Widget _buildPermissionTile(
    String label,
    bool isEnabled,
    ColorScheme colorScheme,
  ) {
    return InkWell(
      onTap: _openPermissionSelector,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isEnabled
              ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.35)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isEnabled
                ? Colors.green.withValues(alpha: 0.25)
                : colorScheme.outline.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          children: [
            Icon(
              isEnabled ? Icons.check_circle_rounded : Icons.cancel_rounded,
              size: 15,
              color: isEnabled
                  ? Colors.green
                  : colorScheme.outline.withValues(alpha: 0.45),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isEnabled ? FontWeight.w600 : FontWeight.w400,
                  color: isEnabled
                      ? colorScheme.onSurface
                      : colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                  decoration: isEnabled ? null : TextDecoration.lineThrough,
                  decorationColor: colorScheme.outline.withValues(alpha: 0.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveAccessSection(ThemeData theme, ColorScheme colorScheme) {
    return _SettingsCard(
      child: SwitchListTile(
        title: const Text('Real-time Updates'),
        subtitle: Text(
          _isLiveEnabled
              ? 'Mentor sees changes immediately'
              : 'Mentor sees periodic snapshots only',
          style: theme.textTheme.bodySmall,
        ),
        secondary: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _isLiveEnabled
                ? Colors.red.withAlpha((255 * 0.1).toInt())
                : colorScheme.surfaceContainerHighest,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.sensors,
            color: _isLiveEnabled ? Colors.red : colorScheme.onSurfaceVariant,
          ),
        ),
        value: _isLiveEnabled,
        onChanged: (value) async {
          setState(() => _isLiveEnabled = value);
          // Auto-save this setting
          await context.read<MentorshipProvider>().updatePermissions(
            _connection.id,
            isLiveEnabled: value,
          );
        },
        activeThumbColor: Colors.red,
      ),
    );
  }

  Widget _buildDurationSection(ThemeData theme, ColorScheme colorScheme) {
    return _SettingsCard(
      child: Column(
        children: [
          ListTile(
            leading: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withAlpha(
                  (255 * 0.5).toInt(),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.calendar_today, color: colorScheme.primary),
            ),
            title: const Text('Current Duration'),
            subtitle: Text(_connection.duration.label),
            trailing: ExpiryCountdown(
              expiresAt: _connection.expiresAt,
              compact: true,
            ),
          ),
          if (_connection.expiresAt != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  const Icon(
                    Icons.help_outline_rounded,
                    size: 16,
                    color: Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Expires on ${MentoringHelpers.formatDate(_connection.expiresAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _openDurationSelector,
                icon: const Icon(Icons.update, size: 18),
                label: const Text('Extend Duration'),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildDangerZone(ThemeData theme, ColorScheme colorScheme) {
    final isPaused = _connection.isPaused;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: Colors.red,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'DANGER ZONE',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                  color: Colors.red,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Expanded(child: Divider(indent: 12, color: Colors.red)),
          ],
        ),
        const SizedBox(height: 12),
        _SettingsCard(
          borderColor: Colors.red.withAlpha((255 * 0.3).toInt()),
          backgroundColor: Colors.red.withAlpha((255 * 0.05).toInt()),
          child: Column(
            children: [
              ListTile(
                title: Text(isPaused ? 'Resume Access' : 'Pause Access'),
                subtitle: Text(
                  isPaused
                      ? 'Mentor will be able to view data again'
                      : 'Temporarily stop mentor from viewing data',
                ),
                trailing: Switch(
                  value: !isPaused,
                  activeThumbColor: Colors.green,
                  inactiveThumbColor: Colors.orange,
                  onChanged: (_) => _handlePauseResume(),
                ),
              ),
              const Divider(),
              ListTile(
                title: const Text(
                  'Revoke Access',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  'Permanently remove mentor access',
                  style: TextStyle(color: Colors.red),
                ),
                trailing: IconButton(
                  onPressed: _handleRevoke,
                  icon: const Icon(
                    Icons.remove_circle_outline,
                    color: Colors.red,
                  ),
                ),
                onTap: _handleRevoke,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ============================================================
  // ACTIONS
  // ============================================================

  Future<void> _openScreenSelector() async {
    final result = await ScreenSelectorMenu.show(
      context,
      selectedScreens: _connection.allowedScreens.screens,
    );

    if (result != null && mounted) {
      final ent = EntitlementGuard.getEntitlements(context);
      var finalScreens = result;
      if (!ent.hasMentorshipDetailScreens) {
        finalScreens = finalScreens.where((s) => s.isOverview).toList();
        if (finalScreens.isEmpty) {
          finalScreens = [
            AccessibleScreen.dashboard,
            AccessibleScreen.today,
            AccessibleScreen.streaks,
          ];
        }
      }
      final provider = context.read<MentorshipProvider>();
      setState(() => _isLoading = true);
      final success = await provider.updatePermissions(
        _connection.id,
        screens: finalScreens,
      );
      if (mounted) {
        setState(() => _isLoading = false);
        if (success) {
          _showSuccessSnackbar('Screens updated');
        }
      }
    }
  }

  Future<void> _openPermissionSelector() async {
    if (!EntitlementGuard.canCustomizeMentorshipPermissions(context: context)) {
      return;
    }

    final result = await PermissionSelectorMenu.show(
      context,
      currentPermissions: _connection.permissions,
      relationshipType: _connection.relationshipType,
    );

    if (result != null && mounted) {
      final provider = context.read<MentorshipProvider>();
      setState(() => _isLoading = true);
      final success = await provider.updatePermissions(
        _connection.id,
        permissions: result,
      );
      if (mounted) {
        setState(() => _isLoading = false);
        if (success) {
          _showSuccessSnackbar('Permissions updated');
        }
      }
    }
  }

  Future<void> _openDurationSelector() async {
    final result = await ExtendDurationDialog.show(
      context,
      connection: _connection,
      onExtend: (duration) async {
        return await context.read<MentorshipProvider>().extendAccess(
          _connection.id,
          duration,
        );
      },
    );

    if (result == true && mounted) {
      _showSuccessSnackbar('Duration extended');
    }
  }

  Future<void> _handlePauseResume() async {
    final provider = context.read<MentorshipProvider>();
    final isPaused = _connection.isPaused;

    final confirmed = await PauseAccessDialog.show(
      context,
      isPaused: isPaused,
      userName: _getMentorName(),
    );

    if (confirmed == true && mounted) {
      setState(() => _isLoading = true);
      bool success;
      if (isPaused) {
        success = await provider.resumeAccess(_connection.id);
      } else {
        success = await provider.pauseAccess(_connection.id);
      }
      if (mounted) {
        setState(() => _isLoading = false);
      }

      if (success && mounted) {
        _showSuccessSnackbar(isPaused ? 'Access resumed' : 'Access paused');
      }
    }
  }

  Future<void> _handleRevoke() async {
    final confirmed = await RevokeAccessDialog.show(
      context,
      connection: _connection,
      isMentor: true,
      onRevoke: () async {
        return await context.read<MentorshipProvider>().revokeAccess(
          _connection.id,
        );
      },
    );

    if (confirmed == true && mounted) {
      if (GoRouter.maybeOf(context) != null) {
        context.pop();
      } else {
        Navigator.maybePop(context);
      }
      AppSnackbar.success('Access revoked successfully');
    }
  }

  void _saveChanges() {
    Navigator.pop(context);
  }

  void _showSuccessSnackbar(String message) {
    AppSnackbar.success(message);
  }
}

// ============================================================
// HELPER WIDGETS
// ============================================================

class _SettingsCard extends StatelessWidget {
  final Widget child;
  final Color? borderColor;
  final Color? backgroundColor;
  final EdgeInsetsGeometry? padding;

  const _SettingsCard({
    required this.child,
    this.borderColor,
    this.backgroundColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
              borderColor ?? colorScheme.outline.withAlpha((255 * 0.2).toInt()),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha((255 * 0.05).toInt()),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}
