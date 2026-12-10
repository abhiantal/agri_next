// ============================================================
// FILE: lib/features/social/stories/widgets/stories_tray.dart
// PURPOSE: Top Stories Tray for FeedScreen with glowing Proof-of-Action rings
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_models.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import '../models/action_story_model.dart';
import '../repositories/action_story_repository.dart';
import '../screens/story_viewer_screen.dart';
import '../../create_post/screens/create_post_screen.dart';
import 'package:time_chart/widgets/logger.dart';

class StoriesTray extends StatefulWidget {
  final String currentUserId;
  final List<UserStoryGroup>? storyGroups;

  const StoriesTray({super.key, required this.currentUserId, this.storyGroups});

  @override
  State<StoriesTray> createState() => _StoriesTrayState();
}

class _StoriesTrayState extends State<StoriesTray> {
  String? _localProfileUrl;
  String? _localDisplayName;
  List<UserStoryGroup> _groups = [];
  StreamSubscription? _subscription;

  @override
  void initState() {
    super.initState();
    _fetchLocalProfile();
    _loadAndSubscribe();
  }

  void _loadAndSubscribe() {
    _subscription?.cancel();
    final authUser = SupabaseService().tryClient?.auth.currentUser;
    final psUid = PowerSyncService().currentUserId;
    final effectiveUid = widget.currentUserId.isNotEmpty
        ? widget.currentUserId
        : (authUser?.id ?? psUid ?? '');

    // 1. Check in-memory cached groups immediately
    final cached = ActionStoryRepository().cachedStoryGroups;
    if (cached.isNotEmpty) {
      _groups = cached;
    }

    // 2. Immediate direct fetch (combines SQLite + Supabase)
    ActionStoryRepository()
        .fetchActiveStoryGroups(effectiveUid)
        .then((loaded) {
          if (mounted && loaded.isNotEmpty) {
            setState(() {
              _groups = loaded;
            });
          }
        })
        .catchError((err) {
          logW('StoriesTray initial fetch warning: $err');
        });

    // 3. Listen to stream for real-time updates
    _subscription = ActionStoryRepository()
        .watchActiveStoryGroups(effectiveUid)
        .listen(
          (newGroups) {
            if (mounted) {
              setState(() {
                _groups = newGroups;
              });
            }
          },
          onError: (err) {
            logW('StoriesTray stream warning: $err');
          },
        );
  }

  @override
  void didUpdateWidget(covariant StoriesTray oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserId != widget.currentUserId) {
      _fetchLocalProfile();
      _loadAndSubscribe();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _fetchLocalProfile() async {
    try {
      final uid = widget.currentUserId.isNotEmpty
          ? widget.currentUserId
          : SupabaseService().tryClient?.auth.currentUser?.id;
      if (uid == null || uid.isEmpty) return;

      if (!PowerSyncService().isReady) {
        await PowerSyncService().waitForReady();
      }
      final row = await PowerSyncService().db.getOptional(
        'SELECT profile_url, display_name, username FROM user_profiles WHERE user_id = ? OR id = ? LIMIT 1',
        [uid, uid],
      );
      if (row != null && mounted) {
        setState(() {
          _localProfileUrl = row['profile_url'] as String?;
          _localDisplayName =
              (row['display_name'] ?? row['username']) as String?;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Resolve current user profile for "Your Story" circle
    UserProfile? profile;
    try {
      final profileProvider = Provider.of<ProfileProvider?>(context);
      profile = profileProvider?.currentProfile ?? profileProvider?.myProfile;
    } catch (_) {}

    final authUser = Supabase.instance.client.auth.currentUser;
    final psUid = PowerSyncService().currentUserId;
    final profileUid = profile?.userId;

    final avatarUrl =
        profile?.profileUrl ??
        _localProfileUrl ??
        authUser?.userMetadata?['avatar_url'] as String? ??
        authUser?.userMetadata?['picture'] as String?;

    final displayName =
        profile?.displayName ??
        profile?.username ??
        _localDisplayName ??
        authUser?.userMetadata?['full_name'] as String? ??
        authUser?.userMetadata?['name'] as String? ??
        'You';

    final effectiveUid = widget.currentUserId.isNotEmpty
        ? widget.currentUserId
        : (authUser?.id ?? psUid ?? profileUid ?? '');

    // If externally provided, render static groups; otherwise render state groups
    final groupsToRender = widget.storyGroups ?? _groups;

    return _buildTrayContainer(
      context: context,
      theme: theme,
      isDark: isDark,
      avatarUrl: avatarUrl,
      displayName: displayName,
      effectiveUid: effectiveUid,
      groups: groupsToRender,
    );
  }

  Widget _buildTrayContainer({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required String? avatarUrl,
    required String displayName,
    required String effectiveUid,
    required List<UserStoryGroup> groups,
  }) {
    final authUser = Supabase.instance.client.auth.currentUser;
    final psUid = PowerSyncService().currentUserId;
    UserProfile? profile;
    try {
      final profileProvider = Provider.of<ProfileProvider?>(
        context,
        listen: false,
      );
      profile = profileProvider?.currentProfile ?? profileProvider?.myProfile;
    } catch (_) {}
    final profileUid = profile?.userId;

    final myUids = {
      if (effectiveUid.isNotEmpty) effectiveUid,
      if (authUser != null && authUser.id.isNotEmpty) authUser.id,
      if (psUid != null && psUid.isNotEmpty) psUid,
      if (profileUid != null && profileUid.isNotEmpty) profileUid,
    };

    bool isMyGroup(UserStoryGroup g) {
      if (g.isCurrentUser) return true;
      return myUids.contains(g.userId);
    }

    // Separate current user's group from others to avoid duplicates
    final myGroup =
        groups.where(isMyGroup).firstOrNull ??
        (groups.isNotEmpty && myUids.isEmpty ? groups.first : null);
    final otherGroups = groups.where((g) => g != myGroup).toList();

    final allActiveGroups = [
      if (myGroup != null && myGroup.stories.isNotEmpty) myGroup,
      ...otherGroups,
    ];

    void openStoryCreator() {
      HapticFeedback.lightImpact();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CreatePostScreen(
            currentUserId: effectiveUid,
            initialFormatMode: SocialFormatMode.story,
          ),
        ),
      );
    }

    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final trayHeight = 112.0 + ((textScale - 1.0).clamp(0.0, 0.8) * 32.0);
    return Container(
      height: trayHeight,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          bottom: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: otherGroups.length + 1, // +1 for "Your Story"
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildAddStoryButton(
              context: context,
              theme: theme,
              isDark: isDark,
              avatarUrl: avatarUrl,
              displayName: displayName,
              myGroup: myGroup,
              allActiveGroups: allActiveGroups,
              onAddStory: openStoryCreator,
            );
          }

          final group = otherGroups[index - 1];
          final initialGroupIdx = myGroup != null && myGroup.stories.isNotEmpty
              ? index
              : index - 1;

          return _buildStoryBubble(
            context,
            group,
            initialGroupIdx,
            allActiveGroups,
            isDark,
          );
        },
      ),
    );
  }

  Widget _buildAddStoryButton({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required String? avatarUrl,
    required String displayName,
    required UserStoryGroup? myGroup,
    required List<UserStoryGroup> allActiveGroups,
    required VoidCallback onAddStory,
  }) {
    final hasActiveStories = myGroup != null && myGroup.stories.isNotEmpty;
    final hasUnseen = hasActiveStories && myGroup.hasUnseenStories;

    return Container(
      width: 74,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              GestureDetector(
                onTap: () {
                  HapticFeedback.lightImpact();
                  if (hasActiveStories) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => StoryViewerScreen(
                          storyGroups: allActiveGroups,
                          initialGroupIndex: 0,
                        ),
                      ),
                    );
                  } else {
                    onAddStory();
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: hasActiveStories
                        ? (hasUnseen
                              ? const LinearGradient(
                                  colors: [
                                    Color(0xFFF59E0B),
                                    Color(0xFFEC4899),
                                    Color(0xFF8B5CF6),
                                    Color(0xFF3B82F6),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : LinearGradient(
                                  colors: [
                                    isDark ? Colors.white24 : Colors.black26,
                                    isDark ? Colors.white12 : Colors.black12,
                                  ],
                                ))
                        : null,
                    border: !hasActiveStories
                        ? Border.all(
                            color: isDark ? Colors.white24 : Colors.black12,
                            width: 1.5,
                          )
                        : null,
                  ),
                  child: Container(
                    padding: hasActiveStories
                        ? const EdgeInsets.all(2)
                        : EdgeInsets.zero,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark ? const Color(0xFF0F172A) : Colors.white,
                    ),
                    child: ClipOval(
                      child: UserAvatarCached(
                        imageUrl: avatarUrl,
                        name: displayName,
                        size: hasActiveStories ? 52 : 56,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    onAddStory();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(3.5),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)],
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.scaffoldBackgroundColor,
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.add_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Your Story',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildStoryBubble(
    BuildContext context,
    UserStoryGroup group,
    int groupIndex,
    List<UserStoryGroup> allGroups,
    bool isDark,
  ) {
    final hasUnseen = group.hasUnseenStories;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StoryViewerScreen(
              storyGroups: allGroups,
              initialGroupIndex: groupIndex,
            ),
          ),
        );
      },
      child: Container(
        width: 74,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          children: [
            // Glowing Story Ring
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: hasUnseen
                    ? const LinearGradient(
                        colors: [
                          Color(0xFFF59E0B),
                          Color(0xFFEC4899),
                          Color(0xFF8B5CF6),
                          Color(0xFF3B82F6),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : LinearGradient(
                        colors: [
                          isDark ? Colors.white24 : Colors.black26,
                          isDark ? Colors.white12 : Colors.black12,
                        ],
                      ),
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                ),
                child: UserAvatarCached(
                  imageUrl: group.avatarUrl,
                  name: group.displayName,
                  size: 52,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              group.displayName,
              style: TextStyle(
                fontSize: 11,
                fontWeight: hasUnseen ? FontWeight.bold : FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
