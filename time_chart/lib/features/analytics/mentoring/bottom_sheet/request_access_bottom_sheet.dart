// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/request_access_bottom_sheet.dart
// Bottom sheet menu to request monitoring someone's progress
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../services/supabase_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';

import '../../../chats/widgets/common/user_avatar_cached.dart';
import '../models/mentorship_model.dart';
import '../repositories/mentorship_repository.dart';
import '../widgets/mentoring_utils.dart';
import 'screen_selector_bottom_sheet.dart';
import '../widgets/sheet_form_components.dart';
import 'package:provider/provider.dart';
import '../providers/mentorship_provider.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../widgets/standard_bottom_sheet_header.dart';

/// Bottom sheet menu to request monitoring someone's progress
/// Triggered from: Profile page, Mentoring Hub
class RequestAccessBottomSheet extends StatefulWidget {
  final String? targetUserId;
  final String? targetUserName;
  final String? targetUserAvatar;
  final Future<List<Map<String, dynamic>>> Function(String query)?
  onSearchUsers;
  final Future<bool> Function({
    required String targetUserId,
    required RelationshipType relationshipType,
    String? relationshipLabel,
    required List<AccessibleScreen> screens,
    required AccessDuration duration,
    String? message,
  })
  onSubmit;

  const RequestAccessBottomSheet({
    super.key,
    this.targetUserId,
    this.targetUserName,
    this.targetUserAvatar,
    this.onSearchUsers,
    required this.onSubmit,
  });

  /// Show the menu as a modal bottom sheet
  static Future<bool?> show(
    BuildContext context, {
    String? targetUserId,
    String? targetUserName,
    String? targetUserAvatar,
    Future<List<Map<String, dynamic>>> Function(String query)? onSearchUsers,
    required Future<bool> Function({
      required String targetUserId,
      required RelationshipType relationshipType,
      String? relationshipLabel,
      required List<AccessibleScreen> screens,
      required AccessDuration duration,
      String? message,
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
      builder: (context) => RequestAccessBottomSheet(
        targetUserId: targetUserId,
        targetUserName: targetUserName,
        targetUserAvatar: targetUserAvatar,
        onSearchUsers: onSearchUsers,
        onSubmit: onSubmit,
      ),
    );
  }

  @override
  State<RequestAccessBottomSheet> createState() =>
      _RequestAccessBottomSheetState();
}

/// Backward compatibility alias
typedef RequestAccessMenu = RequestAccessBottomSheet;

class _RequestAccessBottomSheetState extends State<RequestAccessBottomSheet> {
  // Form State
  String? _selectedUserId;
  String? _selectedUserName;
  String? _selectedUserAvatar;
  RelationshipType _selectedRelationship =
      RelationshipType.accountabilityPartner;
  String? _customRelationshipLabel;
  List<AccessibleScreen> _selectedScreens = [AccessibleScreen.dashboard];
  AccessDuration _selectedDuration = AccessDuration.oneMonth;
  final TextEditingController _messageController = TextEditingController();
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

    if (widget.targetUserId != null) {
      _selectedUserId = widget.targetUserId;
      _selectedUserName = widget.targetUserName;
      _selectedUserAvatar = widget.targetUserAvatar;
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _messageController.dispose();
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
                      title: 'Request Mentorship Access',
                      subtitle:
                          'Send access request with desired duration & permissions',
                      icon: Icons.lock_open_rounded,
                      showDivider: true,
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Target User Info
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
                                    // Update default screens/permissions based on relationship
                                    _selectedScreens =
                                        MentoringHelpers.getDefaultScreens(
                                          type,
                                        );
                                  });
                                  HapticFeedback.selectionClick();
                                },
                              ),

                              const SizedBox(height: 24),

                              // Screens to Access
                              _buildSectionHeader(
                                theme,
                                icon: Icons.phone_android,
                                title: 'Screens to Access',
                                action: TextButton(
                                  onPressed: () => _openScreenSelector(context),
                                  child: Text(
                                    (_selectedScreens.length ==
                                            AccessibleScreen.values.length)
                                        ? 'All Screens'
                                        : '${_selectedScreens.length} selected',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              SheetScreenPreviewChips(
                                screens: _selectedScreens,
                                onTap: () => _openScreenSelector(context),
                              ),

                              const SizedBox(height: 24),

                              // Duration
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
                                compact: true,
                              ),

                              const SizedBox(height: 24),

                              // Message
                              _buildSectionHeader(
                                theme,
                                icon: Icons.message,
                                title: 'Message (Optional)',
                              ),
                              const SizedBox(height: 12),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: TextField(
                                  controller: _messageController,
                                  maxLines: 3,
                                  maxLength: 200,
                                  decoration: InputDecoration(
                                    hintText:
                                        'Add a personal message explaining why you\'re requesting access...',
                                    filled: true,
                                    fillColor: colorScheme
                                        .surfaceContainerHighest
                                        .withAlpha((255 * 0.5).toInt()),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    contentPadding: const EdgeInsets.all(16),
                                  ),
                                ),
                              ),

                              const SizedBox(height: 32),

                              // Submit Button
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: SheetSubmitButton(
                                  label: 'Send Request',
                                  icon: Icons.send,
                                  isLoading: _isLoading,
                                  isEnabled: _isValid,
                                  onPressed: _handleSubmit,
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
            'Request From',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          // Search Field
          CustomTextField(
            controller: _searchController,
            hint: 'Search by username or display name...',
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
                            "You can't request access from yourself",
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
          color: colorScheme.primaryContainer.withAlpha((255 * 0.3).toInt()),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colorScheme.primary.withAlpha((255 * 0.2).toInt()),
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
                    'Requesting From',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedUserName ?? 'Unknown User',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            // Change Button
            if (widget.targetUserId == null)
              IconButton(
                onPressed: _clearSelectedUser,
                icon: const Icon(Icons.close),
                style: IconButton.styleFrom(
                  backgroundColor: colorScheme.surface,
                ),
              ),
            if (widget.targetUserId != null)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withAlpha((255 * 0.1).toInt()),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.visibility,
                  color: colorScheme.primary,
                  size: 20,
                ),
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
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(width: 8), action],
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
    final hasDisplayName =
        user['displayName'] != null &&
        user['displayName'].toString().isNotEmpty;
    final displayName = hasDisplayName
        ? user['displayName']
        : (user['name'] ?? user['username'] ?? 'User');

    setState(() {
      _selectedUserId = user['id'];
      _selectedUserName = displayName;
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

  Future<void> _handleSubmit() async {
    if (!_isValid || _selectedUserId == null) return;

    final ent = EntitlementGuard.getEntitlements(context);
    List<AccessibleScreen> finalScreens = List.from(_selectedScreens);
    AccessDuration finalDuration = _selectedDuration;

    if (!ent.hasMentorshipDetailScreens) {
      finalScreens = finalScreens.where((s) => s.isOverview).toList();
      if (finalScreens.isEmpty) {
        finalScreens = [AccessibleScreen.dashboard];
      }
      if (finalDuration == AccessDuration.sixMonths ||
          finalDuration == AccessDuration.always) {
        finalDuration = AccessDuration.oneMonth;
      }
    }

    setState(() => _isLoading = true);
    HapticFeedback.mediumImpact();

    try {
      final success = await widget.onSubmit(
        targetUserId: _selectedUserId!,
        relationshipType: _selectedRelationship,
        relationshipLabel: _customRelationshipLabel,
        screens: finalScreens,
        duration: finalDuration,
        message: _messageController.text.isNotEmpty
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
