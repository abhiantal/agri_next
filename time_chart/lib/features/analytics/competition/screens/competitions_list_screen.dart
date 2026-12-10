// FILE: lib/features/analytics/competition/screens/competitions_list_screen.dart

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/analytics/competition/models/competition_model.dart';
import 'package:time_chart/features/analytics/competition/providers/competition_provider.dart';
import 'package:time_chart/features/analytics/competition/repositories/competitions_repository.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/services/supabase_service.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/user_profile/view_profile/screens/user_profile_screen.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/circular_progress_indicator.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

typedef CompetitorListItem = CompetitorChallengerItem;

/// Lists all users who have added [userId] to an active competition,
/// working symmetrically like the Followers list with Follow/Unfollow-style
/// "Compete Back" / "Competing" actions and genuine profile/analytics data.
class CompetitionsListScreen extends StatefulWidget {
  final String userId;
  final bool? isOwnProfile;
  final BattleChallengeRepository? repository;

  const CompetitionsListScreen({
    super.key,
    required this.userId,
    this.isOwnProfile,
    this.repository,
  });

  @override
  State<CompetitionsListScreen> createState() => _CompetitionsListScreenState();
}

class _CompetitionsListScreenState extends State<CompetitionsListScreen> {
  late final BattleChallengeRepository _repo;
  final UniversalMediaService _mediaService = UniversalMediaService();
  final TextEditingController _searchController = TextEditingController();
  final Map<String, String?> _avatarCache = {};
  final Set<String> _loadingAvatars = {};
  final Set<String> _togglingUserIds = {};

  StreamSubscription<List<BattleChallenge>>? _battlesSub;
  List<CompetitorChallengerItem> _competitors = [];
  String _resolvedTargetUserId = '';
  String _searchQuery = '';
  bool _isLoading = true;
  bool _isDisposed = false;
  int _hydrationEpoch = 0;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? BattleChallengeRepository();
    _resolvedTargetUserId = widget.userId.trim();
    _initAndWatch();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = _tryCompetitionProvider();
      final authId = _currentAuthUserId;
      if (provider != null &&
          authId != null &&
          authId.isNotEmpty &&
          !provider.isInitialized) {
        provider.initialize(authId);
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    _battlesSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String? get _currentAuthUserId {
    final supabase = SupabaseService();
    if (supabase.isInitialized) {
      final uid = supabase.client.auth.currentUser?.id;
      if (uid != null && uid.isNotEmpty) return uid;
    }
    try {
      final myProfile = context.read<ProfileProvider>().myProfile;
      if (myProfile != null) {
        return myProfile.userId.isNotEmpty ? myProfile.userId : myProfile.id;
      }
    } catch (_) {}
    return null;
  }

  bool get _isOwnList {
    if (widget.isOwnProfile != null) return widget.isOwnProfile!;
    final me = _currentAuthUserId;
    if (me == null || me.isEmpty) return false;
    return me == _resolvedTargetUserId || me == widget.userId.trim();
  }

  BattleChallengeProvider? _tryCompetitionProvider({bool listen = false}) {
    try {
      return Provider.of<BattleChallengeProvider>(context, listen: listen);
    } catch (_) {
      return null;
    }
  }

  Future<void> _initAndWatch() async {
    try {
      final canonicalId = await _repo.resolveAuthUserId(widget.userId);
      if (_isDisposed || !mounted) return;
      _resolvedTargetUserId = canonicalId;

      _battlesSub?.cancel();
      _battlesSub = _repo
          .watchBattlesForUser(canonicalId)
          .listen(
            (battles) {
              _hydrateFromBattles(battles);
            },
            onError: (_) {
              if (mounted && !_isDisposed) {
                setState(() => _isLoading = false);
              }
            },
          );

      await _refreshFromRemote();
    } catch (_) {
      if (mounted && !_isDisposed) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _refreshFromRemote() async {
    final targetId = _resolvedTargetUserId.isNotEmpty
        ? _resolvedTargetUserId
        : widget.userId.trim();
    if (targetId.isEmpty) {
      if (mounted && !_isDisposed) {
        setState(() => _isLoading = false);
      }
      return;
    }

    try {
      final freshBattles = await _repo.getBattlesForUser(
        targetId,
        forceRemote: true,
      );
      if (_isDisposed || !mounted) return;

      await _hydrateFromBattles(freshBattles);
    } catch (_) {
      if (mounted && !_isDisposed) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _hydrateFromBattles(List<BattleChallenge> battles) async {
    final epoch = ++_hydrationEpoch;
    final targetId = _resolvedTargetUserId.isNotEmpty
        ? _resolvedTargetUserId
        : widget.userId.trim();
    final loadedItems = await _repo.buildRealChallengersFromBattles(
      battles: battles,
      targetAuthUserId: targetId,
    );

    if (_isDisposed || !mounted || epoch != _hydrationEpoch) return;

    setState(() {
      _competitors = loadedItems;
      _isLoading = false;
    });

    for (final item in loadedItems) {
      _loadAvatar(item.userId, item.profileUrl);
    }
  }

  Future<void> _loadAvatar(String userId, String? url) async {
    if (url == null ||
        url.trim().isEmpty ||
        _avatarCache.containsKey(userId) ||
        _loadingAvatars.contains(userId)) {
      return;
    }

    _loadingAvatars.add(userId);
    try {
      final validUrl = await _mediaService.getValidAvatarUrl(url);
      if (mounted && !_isDisposed && validUrl != null && validUrl.isNotEmpty) {
        setState(() {
          _avatarCache[userId] = validUrl;
        });
      }
    } finally {
      _loadingAvatars.remove(userId);
    }
  }

  Future<void> _handleCompeteToggle(
    CompetitorChallengerItem item,
    bool isCurrentlyCompeting,
  ) async {
    final provider = _tryCompetitionProvider();
    if (provider == null) return;
    if (_togglingUserIds.contains(item.userId)) return;

    if (isCurrentlyCompeting) {
      final label = item.username.isNotEmpty
          ? '@${item.username}'
          : item.displayName;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Stop Competing?'),
          content: Text(
            'Are you sure you want to remove $label from your competition?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error,
              ),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    } else {
      final targetCount = provider.competitorCount + 1;
      if (!EntitlementGuard.canJoinOrCreateCompetition(
        context: context,
        targetMemberCount: targetCount,
      )) {
        return;
      }
    }

    HapticFeedback.lightImpact();
    setState(() => _togglingUserIds.add(item.userId));

    try {
      final success = isCurrentlyCompeting
          ? await provider.removeCompetitor(item.userId)
          : await provider.addCompetitor(item.userId);

      if (!mounted) return;

      if (success) {
        AppSnackbar.success(
          isCurrentlyCompeting ? 'Competitor Removed' : 'Battle Started!',
          description: isCurrentlyCompeting
              ? '${item.displayName} removed from your competition.'
              : 'You are now competing with ${item.displayName}.',
        );
        await provider.refresh(silent: true);
      } else {
        final err = provider.error ?? '';
        final isQuotaError =
            err.toLowerCase().contains('upgrade') ||
            err.toLowerCase().contains('plan') ||
            err.toLowerCase().contains('limit') ||
            err.toLowerCase().contains('entitlement');
        if (isQuotaError) {
          EntitlementGuard.showPlanUpgrade(
            context,
            currentTier: EntitlementGuard.getEntitlements(context).tier.dbValue,
          );
        } else {
          AppSnackbar.error(
            isCurrentlyCompeting ? 'Failed to Remove' : 'Failed to Add',
            description: err.isNotEmpty ? err : 'Please check your connection.',
          );
        }
      }
    } finally {
      if (mounted && !_isDisposed) {
        setState(() => _togglingUserIds.remove(item.userId));
      }
    }
  }

  void _navigateToProfile(String targetUserId) {
    final cleanId = targetUserId.trim();
    if (cleanId.isEmpty) return;
    final currentUserId = _currentAuthUserId;
    if (currentUserId != null && currentUserId == cleanId) {
      try {
        context.push('/profile');
      } catch (_) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const UserProfileScreen()),
        );
      }
      return;
    }
    try {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': cleanId},
      );
    } catch (_) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => UserProfileScreen(userId: cleanId)),
      );
    }
  }

  String _formatRelativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inDays >= 30) {
      return '${(diff.inDays / 30).floor()}mo ago';
    } else if (diff.inDays >= 7) {
      return '${(diff.inDays / 7).floor()}w ago';
    } else if (diff.inDays > 0) {
      return '${diff.inDays}d ago';
    } else if (diff.inHours > 0) {
      return '${diff.inHours}h ago';
    } else if (diff.inMinutes > 0) {
      return '${diff.inMinutes}m ago';
    }
    return 'just now';
  }

  List<CompetitorChallengerItem> get _filteredCompetitors {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _competitors;
    return _competitors.where((c) {
      return c.displayName.toLowerCase().contains(q) ||
          c.username.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final competitionProvider = _tryCompetitionProvider(listen: true);
    final filtered = _filteredCompetitors;

    return Scaffold(
      appBar: AppBar(title: const Text('Competitors'), centerTitle: true),
      body: _isLoading && _competitors.isEmpty
          ? Center(
              child: FuturisticLoadingIndicator(
                color: theme.colorScheme.primary,
              ),
            )
          : Column(
              children: [
                if (_competitors.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: CustomTextField(
                      controller: _searchController,
                      hint: 'Search competitors...',
                      prefixIcon: Icons.search_rounded,
                      suffixIcon: _searchQuery.isNotEmpty
                          ? Icons.clear_rounded
                          : null,
                      onSuffixIconTap: _searchQuery.isNotEmpty
                          ? () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            }
                          : null,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      fillColor: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(24),
                      showBorder: false,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                Expanded(
                  child: _competitors.isEmpty
                      ? _buildEmptyState(
                          theme,
                          title: _isOwnList
                              ? 'No Competitors Yet'
                              : 'No Competitors',
                          message: _isOwnList
                              ? 'When someone adds you to their competition, they\'ll appear here.'
                              : 'No users have added this person to their competition yet.',
                        )
                      : filtered.isEmpty
                      ? _buildEmptyState(
                          theme,
                          title: 'No Results Found',
                          message: 'No competitors match your search.',
                        )
                      : RefreshIndicator(
                          onRefresh: _refreshFromRemote,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 12,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) =>
                                _buildCompetitorTile(
                                  theme,
                                  filtered[index],
                                  competitionProvider,
                                ),
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildEmptyState(
    ThemeData theme, {
    required String title,
    required String message,
  }) {
    return RefreshIndicator(
      onRefresh: _refreshFromRemote,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.emoji_events_outlined,
                        size: 64,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompetitorTile(
    ThemeData theme,
    CompetitorChallengerItem competitor,
    BattleChallengeProvider? competitionProvider,
  ) {
    final profileUrl = _avatarCache[competitor.userId];
    final currentUserId = _currentAuthUserId;
    final isCurrentUser =
        currentUserId != null &&
        currentUserId.isNotEmpty &&
        (currentUserId == competitor.userId ||
            currentUserId == competitor.profileId);

    final isCompetingWithThem =
        competitionProvider != null &&
        competitionProvider.isCompetingWith(
          competitor.userId,
          targetProfileId: competitor.profileId,
        );
    final isMutual = isCompetingWithThem && _isOwnList;
    final isToggling = _togglingUserIds.contains(competitor.userId);

    ImageProvider? avatarImage;
    if (profileUrl != null && profileUrl.isNotEmpty) {
      if (profileUrl.startsWith('http://') ||
          profileUrl.startsWith('https://')) {
        avatarImage = NetworkImage(profileUrl);
      } else {
        final file = File(profileUrl);
        if (file.existsSync()) {
          avatarImage = FileImage(file);
        }
      }
    }

    final initialChar = competitor.displayName.replaceFirst('@', '').trim();
    final avatarText = initialChar.isNotEmpty
        ? initialChar.substring(0, 1).toUpperCase()
        : '?';

    final metricParts = <String>[];
    if (competitor.averageProgress != null) {
      metricParts.add('${competitor.averageProgress}%');
    }
    if (competitor.totalPoints != null) {
      metricParts.add('${competitor.totalPoints} pts');
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.dividerColor.withValues(alpha: 0.4),
          width: 0.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _navigateToProfile(competitor.userId),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => _navigateToProfile(competitor.userId),
                child: competitor.averageProgress != null
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          AdvancedProgressIndicator(
                            progress: competitor.averageProgress! / 100,
                            size: 52,
                            strokeWidth: 4,
                            labelStyle: ProgressLabelStyle.none,
                            futuristicStyle: false,
                            animated: !MediaQuery.disableAnimationsOf(context),
                            foregroundColor: isMutual
                                ? theme.colorScheme.primary
                                : theme.colorScheme.secondary,
                          ),
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: theme.colorScheme.primaryContainer,
                            backgroundImage: avatarImage,
                            child: avatarImage == null
                                ? Text(
                                    avatarText,
                                    style: TextStyle(
                                      color:
                                          theme.colorScheme.onPrimaryContainer,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  )
                                : null,
                          ),
                        ],
                      )
                    : Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isMutual
                                ? theme.colorScheme.primary
                                : theme.dividerColor,
                            width: isMutual ? 2 : 1,
                          ),
                        ),
                        child: CircleAvatar(
                          radius: 23,
                          backgroundColor: theme.colorScheme.primaryContainer,
                          backgroundImage: avatarImage,
                          child: avatarImage == null
                              ? Text(
                                  avatarText,
                                  style: TextStyle(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                )
                              : null,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            competitor.displayName,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (competitor.isVerified)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(
                              Icons.verified,
                              size: 15,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                      ],
                    ),
                    if (competitor.username.isNotEmpty)
                      Text(
                        '@${competitor.username}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (competitor.addedAt != null ||
                        metricParts.isNotEmpty ||
                        isMutual) ...[
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (competitor.addedAt != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 13,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    'Added ${_formatRelativeTime(competitor.addedAt!)}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          if (metricParts.isNotEmpty)
                            Text(
                              metricParts.join(' · '),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.secondary,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          if (isMutual)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.people_rounded,
                                  size: 12,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    'Mutual',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (competitionProvider != null && !isCurrentUser) ...[
                const SizedBox(width: 8),
                _buildCompeteActionButton(
                  theme,
                  competitor: competitor,
                  isCompeting: isCompetingWithThem,
                  isToggling: isToggling,
                ),
              ] else ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompeteActionButton(
    ThemeData theme, {
    required CompetitorChallengerItem competitor,
    required bool isCompeting,
    required bool isToggling,
  }) {
    final label = isCompeting
        ? 'Competing'
        : (_isOwnList ? 'Compete Back' : 'Compete');

    return InkWell(
      onTap: isToggling
          ? null
          : () => _handleCompeteToggle(competitor, isCompeting),
      borderRadius: BorderRadius.circular(18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 116),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isCompeting
                ? theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.7,
                  )
                : theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isCompeting
                  ? theme.colorScheme.outline.withValues(alpha: 0.6)
                  : theme.colorScheme.primary,
            ),
          ),
          child: isToggling
              ? SizedBox(
                  width: 14,
                  height: 14,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 1.5,
                    color: isCompeting
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onPrimary,
                  ),
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isCompeting ? Icons.check_rounded : Icons.bolt_rounded,
                        size: 14,
                        color: isCompeting
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onPrimary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: isCompeting
                              ? theme.colorScheme.onSurface
                              : theme.colorScheme.onPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
