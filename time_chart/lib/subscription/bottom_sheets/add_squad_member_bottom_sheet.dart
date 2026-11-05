import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../services/squad_service.dart';

/// Modal bottom sheet allowing squad hosts to search and add members to their plan.
class AddSquadMemberBottomSheet extends StatefulWidget {
  final Squad squad;
  final int? slotNumber;
  final VoidCallback onMemberAdded;
  final ValueChanged<String>? onCopyCode;
  final ValueChanged<String>? onShareCode;

  const AddSquadMemberBottomSheet({
    super.key,
    required this.squad,
    this.slotNumber,
    required this.onMemberAdded,
    this.onCopyCode,
    this.onShareCode,
  });

  /// Static helper to display the Add Squad Member bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required Squad squad,
    int? slotNumber,
    required VoidCallback onMemberAdded,
    ValueChanged<String>? onCopyCode,
    ValueChanged<String>? onShareCode,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => AddSquadMemberBottomSheet(
        squad: squad,
        slotNumber: slotNumber,
        onMemberAdded: onMemberAdded,
        onCopyCode: onCopyCode,
        onShareCode: onShareCode,
      ),
    );
  }

  @override
  State<AddSquadMemberBottomSheet> createState() =>
      _AddSquadMemberBottomSheetState();
}

class _AddSquadMemberBottomSheetState extends State<AddSquadMemberBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;
  String? _addingUserId;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    final clean = query.trim();
    setState(() {}); // Instant refresh for clear icon

    if (clean.length < 2) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);
    _debounceTimer = Timer(const Duration(milliseconds: 350), () async {
      final results = await SquadService().searchUsers(clean);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    });
  }

  bool _isUserInSquad(String userId) {
    if (userId.isEmpty) return false;
    if (widget.squad.ownerId == userId) return true;
    for (final member in widget.squad.members) {
      if (member.userId == userId) return true;
    }
    return false;
  }

  Future<void> _addMember(Map<String, dynamic> user) async {
    final userId = user['user_id']?.toString() ?? user['id']?.toString() ?? '';
    final primaryName = user['display_name']?.toString().isNotEmpty == true
        ? user['display_name'].toString()
        : (user['username']?.toString() ?? 'User');
    final username = user['username']?.toString() ?? '';
    final avatar = user['profile_url']?.toString();

    if (_isUserInSquad(userId) ||
        _isUserInSquad(user['id']?.toString() ?? '')) {
      AppSnackbar.info(
        title: 'Already in a Squad',
        message: '$primaryName is already part of your Squad.',
      );
      return;
    }

    if (widget.squad.isFull) {
      AppSnackbar.warning("Your squad is full (All 4 slots occupied)");
      return;
    }

    setState(() => _addingUserId = userId);

    final squadCheck = await SquadService().isUserInAnySquad(userId);
    if (squadCheck.isInSquad) {
      if (mounted) {
        setState(() => _addingUserId = null);
        AppSnackbar.info(
          title: 'Already in a Squad',
          message: '$primaryName is already part of an active Squad.',
        );
      }
      return;
    }

    final res = await SquadService().joinSquadWithCode(
      inviteCode: widget.squad.inviteCode,
      userId: userId,
      name: primaryName,
      username: username,
      avatarUrl: avatar,
    );

    if (!mounted) return;
    setState(() => _addingUserId = null);

    if (res.success) {
      AppSnackbar.success(
        'Member Added!',
        description:
            '$primaryName has joined your Squad with full Ultimate perks.',
      );
      Navigator.pop(context);
      widget.onMemberAdded();
    } else {
      if (res.message.toLowerCase().contains('already')) {
        AppSnackbar.info(title: 'Already in a Squad', message: res.message);
      } else {
        AppSnackbar.error('Cannot Add Member', description: res.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    StandardBottomSheetHeader(
                      title: 'Share Squad Access',
                      subtitle: 'Search & add members to your squad',
                      icon: Icons.group_add_rounded,
                      showDragHandle: true,
                    ),

                    // Search input bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                      child: CustomTextField(
                        controller: _searchController,
                        focusNode: _focusNode,
                        hint: 'Search by name or username...',
                        prefixIcon: Icons.search,
                        suffixIcon: _searchController.text.isNotEmpty
                            ? Icons.clear
                            : null,
                        onSuffixIconTap: _searchController.text.isNotEmpty
                            ? () {
                                _searchController.clear();
                                _onSearchChanged('');
                              }
                            : null,
                        onChanged: _onSearchChanged,
                        borderColor: colorScheme.primary,
                        focusedBorderColor: colorScheme.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),

                    // Results / Loading
                    Expanded(
                      child: _isSearching
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(24),
                                child: FuturisticLoadingIndicator(),
                              ),
                            )
                          : _searchResults.isEmpty &&
                                  _searchController.text.trim().isNotEmpty
                              ? _buildEmptyResults(colorScheme)
                              : ListView.builder(
                                  controller: scrollController,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 8,
                                  ),
                                  itemCount: _searchResults.length,
                                  itemBuilder: (context, index) {
                                    final user = _searchResults[index];
                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 8.0),
                                      child: _buildUserTile(
                                        context,
                                        theme,
                                        user,
                                      ),
                                    );
                                  },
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

  Widget _buildEmptyResults(ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 46,
              color: colorScheme.outlineVariant,
            ),
            const SizedBox(height: 14),
            Text(
              'No users found',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try searching with a different name or username.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserTile(
    BuildContext context,
    ThemeData theme,
    Map<String, dynamic> user,
  ) {
    final colorScheme = theme.colorScheme;
    final userId = user['user_id']?.toString() ?? user['id']?.toString() ?? '';
    final primaryName = user['display_name']?.toString().isNotEmpty == true
        ? user['display_name'].toString()
        : (user['username']?.toString() ?? 'User');
    final username = user['username']?.toString() ?? '';
    final profileUrl = user['profile_url']?.toString();

    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final isMe = userId == currentUserId;
    final isAlreadyMember =
        _isUserInSquad(userId) || _isUserInSquad(user['id']?.toString() ?? '');
    final isAddingThis = _addingUserId == userId;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (isAlreadyMember) {
            AppSnackbar.info(
              title: 'Already in a Squad',
              message: '$primaryName is already part of your Squad.',
            );
          } else if (isMe) {
            AppSnackbar.info(
              title: 'Already Squad Owner',
              message: 'You are the host of this squad.',
            );
          } else if (!isAddingThis) {
            _addMember(user);
          }
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colorScheme.outlineVariant.withAlpha((255 * 0.5).toInt()),
            ),
          ),
          child: Row(
            children: [
              UserAvatarCached(
                imageUrl: profileUrl,
                name: primaryName,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            primaryName,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isMe) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: colorScheme.outlineVariant,
                              ),
                            ),
                            child: Text(
                              'You (Owner)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (username.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        '@$username',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (isAlreadyMember)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withAlpha((255 * 0.4).toInt()),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.primary.withAlpha((255 * 0.5).toInt()),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: colorScheme.primary,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Added',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                )
              else if (isMe)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.outlineVariant,
                    ),
                  ),
                  child: Text(
                    'Host',
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                )
              else if (isAddingThis)
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: FuturisticLoadingIndicator(strokeWidth: 2),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.primary.withAlpha((255 * 0.4).toInt()),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_add_rounded,
                        color: colorScheme.primary,
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Add',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
