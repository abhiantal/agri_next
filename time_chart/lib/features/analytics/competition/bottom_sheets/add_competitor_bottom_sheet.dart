// ============================================================
// ADD COMPETITOR SHEET
// ============================================================
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/error_handler.dart';
import '../models/competition_model.dart';
import '../providers/competition_provider.dart';
import '../widgets/common/competition_helpers.dart';
import '../../../chats/widgets/common/user_avatar_cached.dart';
import '../../../../widgets/standard_bottom_sheet_header.dart';

class AddCompetitorSheet extends StatefulWidget {
  const AddCompetitorSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AddCompetitorSheet(),
    );
  }

  @override
  State<AddCompetitorSheet> createState() => _AddCompetitorSheetState();
}

class _AddCompetitorSheetState extends State<AddCompetitorSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;
  List<UserSearchResult> _searchResults = [];
  bool _isSearching = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _searchUsers(String query) {
    _debounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      if (mounted) {
        setState(() {
          _searchResults = [];
          _isSearching = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() => _isSearching = true);
    }

    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      try {
        final provider = context.read<BattleChallengeProvider>();
        final results = await provider.searchUsers(trimmed);
        if (!mounted) return;
        setState(() => _searchResults = results);
      } catch (e) {
        if (mounted) {
          ErrorHandler.showErrorSnackbar('Failed to search users');
        }
      } finally {
        if (mounted) {
          setState(() => _isSearching = false);
        }
      }
    });
  }

  Future<void> _addCompetitor(String userId) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final provider = context.read<BattleChallengeProvider>();
      final ok = await provider.addCompetitor(userId);
      if (!mounted) return;
      if (ok) {
        Navigator.pop(context);
        SnackbarService().showSuccess('Competitor added');
      } else {
        SnackbarService().showError(
          provider.error ?? 'Failed to add competitor',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    StandardBottomSheetHeader.sliver(
                      title: 'Add Competitor',
                      subtitle:
                          'Invite friends to battle or track duel progress',
                      icon: Icons.person_add_alt_1_rounded,
                      showDivider: true,
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ).copyWith(bottom: 20),
                        child: Column(
                          children: [
                            Consumer<BattleChallengeProvider>(
                              builder: (context, provider, _) {
                                final remaining = provider.remainingSlots;
                                return Text(
                                  '$remaining slots remaining',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 16),
                            CustomTextField(
                              controller: _searchController,
                              focusNode: _focusNode,
                              hint: 'Search by name or username...',
                              prefixIcon: Icons.search_rounded,
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? Icons.clear
                                  : null,
                              onSuffixIconTap: _searchController.text.isNotEmpty
                                  ? () {
                                      _searchController.clear();
                                      _searchUsers('');
                                    }
                                  : null,
                              onChanged: _searchUsers,
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Results
                    if (_isSearching)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: FuturisticLoadingIndicator(),
                          ),
                        ),
                      )
                    else if (_searchResults.isEmpty &&
                        _searchController.text.isNotEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildEmptyResults(isDark),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            final user = _searchResults[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: _buildUserTile(user, isDark),
                            );
                          }, childCount: _searchResults.length),
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 20)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyResults(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 48,
              color: isDark ? Colors.white24 : Colors.black26,
            ),
            const SizedBox(height: 16),
            Text(
              'No users found',
              style: TextStyle(
                fontSize: 16,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserTile(UserSearchResult user, bool isDark) {
    final theme = Theme.of(context);
    final provider = context.watch<BattleChallengeProvider>();
    final isCompeting = provider.isCompetingWith(
      user.id,
      targetProfileId: user.profileId,
    );
    final isAdding = provider.isAddingCompetitor;

    final primaryName = user.displayName.isNotEmpty
        ? user.displayName
        : user.username;
    final secondaryName = user.displayName.isNotEmpty
        ? '@${user.username}'
        : (user.email ?? '');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
      ),
      child: Row(
        children: [
          UserAvatarCached(
            imageUrl: user.profileUrl,
            name: primaryName,
            size: 52,
          ),

          const SizedBox(width: 16),

          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        primaryName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (user.id ==
                        Supabase.instance.client.auth.currentUser?.id) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'You',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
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
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 14,
                      color: Color(0xFFFBBF24),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        'Score: ${ScoreHelper.format(user.score)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Action
          if (isCompeting)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(Icons.check_circle, color: Colors.green, size: 16),
                  SizedBox(width: 4),
                  Text(
                    'Added',
                    style: TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            )
          else if (isAdding)
            const SizedBox(
              width: 24,
              height: 24,
              child: FuturisticLoadingIndicator(strokeWidth: 2),
            )
          else
            GestureDetector(
              onTap: () {
                if (user.id == Supabase.instance.client.auth.currentUser?.id) {
                  AppSnackbar.warning("You can't add yourself as a competitor");
                } else {
                  _addCompetitor(user.id);
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                  ),
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, color: Colors.white, size: 16),
                    SizedBox(width: 4),
                    Text(
                      'Add',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
