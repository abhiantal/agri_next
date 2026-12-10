// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/share_access_bottom_sheet.dart
// Bottom sheet menu to share your access with someone
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../services/supabase_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';

import '../../../chats/widgets/common/user_avatar_cached.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../models/mentorship_model.dart';
import '../providers/mentorship_provider.dart';
import '../repositories/mentorship_repository.dart';
import '../widgets/mentoring_utils.dart';
import 'permission_selector_bottom_sheet.dart';
import 'screen_selector_bottom_sheet.dart';
import '../widgets/sheet_form_components.dart';
import '../../../../widgets/standard_bottom_sheet_header.dart';

/// Bottom sheet menu to share your access with someone
/// Triggered from: Profile page, Mentoring Hub, My Mentors
class ShareAccessBottomSheet extends StatefulWidget {
  final String? preselectedUserId;
  final String? preselectedUserName;
  final String? preselectedUserAvatar;
  final Future<List<Map<String, dynamic>>> Function(String query)?
  onSearchUsers;
  final Future<bool> Function({
    required String viewerId,
    required RelationshipType relationshipType,
    String? relationshipLabel,
    required List<AccessibleScreen> screens,
    required MentorshipPermissions permissions,
    required AccessDuration duration,
    required bool isLiveEnabled,
  })
  onSubmit;

  const ShareAccessBottomSheet({
    super.key,
    this.preselectedUserId,
    this.preselectedUserName,
    this.preselectedUserAvatar,
    this.onSearchUsers,
    required this.onSubmit,
  });

  static Future<bool?> show(
    BuildContext context, {
    String? preselectedUserId,
    String? preselectedUserName,
    String? preselectedUserAvatar,
    Future<List<Map<String, dynamic>>> Function(String query)? onSearchUsers,
    required Future<bool> Function({
      required String viewerId,
      required RelationshipType relationshipType,
      String? relationshipLabel,
      required List<AccessibleScreen> screens,
      required MentorshipPermissions permissions,
      required AccessDuration duration,
      required bool isLiveEnabled,
    })
    onSubmit,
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
      builder: (context) => ShareAccessBottomSheet(
        preselectedUserId: preselectedUserId,
        preselectedUserName: preselectedUserName,
        preselectedUserAvatar: preselectedUserAvatar,
        onSearchUsers: onSearchUsers,
        onSubmit: onSubmit,
      ),
    );
  }

  @override
  State<ShareAccessBottomSheet> createState() => _ShareAccessBottomSheetState();
}

/// Backward compatibility alias
typedef ShareAccessMenu = ShareAccessBottomSheet;

class _ShareAccessBottomSheetState extends State<ShareAccessBottomSheet> {
  // Form State
  String? _selectedUserId;
  String? _selectedUserName;
  String? _selectedUserAvatar;
  RelationshipType _selectedRelationship =
      RelationshipType.accountabilityPartner;
  String? _customRelationshipLabel;
  List<AccessibleScreen> _selectedScreens = [];
  MentorshipPermissions _permissions = const MentorshipPermissions();
  AccessDuration _selectedDuration = AccessDuration.oneMonth;
  bool _isLiveEnabled = true;
  bool _isLoading = false;

  // Search State
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  Timer? _searchDebounce;

  String? get _currentAuthUserId {
    final supabase = SupabaseService();
    return supabase.isInitialized ? supabase.client.auth.currentUser?.id : null;
  }

  @override
  void initState() {
    super.initState();

    final ent = EntitlementGuard.getEntitlements(context);
    if (!ent.hasMentorshipDetailScreens) {
      _selectedScreens = [
        AccessibleScreen.dashboard,
        AccessibleScreen.today,
        AccessibleScreen.streaks,
      ];
      _selectedDuration = AccessDuration.oneMonth;
    } else {
      _selectedScreens = List.from(AccessibleScreen.values);
      _selectedDuration = AccessDuration.always;
    }

    // Pre-select user if provided
    if (widget.preselectedUserId != null) {
      _selectedUserId = widget.preselectedUserId;
      _selectedUserName = widget.preselectedUserName;
      _selectedUserAvatar = widget.preselectedUserAvatar;
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  bool get _isValid =>
      _selectedUserId != null &&
      _selectedScreens.isNotEmpty &&
      (_selectedRelationship != RelationshipType.custom ||
          (_customRelationshipLabel?.trim().isNotEmpty ?? false));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDarkMode = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    StandardBottomSheetHeader.sliver(
                      title: 'Share Mentorship Access',
                      subtitle:
                          'Grant screen viewing permissions to a mentee or peer',
                      icon: Icons.supervisor_account_rounded,
                      showDivider: true,
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // User Selection
                            _buildUserSelectionSection(theme, colorScheme),

                            if (_selectedUserId != null) ...[
                              const SizedBox(height: 24),

                              // Relationship Type
                              _buildSectionHeader(
                                theme,
                                icon: Icons.handshake,
                                title: 'Relationship Type',
                              ),
                              const SizedBox(height: 12),
                              SheetRelationshipSelector(
                                selectedType: _selectedRelationship,
                                customLabel: _customRelationshipLabel,
                                onChanged: (type, label) {
                                  setState(() {
                                    _selectedRelationship = type;
                                    _customRelationshipLabel = label;
                                    final defScreens =
                                        MentoringHelpers.getDefaultScreens(
                                          type,
                                        );
                                    final ent =
                                        EntitlementGuard.getEntitlements(
                                          context,
                                        );
                                    _selectedScreens =
                                        ent.hasMentorshipDetailScreens
                                        ? defScreens
                                        : defScreens
                                              .where((s) => s.isOverview)
                                              .toList();
                                    if (_selectedScreens.isEmpty) {
                                      _selectedScreens = [
                                        AccessibleScreen.dashboard,
                                      ];
                                    }
                                    _permissions =
                                        MentoringHelpers.getDefaultPermissions(
                                          type,
                                        );
                                  });
                                  HapticFeedback.selectionClick();
                                },
                              ),

                              const SizedBox(height: 24),

                              // Screens to Share
                              _buildSectionHeader(
                                theme,
                                icon: Icons.phone_android,
                                title: 'Screens to Share',
                                action: TextButton(
                                  onPressed: () => _openScreenSelector(context),
                                  child: const Text('Change'),
                                ),
                              ),
                              const SizedBox(height: 8),
                              SheetScreenPreviewChips(
                                screens: _selectedScreens,
                                onTap: () => _openScreenSelector(context),
                              ),

                              const SizedBox(height: 24),

                              // Permissions
                              _buildSectionHeader(
                                theme,
                                icon: Icons.tune,
                                title: 'Access Permissions',
                                action: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (!EntitlementGuard.getEntitlements(
                                      context,
                                    ).canCustomizeMentorshipPermissions)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        margin: const EdgeInsets.only(right: 6),
                                        decoration: BoxDecoration(
                                          color: Colors.amber.withAlpha(
                                            (255 * 0.2).toInt(),
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: const Text(
                                          'ULTIMATE',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.amber,
                                          ),
                                        ),
                                      ),
                                    TextButton(
                                      onPressed: () =>
                                          _openPermissionSelector(context),
                                      child: const Text('Configure'),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              SheetPermissionPreviewChips(
                                permissions: _permissions,
                                onTap: () => _openPermissionSelector(context),
                              ),

                              const SizedBox(height: 24),

                              // Access Duration
                              _buildSectionHeader(
                                theme,
                                icon: Icons.timer,
                                title: 'Access Duration',
                              ),
                              const SizedBox(height: 12),
                              SheetDurationSelector(
                                selectedDuration: _selectedDuration,
                                onChanged: (duration) {
                                  if (!EntitlementGuard.canSelectMentorshipDuration(
                                    context: context,
                                    duration: duration,
                                  )) {
                                    return;
                                  }
                                  setState(() => _selectedDuration = duration);
                                  HapticFeedback.selectionClick();
                                },
                              ),

                              const SizedBox(height: 24),

                              // Live Access Toggle
                              _buildLiveAccessToggle(theme, colorScheme),

                              const SizedBox(height: 32),

                              // Submit Button
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: SheetSubmitButton(
                                  label: 'Share Access',
                                  icon: Icons.share,
                                  isLoading: _isLoading,
                                  isEnabled: _isValid,
                                  onPressed: _handleSubmit,
                                  gradient: MentoringColors.getGradient(
                                    'mentee',
                                    isDarkMode,
                                  ),
                                ),
                              ),
                            ],

                            const SizedBox(height: 16),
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

  Widget _buildUserSelectionSection(ThemeData theme, ColorScheme colorScheme) {
    if (_selectedUserId != null) {
      // Show selected user
      return _buildSelectedUserCard(theme, colorScheme);
    }

    // Show search field
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Share With',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          // Search Field
          CustomTextField(
            controller: _searchController,
            hint: 'Search by name or username...',
            prefixIcon: Icons.search,
            suffixIcon: _searchController.text.isNotEmpty ? Icons.clear : null,
            onSuffixIconTap: _searchController.text.isNotEmpty
                ? () {
                    _searchController.clear();
                    _onSearchChanged('');
                  }
                : null,
            onChanged: _onSearchChanged,
          ),

          // Search Results
          if (_searchResults.isNotEmpty) ...[
            const SizedBox(height: 12),
            ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _searchResults.length,
              itemBuilder: (context, index) {
                final user = _searchResults[index];

                final hasDisplayName =
                    user['displayName'] != null &&
                    user['displayName'].toString().isNotEmpty;
                final primaryName = hasDisplayName
                    ? user['displayName']
                    : (user['username'] ?? user['name'] ?? 'Unknown');
                final secondaryName = hasDisplayName && user['username'] != null
                    ? '@${user['username']}'
                    : (user['email'] ?? '');

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: theme.brightness == Brightness.dark
                          ? Colors.white10
                          : Colors.black12,
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        if (user['id'] != null &&
                            user['id'] == _currentAuthUserId) {
                          AppSnackbar.warning(
                            "You can't share access with yourself",
                          );
                        } else {
                          _selectUser(user);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            UserAvatarCached(
                              imageUrl: user['avatar'],
                              name: primaryName,
                              size: 52,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          primaryName,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (user['id'] != null &&
                                          user['id'] == _currentAuthUserId) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: theme
                                                .colorScheme
                                                .primaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            'You',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      theme.colorScheme.primary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (secondaryName.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      secondaryName,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSelectedUserCard(ThemeData theme, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              colorScheme.secondaryContainer.withAlpha((255 * 0.5).toInt()),
              colorScheme.tertiaryContainer.withAlpha((255 * 0.3).toInt()),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colorScheme.secondary.withAlpha((255 * 0.2).toInt()),
          ),
        ),
        child: Row(
          children: [
            UserAvatarCached(
              imageUrl: _selectedUserAvatar,
              name: _selectedUserName ?? '?',
              size: 56,
            ),
            const SizedBox(width: 16),
            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sharing With',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedUserName ?? 'Unknown User',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            // Change Button
            if (widget.preselectedUserId == null)
              IconButton(
                onPressed: _clearSelectedUser,
                icon: const Icon(Icons.close),
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surface,
                ),
              ),
            if (widget.preselectedUserId != null)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.secondary.withAlpha((255 * 0.1).toInt()),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.share,
                  color: colorScheme.secondary,
                  size: 20,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveAccessToggle(ThemeData theme, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _isLiveEnabled
              ? Colors.red.withAlpha((255 * 0.1).toInt())
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: _isLiveEnabled
                ? Colors.red.withAlpha((255 * 0.3).toInt())
                : colorScheme.outline.withAlpha((255 * 0.2).toInt()),
          ),
        ),
        child: Row(
          children: [
            // Icon with pulse animation
            Stack(
              alignment: Alignment.center,
              children: [
                if (_isLiveEnabled)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.8, end: 1.2),
                    duration: const Duration(milliseconds: 1000),
                    curve: Curves.easeInOut,
                    builder: (context, value, child) {
                      return Container(
                        width: 40 * value,
                        height: 40 * value,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.red.withAlpha(
                            (255 * 0.2 / value).toInt(),
                          ),
                        ),
                      );
                    },
                  ),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _isLiveEnabled
                        ? Colors.red
                        : colorScheme.onSurfaceVariant.withAlpha(
                            (255 * 0.2).toInt(),
                          ),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isLiveEnabled ? Icons.sensors : Icons.sensors_off,
                    color: _isLiveEnabled
                        ? Colors.white
                        : colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 16),
            // Text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Live Access',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: _isLiveEnabled ? Colors.red : null,
                    ),
                  ),
                  Text(
                    _isLiveEnabled
                        ? 'They can see real-time updates'
                        : 'Only periodic snapshots',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            // Toggle
            Switch(
              value: _isLiveEnabled,
              onChanged: (value) {
                setState(() => _isLiveEnabled = value);
                HapticFeedback.selectionClick();
              },
              activeThumbColor: Colors.red,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    ThemeData theme, {
    required IconData icon,
    required String title,
    Widget? action,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (action != null) ...[const Spacer(), action],
        ],
      ),
    );
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    final cleanQuery = query.trim();
    if (cleanQuery.length < 2) {
      setState(() => _searchResults = []);
      return;
    }

    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      try {
        List<Map<String, dynamic>> results;
        if (widget.onSearchUsers != null) {
          results = await widget.onSearchUsers!(cleanQuery);
        } else {
          final users = await MentorshipRepository().searchUsers(cleanQuery);
          results = users
              .map(
                (u) => {
                  'id': u.userId,
                  'name': u.displayName.isNotEmpty
                      ? u.displayName
                      : (u.username.isNotEmpty ? u.username : 'User'),
                  'avatar': u.profileUrl,
                  'username': u.username,
                  'displayName': u.displayName,
                  'email': u.email,
                },
              )
              .toList();
        }
        if (mounted) {
          setState(() {
            _searchResults = results;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() => _searchResults = []);
        }
      }
    });
  }

  void _selectUser(Map<String, dynamic> user) {
    setState(() {
      _selectedUserId = user['id'];
      _selectedUserName = user['name'];
      _selectedUserAvatar = user['avatar'];
      _searchResults = [];
      _searchController.clear();
    });
    HapticFeedback.selectionClick();
  }

  void _clearSelectedUser() {
    setState(() {
      _selectedUserId = null;
      _selectedUserName = null;
      _selectedUserAvatar = null;
    });
  }

  Future<void> _openScreenSelector(BuildContext context) async {
    final result = await ScreenSelectorBottomSheet.show(
      context,
      selectedScreens: _selectedScreens,
    );

    if (result != null && mounted) {
      setState(() => _selectedScreens = result);
    }
  }

  Future<void> _openPermissionSelector(BuildContext context) async {
    final ent = EntitlementGuard.getEntitlements(context);
    if (!ent.canCustomizeMentorshipPermissions) {
      EntitlementGuard.showUpgradePaywall(
        context: context,
        title: 'Custom Permissions',
        message:
            'Upgrade to Ultimate Elite or Creator VIP to customize viewing permissions.',
      );
      return;
    }

    final result = await PermissionSelectorBottomSheet.show(
      context,
      currentPermissions: _permissions,
      relationshipType: _selectedRelationship,
    );

    if (result != null && mounted) {
      setState(() => _permissions = result);
    }
  }

  Future<void> _handleSubmit() async {
    if (!_isValid || _selectedUserId == null) return;

    final ent = EntitlementGuard.getEntitlements(context);
    List<AccessibleScreen> finalScreens = List.from(_selectedScreens);
    AccessDuration finalDuration = _selectedDuration;
    MentorshipPermissions finalPermissions = _permissions;

    if (!ent.hasMentorshipDetailScreens) {
      finalScreens = finalScreens.where((s) => s.isOverview).toList();
      if (finalScreens.isEmpty) {
        finalScreens = [
          AccessibleScreen.dashboard,
          AccessibleScreen.today,
          AccessibleScreen.streaks,
        ];
      }
      if (finalDuration == AccessDuration.sixMonths ||
          finalDuration == AccessDuration.always) {
        finalDuration = AccessDuration.oneMonth;
      }
    }

    if (!ent.canCustomizeMentorshipPermissions) {
      finalPermissions = MentoringHelpers.getDefaultPermissions(
        _selectedRelationship,
      );
    }

    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();

    try {
      final success = await widget.onSubmit(
        viewerId: _selectedUserId!,
        relationshipType: _selectedRelationship,
        relationshipLabel: _customRelationshipLabel,
        screens: finalScreens,
        permissions: finalPermissions,
        duration: finalDuration,
        isLiveEnabled: _isLiveEnabled,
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
