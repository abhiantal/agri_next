// ============================================================
// FILE: lib/screens_widgets/profile/user_profile_screen.dart
// Complete Profile Page with Views/Edit capabilities
// ============================================================
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/media_utility/media_display.dart';
import '../../../features/analytics/competition/screens/competitions_list_screen.dart';
import '../../../media_utility/universal_media_service.dart';
import '../../../widgets/logger.dart';
import 'package:time_chart/features/analytics/competition/providers/competition_provider.dart';
import 'package:time_chart/features/analytics/competition/repositories/competitions_repository.dart';
import 'package:time_chart/user_profile/view_profile/widgets/profile_menu.dart';
import 'package:time_chart/user_profile/view_profile/widgets/profile_tab_content.dart';
import 'package:time_chart/user_profile/view_profile/widgets/profile_badge_widget.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/chats/repositories/chat_repository.dart';
import '../bottom_sheets/promoted_communities_bottom_sheet.dart';
import '../../../core/Mode/mode_bottom_sheet.dart';
import '../../../features/social/post/providers/post_provider.dart'; // Add this import
import '../../../../widgets/app_snackbar.dart';

import '../../../features/social/follow/providers/follow_provider.dart';
import '../../../features/chats/widgets/common/user_avatar_cached.dart';
import '../../create_edit_profile/profile_models.dart';
import '../../create_edit_profile/profile_provider.dart';
import '../../create_edit_profile/profile_repository.dart';
import '../../../Authentication/widgets/auth_navigation_helper.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../subscription/services/entitlement_guard.dart';

class UserProfileScreen extends StatefulWidget {
  final String? userId;

  const UserProfileScreen({super.key, this.userId});

  @override
  State<UserProfileScreen> createState() => _ProfileSocialPageState();
}

class _ProfileSocialPageState extends State<UserProfileScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  UserProfile? _profile;
  String? _validAvatarUrl;

  // Stats
  int _followersCount = 0;
  int _followingCount = 0;
  int _postsCount = 0;
  int _competitionsCount = 0;

  // Relationships
  bool _isFollowing = false;
  bool _isCompeting = false;

  // Services
  final UniversalMediaService mediaService = UniversalMediaService();
  Future<String?>? _avatarFuture;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadProfile();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(UserProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId) {
      _loadProfile();
    }
  }

  /// Called when an inherited widget (like a Provider) that this widget depends on changes.
  /// This is the safe place to read context.watch results and mutate state.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isOwnProfile) {
      final providerProfile = context.read<ProfileProvider>().myProfile;
      if (providerProfile != null) {
        // Capture old URL before reassigning _profile
        final oldUrl = _profile?.profileUrl;
        _profile = providerProfile;
        if (_isLoading) _isLoading = false;
        // Reset avatar future only if the avatar URL actually changed
        final newUrl = providerProfile.profileUrl;
        if (newUrl != oldUrl) {
          _avatarFuture = newUrl != null
              ? mediaService.getValidAvatarUrl(newUrl)
              : Future.value(null);
        }
      }
    }
  }

  Future<void> _loadProfile() async {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final userProvider = context.read<ProfileProvider>();
      final followProvider = context.read<FollowProvider>();
      final competitionProvider = context.read<BattleChallengeProvider>();

      try {
        // 1. Load Profile Data First
        UserProfile? profile;
        final currentAuthId = Supabase.instance.client.auth.currentUser?.id;
        final isOwnProfile =
            widget.userId == null ||
            widget.userId!.trim().isEmpty ||
            widget.userId == currentAuthId;

        if (isOwnProfile) {
          // Instant 0ms memory check
          profile = userProvider.myProfile;
          if (profile == null) {
            setState(() => _isLoading = true);
            await userProvider
                .loadMyProfile(forceRefresh: true)
                .timeout(const Duration(seconds: 4), onTimeout: () {});
            profile = userProvider.myProfile;
          }
          // Direct local SQLite fallback if provider still has null
          if (profile == null) {
            try {
              profile = await ProfileRepository().getMyProfile();
            } catch (_) {}
          }
          // Remote Supabase reconciliation if local DB is still reconciling
          if (profile == null) {
            try {
              profile = await ProfileRepository()
                  .getMyProfileWithRemoteCheck(forceRemote: true)
                  .timeout(const Duration(seconds: 5), onTimeout: () => null);
            } catch (_) {}
          }
          // Reliable session fallback so returning user never sees "Profile not found"
          if (profile == null) {
            final uid =
                AuthNavigationHelper.activeUserIdOrCached ??
                Supabase.instance.client.auth.currentUser?.id;
            if (uid != null && uid.isNotEmpty) {
              final authUser = Supabase.instance.client.auth.currentUser;
              final meta = authUser?.userMetadata ?? {};
              final email = authUser?.email ?? '';
              final fallbackName =
                  meta['display_name'] as String? ??
                  meta['full_name'] as String? ??
                  meta['name'] as String? ??
                  (email.isNotEmpty ? email.split('@').first : 'User');
              final fallbackUsername =
                  meta['username'] as String? ??
                  (email.isNotEmpty ? email.split('@').first : 'user');
              profile = UserProfile(
                id: uid,
                userId: uid,
                email: email,
                username: fallbackUsername,
                displayName: fallbackName,
                createdAt: DateTime.now(),
                updatedAt: DateTime.now(),
                onboardingCompleted: true,
              );
            }
          }
        } else {
          setState(() => _isLoading = true);
          final raw = widget.userId!.trim().replaceFirst('@', '');
          profile = await userProvider
              .getProfileById(raw)
              .timeout(const Duration(seconds: 8), onTimeout: () => null);
          profile ??= await userProvider
              .getProfileByUsername(raw)
              .timeout(const Duration(seconds: 8), onTimeout: () => null);
        }

        if (profile == null) {
          if (mounted) {
            setState(() {
              _profile = null;
              _isLoading = false;
            });
          }
          return;
        }

        // Show profile immediately if we have it
        if (mounted) {
          setState(() {
            _profile = profile;
            _isLoading = false;
            final UserProfile p = profile!;
            final stats = p.socialStats;
            _followersCount = stats.followersCount;
            _followingCount = stats.followingCount;
            _postsCount = stats.postsCount;
            _competitionsCount = stats.competitionsCount;
          });
        }

        if (!mounted) return;
        final postProvider = context.read<PostProvider>();

        // 2. Load Stats in Background
        int followers = 0;
        int following = 0;
        int competitions = 0;
        int postCount = 0;
        bool isFollowing = false;
        bool isCompeting = false;
        String? validUrl;

        try {
          final followersFuture = followProvider
              .getFollowersCount(profile.id)
              .timeout(const Duration(seconds: 5), onTimeout: () => 0);
          final followingFuture = followProvider
              .getFollowingCount(profile.id)
              .timeout(const Duration(seconds: 5), onTimeout: () => 0);
          final avatarFuture = profile.profileUrl != null
              ? mediaService
                    .getValidAvatarUrl(profile.profileUrl)
                    .timeout(const Duration(seconds: 5), onTimeout: () => null)
              : Future<String?>.value(null);
          final postCountFuture = postProvider
              .getPostCount(profile.id)
              .timeout(const Duration(seconds: 5), onTimeout: () => 0);

          final results =
              await Future.wait<Object?>([
                followersFuture,
                followingFuture,
                avatarFuture,
                postCountFuture,
              ]).timeout(
                const Duration(seconds: 8),
                onTimeout: () => [0, 0, null, 0],
              );

          logI(
            'Stats loaded - Followers: ${results[0]}, Following: ${results[1]}, Posts: ${results[3]}',
          );

          followers = results[0] as int;
          following = results[1] as int;
          validUrl = results[2] as String?;
          postCount = results[3] as int;

          // Relationship checks
          final currentAuthId =
              Supabase.instance.client.auth.currentUser?.id ??
              userProvider.myProfile?.userId ??
              userProvider.myProfile?.id;

          if (currentAuthId != null &&
              profile.id != currentAuthId &&
              profile.userId != currentAuthId) {
            isFollowing = await followProvider
                .isFollowing(profile.id)
                .timeout(const Duration(seconds: 5), onTimeout: () => false);

            if (!competitionProvider.isInitialized) {
              await competitionProvider
                  .initialize(currentAuthId)
                  .timeout(const Duration(seconds: 5), onTimeout: () {});
            }

            final targetAuthId = profile.userId.isNotEmpty
                ? profile.userId
                : profile.id;
            isCompeting = competitionProvider.isCompetingWith(
              targetAuthId,
              targetProfileId: profile.id,
            );

            try {
              final targetBattles = await BattleChallengeRepository()
                  .getBattlesForUser(targetAuthId, forceRemote: true)
                  .timeout(const Duration(seconds: 5), onTimeout: () => []);
              competitions = BattleChallengeRepository.extractBattlesAddingUser(
                targetBattles,
                targetAuthId,
              ).length;
            } catch (e, s) {
              logE(
                'Error loading target user competition count',
                error: e,
                stackTrace: s,
              );
            }
          } else if (currentAuthId != null &&
              (profile.id == currentAuthId ||
                  profile.userId == currentAuthId)) {
            await competitionProvider
                .initialize(currentAuthId, force: true, silent: true)
                .timeout(const Duration(seconds: 5), onTimeout: () {});
            competitions = competitionProvider.battlingMeCount;
          }
        } catch (e, stackTrace) {
          logE(
            'Error loading profile leaderboard',
            error: e,
            stackTrace: stackTrace,
          );
          // Do not rethrow, just let the profile render with default leaderboard
        }

        if (mounted) {
          setState(() {
            _validAvatarUrl = validUrl;
            if (validUrl != null) _avatarFuture = Future.value(validUrl);
            _followersCount = followers;
            _followingCount = following;
            _competitionsCount = competitions;
            _postsCount = postCount;
            _isFollowing = isFollowing;
            _isCompeting = isCompeting;
          });
        }
      } catch (e, s) {
        logE('Unexpected error in _loadProfile', error: e, stackTrace: s);
        // Safety net: always clear loading state
        if (mounted) {
          setState(() => _isLoading = false);
        }
      }
    });
  }

  bool get _isOwnProfile =>
      widget.userId == null ||
      context.read<ProfileProvider>().isMyProfile(widget.userId!);

  Future<void> _handleFollowToggle() async {
    if (_profile == null) return;
    final userProvider = context.read<ProfileProvider>();
    final followProvider = context.read<FollowProvider>();
    final currentUserId = userProvider.myProfile?.id;

    if (currentUserId == null) return;

    final result = await followProvider.toggleFollow(_profile!.id);

    if (result?.success == true && mounted) {
      setState(() {
        _isFollowing = !_isFollowing;
        _followersCount += _isFollowing ? 1 : -1;
      });
    }
  }

  Future<void> _handleCompetitionToggle() async {
    if (_profile == null) return;
    final userProvider = context.read<ProfileProvider>();
    final competitionProvider = context.read<BattleChallengeProvider>();
    final currentUserId =
        Supabase.instance.client.auth.currentUser?.id ??
        userProvider.myProfile?.userId ??
        userProvider.myProfile?.id;

    if (currentUserId == null) return;

    final targetAuthId = _profile!.userId.isNotEmpty
        ? _profile!.userId
        : _profile!.id;
    final isCurrentlyCompeting =
        competitionProvider.isCompetingWith(
          targetAuthId,
          targetProfileId: _profile!.id,
        ) ||
        _isCompeting;

    bool success = false;
    final targetName = _profile!.displayName;

    if (isCurrentlyCompeting) {
      // "Delete competition" / "Remove competitor" logic
      success = await competitionProvider.removeCompetitor(targetAuthId);
      if (mounted) {
        if (success) {
          AppSnackbar.success(
            'Competitor Removed',
            description: '$targetName is no longer in your battle.',
          );
        } else {
          AppSnackbar.error(
            'Failed to Remove',
            description:
                competitionProvider.error ?? 'Please check your connection.',
          );
        }
      }
    } else {
      // "Create competition" / "Add competitor" logic
      final targetCount = competitionProvider.competitorCount + 1;
      if (!EntitlementGuard.canJoinOrCreateCompetition(
        context: context,
        targetMemberCount: targetCount,
      )) {
        return;
      }

      success = await competitionProvider.addCompetitor(targetAuthId);
      if (mounted) {
        if (success) {
          AppSnackbar.success(
            'Battle Started!',
            description: 'You are now competing with $targetName.',
          );
        } else {
          final err = competitionProvider.error ?? '';
          final isQuotaError =
              err.toLowerCase().contains('upgrade') ||
              err.toLowerCase().contains('plan') ||
              err.toLowerCase().contains('limit') ||
              err.toLowerCase().contains('entitlement');
          if (isQuotaError) {
            EntitlementGuard.showPlanUpgrade(
              context,
              currentTier: EntitlementGuard.getEntitlements(
                context,
              ).tier.dbValue,
            );
          } else {
            AppSnackbar.error(
              'Failed to Add',
              description: err.isNotEmpty
                  ? err
                  : 'Please check your connection.',
            );
          }
        }
      }
    }

    if (success && mounted) {
      await competitionProvider.refresh();
      if (!mounted) return;
      final newStatus = competitionProvider.isCompetingWith(
        targetAuthId,
        targetProfileId: _profile!.id,
      );
      setState(() {
        _isCompeting = newStatus;
        if (newStatus) {
          _competitionsCount++;
        } else {
          _competitionsCount = _competitionsCount > 0
              ? _competitionsCount - 1
              : 0;
        }
      });
    }
  }

  /// Starts a one-on-one chat with the user
  Future<void> _startChat() async {
    if (_profile == null) return;

    if (!_profile!.openToChat) {
      AppSnackbar.info(
        title: 'Direct Chats Disabled',
        message: '${_profile!.displayName} has turned off 1:1 direct chats.',
      );
      return;
    }

    try {
      final chatRepo = ChatRepository();
      final targetUserId = _profile!.userId.isNotEmpty
          ? _profile!.userId
          : _profile!.id;
      final result = await chatRepo.getOrCreateDirectChat(targetUserId);
      if (result.success && result.data != null && mounted) {
        context.pushNamed(
          'chatConversationScreen',
          pathParameters: {'chatId': result.data!},
        );
      } else {
        throw Exception(result.error ?? 'Unknown error');
      }
    } catch (e, s) {
      logE('Error starting chat', error: e, stackTrace: s);
      if (mounted) {
        final errStr = e.toString().toLowerCase();
        if (errStr.contains('not open') || errStr.contains('disabled')) {
          AppSnackbar.info(
            title: 'Chats Disabled',
            message: '${_profile!.displayName} has direct chats turned off.',
          );
        } else {
          AppSnackbar.error(
            'Failed to start chat',
            description: 'Please try again later.',
          );
        }
      }
    }
  }

  /// Opens the user's widgets preview(s) in a beautiful carousel or directly opens preview if only 1 community
  void _openCommunities() {
    final ids = _profile?.promotedCommunityIds ?? [];
    if (ids.isEmpty) return;

    if (ids.length == 1) {
      context.pushNamed(
        'communityPreviewScreen',
        pathParameters: {'communityId': ids.first},
      );
      return;
    }

    PromotedCommunitiesBottomSheet.show(context, communityIds: ids);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Safely read the provider — no state mutation inside build()
    // (Watching is fine; _profile is updated via didChangeDependencies below)
    if (_isOwnProfile) {
      context.watch<ProfileProvider>(); // subscribe for rebuilds only
    }

    return Scaffold(
      body: _isLoading
          ? const Center(child: FuturisticLoadingIndicator())
          : _profile == null
          ? _buildErrorState(theme)
          : _buildProfileContent(theme),
    );
  }

  Widget _buildErrorState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _buildDebugInfo(theme),
          Icon(Icons.error_outline, size: 64, color: theme.colorScheme.error),
          const SizedBox(height: 16),
          Text('Profile not found', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Unable to load profile information',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _loadProfile,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileContent(ThemeData theme) {
    return RefreshIndicator(
      onRefresh: _loadProfile,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            _buildProfileAppBar(theme),
            _buildProfileInfoSliver(theme),
            _buildTabBarSliver(theme),
          ];
        },
        body: _buildTabContent(theme),
      ),
    );
  }

  /// Pinned App Bar
  Widget _buildProfileAppBar(ThemeData theme) {
    return SliverAppBar(
      pinned: true,
      floating: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: theme.colorScheme.surface,
      surfaceTintColor: theme.colorScheme.surface,
      titleSpacing: 0,
      // Custom leading for non-own profile to match "Other" style
      leading: !_isOwnProfile
          ? IconButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.goNamed('socialNav');
                }
              },
              icon: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 18,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            )
          : null, // Default back button

      title: Row(
        children: [
          // Add spacing if using default leading or no leading
          if (_isOwnProfile) const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _profile!.displayName,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        '@${_profile!.username}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        // Community Button (Promoted Communities)
        if (_profile!.promotedCommunityIds != null &&
            _profile!.promotedCommunityIds!.isNotEmpty)
          IconButton(
            onPressed: _openCommunities,
            tooltip: 'View Communities',
            icon: Icon(Icons.groups_outlined, color: theme.colorScheme.primary),
          ),
        if (_isOwnProfile)
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Customize App',
            onPressed: () {
              // This is the static method we created in ModeBottomSheet
              ModeBottomSheet.show(context);
            },
          ),

        // Reuse the already-resolved avatar future — never create a new one in build()
        FutureBuilder<String?>(
          future: _avatarFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ProfileMenu(
                profile: _profile!,
                isOwnProfile: _isOwnProfile,
                validAvatarUrl: _validAvatarUrl,
              );
            }
            return ProfileMenu(
              profile: _profile!,
              isOwnProfile: _isOwnProfile,
              validAvatarUrl: snapshot.data ?? _validAvatarUrl,
            );
          },
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  /// Profile Info as a scrollable box
  Widget _buildProfileInfoSliver(ThemeData theme) {
    return SliverToBoxAdapter(
      child: Container(
        color: theme.colorScheme.surface,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile Picture & Info Row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Profile Picture
                _buildProfilePicture(theme),
                const SizedBox(width: 16),

                // Profile Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Location & Organization
                      if (_profile?.address != null ||
                          _profile?.organizationName != null ||
                          _profile?.organizationRole != null)
                        _buildLocationRow(theme),

                      // About
                      if (_profile?.about != null &&
                          _profile!.about!.isNotEmpty)
                        _buildAboutRow(theme),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Stats Row
            _buildStatsRow(theme),

            // Action Buttons
            if (!_isOwnProfile) ...[
              const SizedBox(height: 16),
              _buildActionButtons(theme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(ThemeData theme) {
    final competitionProvider = context.watch<BattleChallengeProvider>();
    final targetAuthId = _profile?.userId.isNotEmpty == true
        ? _profile!.userId
        : (_profile?.id ?? '');
    final bool isActuallyCompeting =
        _profile != null &&
        !_isOwnProfile &&
        competitionProvider.isCompetingWith(
          targetAuthId,
          targetProfileId: _profile?.id,
        );
    final effectiveIsCompeting = isActuallyCompeting || _isCompeting;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton(
                onPressed: _handleFollowToggle,
                style: FilledButton.styleFrom(
                  backgroundColor: _isFollowing
                      ? theme.colorScheme.surfaceContainerHighest
                      : theme.colorScheme.primary,
                  foregroundColor: _isFollowing
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.onPrimary,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(_isFollowing ? 'Following' : 'Follow'),
                ),
              ),
            ),
            if (!_isOwnProfile) ...[
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: _startChat,
                  icon: Icon(
                    _profile?.openToChat == false
                        ? Icons.lock_outline_rounded
                        : Icons.chat_bubble_outline_rounded,
                    size: 18,
                  ),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _profile?.openToChat == false ? 'Chats Off' : 'Message',
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: _handleCompetitionToggle,
            style: OutlinedButton.styleFrom(
              side: BorderSide(
                color: effectiveIsCompeting
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outline,
              ),
              backgroundColor: effectiveIsCompeting
                  ? theme.colorScheme.primaryContainer.withValues(alpha: 0.1)
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                effectiveIsCompeting ? 'Remove Competitor' : 'Battle / Compete',
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Location and Organization / Headline Row
  Widget _buildLocationRow(ThemeData theme) {
    final hasAddress =
        _profile?.address != null && _profile!.address!.trim().isNotEmpty;
    final hasOrg =
        _profile?.organizationName != null &&
        _profile!.organizationName!.trim().isNotEmpty;
    final hasRole =
        _profile?.organizationRole != null &&
        _profile!.organizationRole!.trim().isNotEmpty;

    // Secondary label (Org name, or Role, or Status)
    String? secondaryText;
    IconData secondaryIcon = Icons.business_outlined;

    if (hasOrg) {
      secondaryText = _profile!.organizationName!;
      secondaryIcon = Icons.business_outlined;
    } else if (hasRole) {
      secondaryText = _profile!.organizationRole!;
      secondaryIcon = Icons.badge_outlined;
    } else if (_profile?.isFreelancer == true) {
      secondaryText = 'Freelancer';
      secondaryIcon = Icons.work_outline_rounded;
    } else if (_profile?.isCreator == true) {
      secondaryText = 'Solo Creator';
      secondaryIcon = Icons.rocket_launch_rounded;
    } else if (_profile?.isStudent == true) {
      secondaryText = 'Student';
      secondaryIcon = Icons.school_rounded;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          if (hasAddress) ...[
            Icon(
              Icons.location_on_outlined,
              color: theme.colorScheme.primary,
              size: 16,
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                _profile!.address!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ],
          if (hasAddress && secondaryText != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                '•',
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          if (secondaryText != null) ...[
            Icon(secondaryIcon, color: theme.colorScheme.primary, size: 16),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                secondaryText,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// About Row
  Widget _buildAboutRow(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.help_outline_rounded,
            color: theme.colorScheme.primary,
            size: 16,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              _profile!.about!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 3,
            ),
          ),
        ],
      ),
    );
  }

  /// Stats Row - Horizontal layout
  Widget _buildStatsRow(ThemeData theme) {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id ?? '';
    final compProvider = context.watch<BattleChallengeProvider>();
    final displayedComps = (_isOwnProfile && compProvider.isInitialized)
        ? compProvider.battlingMeCount
        : _competitionsCount;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildStatItem(
              theme,
              _followersCount.toString(),
              'Followers',
              onTap: () {
                if (_profile != null) {
                  context.pushNamed(
                    'followersScreen',
                    pathParameters: {'userId': _profile!.id},
                    extra: {'currentUserId': currentUserId},
                  );
                }
              },
            ),
          ),
          _buildDivider(theme),
          Expanded(
            child: _buildStatItem(
              theme,
              _followingCount.toString(),
              'Following',
              onTap: () {
                if (_profile != null) {
                  context.pushNamed(
                    'followingScreen',
                    pathParameters: {'userId': _profile!.id},
                    extra: {'currentUserId': currentUserId},
                  );
                }
              },
            ),
          ),
          _buildDivider(theme),
          Expanded(
            child: _buildStatItem(
              theme,
              displayedComps.toString(),
              'Competitions',
              onTap: () async {
                if (_profile != null) {
                  final targetAuthId = _profile!.userId.isNotEmpty
                      ? _profile!.userId
                      : _profile!.id;
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CompetitionsListScreen(
                        userId: targetAuthId,
                        isOwnProfile: _isOwnProfile,
                      ),
                    ),
                  );
                  if (mounted) {
                    final compProvider = context
                        .read<BattleChallengeProvider>();
                    if (_isOwnProfile) {
                      compProvider.refresh(silent: true).ignore();
                    } else {
                      final targetBattles = await BattleChallengeRepository()
                          .getBattlesForUser(targetAuthId, forceRemote: true)
                          .timeout(
                            const Duration(seconds: 5),
                            onTimeout: () => [],
                          );
                      if (mounted) {
                        setState(() {
                          _competitionsCount =
                              BattleChallengeRepository.extractBattlesAddingUser(
                                targetBattles,
                                targetAuthId,
                              ).length;
                        });
                      }
                    }
                  }
                }
              },
            ),
          ),
          _buildDivider(theme),
          Expanded(
            child: _buildStatItemWithStream(
              theme,
              context.read<PostProvider>().watchPostCount(_profile!.id),
              _postsCount.toString(),
              'Posts',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider(ThemeData theme) {
    return Container(
      height: 40,
      width: 1,
      color: theme.colorScheme.outlineVariant,
    );
  }

  Widget _buildStatItem(
    ThemeData theme,
    String value,
    String label, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItemWithStream(
    ThemeData theme,
    Stream<int> stream,
    String fallbackValue,
    String label, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StreamBuilder<int>(
              stream: stream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      fallbackValue,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                final val = snapshot.hasData
                    ? (snapshot.data as int).toString()
                    : fallbackValue;
                return FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    val,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                );
              },
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfilePicture(ThemeData theme) {
    // Lazily create the avatar future only once (not on each rebuild)
    _avatarFuture ??= _profile?.profileUrl != null
        ? mediaService.getValidAvatarUrl(_profile!.profileUrl)
        : Future.value(null);

    // Determine follow relationship category if viewing another user's profile
    UserFollowCategory followCategory = UserFollowCategory.none;
    if (!_isOwnProfile && _profile != null) {
      final followProvider = context.watch<FollowProvider>();
      final buttonState = followProvider.getButtonState(_profile!.id);
      followCategory = UserFollowCategory.fromStatusCheck(
        iFollow: buttonState.isFollowing || _isFollowing,
        theyFollow: buttonState.theyFollow,
        isMutual:
            buttonState.isMutual ||
            (buttonState.theyFollow &&
                (_isFollowing || buttonState.isFollowing)),
      );
    }

    BoxDecoration decoration;
    if (followCategory == UserFollowCategory.mutual) {
      decoration = BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF00E5FF), Color(0xFF10B981)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10B981).withValues(alpha: 0.35),
            blurRadius: 14,
            spreadRadius: 2,
          ),
        ],
      );
    } else if (followCategory == UserFollowCategory.following) {
      decoration = BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF06B6D4), width: 3.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF06B6D4).withValues(alpha: 0.3),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      );
    } else if (followCategory == UserFollowCategory.follower) {
      decoration = BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFA855F7), width: 3.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFA855F7).withValues(alpha: 0.3),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      );
    } else {
      decoration = BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.35),
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      );
    }

    return Hero(
      tag: 'profile_${_profile!.id}',
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            width: 95,
            height: 95,
            padding: const EdgeInsets.all(3),
            decoration: decoration,
            child: FutureBuilder<String?>(
              future: _avatarFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return CircleAvatar(
                    radius: 47.5,
                    backgroundColor: theme.colorScheme.primaryContainer,
                    child: Icon(
                      Icons.person,
                      size: 50,
                      color: theme.colorScheme.primary,
                    ),
                  );
                }
                final effectiveUrl = snapshot.data ?? _validAvatarUrl;

                if (effectiveUrl != null) {
                  return ClipOval(
                    child: EnhancedMediaDisplay(
                      mediaFiles: [
                        EnhancedMediaFile.fromUrl(
                          id: 'avatar',
                          url: effectiveUrl,
                        ),
                      ],
                      config: const MediaDisplayConfig(
                        layoutMode: MediaLayoutMode.single,
                        mediaBucket: MediaBucket.userAvatars,
                        showDate: false,
                        showFileName: false,
                        showFileSize: false,
                        allowDelete: false,
                        allowFullScreen: false,
                        enableAnimations: false,
                        borderRadius: 0,
                        transparentBackground: true,
                        maxHeight: 95,
                      ),
                    ),
                  );
                }

                // Fallback icon
                return CircleAvatar(
                  radius: 47.5,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    Icons.person,
                    size: 50,
                    color: theme.colorScheme.primary,
                  ),
                );
              },
            ),
          ),
          if (followCategory != UserFollowCategory.none &&
              followCategory != UserFollowCategory.other)
            Positioned(
              bottom: -6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: followCategory.primaryColor,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: followCategory.primaryColor.withValues(alpha: 0.4),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  followCategory.label,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),

          // Profile Badge Emblem at bottom-right corner of avatar
          Positioned(
            bottom: 0,
            right: 0,
            child: buildProfileBadgeIcon(
              _profile!,
              size: 26,
              isAvatar: true,
              context: context,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDebugInfo(ThemeData theme) {
    if (!kDebugMode) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        border: Border.all(color: Colors.red),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '🐛 DEBUG INFO',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const Divider(),
          Text(
            'Profile URL: ${_profile?.profileUrl ?? "NULL"}',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            'Username: ${_profile?.username ?? "NULL"}',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            'Email: ${_profile?.email ?? "NULL"}',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            'Org Name: ${_profile?.organizationName ?? "NULL"}',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            'About: ${_profile?.about ?? "NULL"}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  /// TabBar as Sliver
  Widget _buildTabBarSliver(ThemeData theme) {
    return SliverPersistentHeader(
      pinned: true,
      delegate: _SliverTabBarDelegate(
        TabBar(
          controller: _tabController,
          labelColor: theme.colorScheme.primary,
          unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
          indicatorColor: theme.colorScheme.primary,
          indicatorWeight: 3,
          indicatorSize: TabBarIndicatorSize.label,
          dividerColor: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          labelStyle: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: theme.textTheme.labelMedium,
          tabs: const [
            Tab(icon: Icon(Icons.grid_view_rounded, size: 22), text: 'All'),
            Tab(icon: Icon(Icons.grid_on_rounded, size: 22), text: 'Posts'),
            Tab(icon: Icon(Icons.timeline_rounded, size: 22), text: 'Journey'),
            Tab(
              icon: Icon(Icons.auto_awesome_mosaic_outlined, size: 22),
              text: 'Custom',
            ),
          ],
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
      ),
    );
  }

  Widget _buildTabContent(ThemeData theme) {
    final effectiveUserId = _profile!.userId.isNotEmpty
        ? _profile!.userId
        : _profile!.id;
    return TabBarView(
      controller: _tabController,
      children: [
        ProfileTabContent(
          userId: effectiveUserId,
          title: 'All',
          tabType: 'all',
        ),
        ProfileTabContent(
          userId: effectiveUserId,
          title: 'Posts',
          tabType: 'posts',
        ),
        ProfileTabContent(
          userId: effectiveUserId,
          title: 'Journey',
          tabType: 'journey',
        ),
        ProfileTabContent(
          userId: effectiveUserId,
          title: 'Custom',
          tabType: 'custom',
        ),
      ],
    );
  }
}

/// Custom delegate for pinned TabBar
class _SliverTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final Color backgroundColor;

  _SliverTabBarDelegate(this.tabBar, {required this.backgroundColor});

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(color: backgroundColor, child: tabBar);
  }

  @override
  bool shouldRebuild(_SliverTabBarDelegate oldDelegate) {
    return tabBar != oldDelegate.tabBar ||
        backgroundColor != oldDelegate.backgroundColor;
  }
}
