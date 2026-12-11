// ============================================================
// FILE: lib/user_profile/view_profile/widgets/profile_tab_content.dart
// PURPOSE: Tab content for user profile (Posts, Live, Snapshot)
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/user_profile/view_profile/widgets/profile_grid_post_item.dart';

class ProfileTabContent extends StatefulWidget {
  final String userId;
  final String title;
  final String? tabType;

  const ProfileTabContent({
    super.key,
    required this.userId,
    required this.title,
    this.tabType,
  });

  @override
  State<ProfileTabContent> createState() => _ProfileTabContentState();
}

class _ProfileTabContentState extends State<ProfileTabContent>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadPosts();
    });
  }

  Future<void> _loadPosts() async {
    if (!mounted) return;
    final postProvider = context.read<PostProvider>();
    await postProvider.loadUserPosts(widget.userId);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    return Consumer<PostProvider>(
      builder: (context, postProvider, child) {
        final posts = postProvider.getUserPosts(widget.userId);
        final isLoading = postProvider.isLoadingUserPosts(widget.userId);

        // Filter posts based on tab type
        final filteredPosts = posts.where((post) {
          if (widget.tabType == 'all') {
            return true;
          }

          final postTypeName = post.postType.name.toLowerCase();

          if (widget.tabType == 'posts') {
            return ['image', 'video'].contains(postTypeName);
          }

          if (widget.tabType == 'journey') {
            return [
              'day_task',
              'weekly_task',
              'long_goal',
              'bucket_model',
              'diary_entry',
            ].contains(postTypeName);
          }

          if (widget.tabType == 'custom') {
            return [
              'advertisement',
              'poll',
              'article',
              'text',
            ].contains(postTypeName);
          }

          return true;
        }).toList();

        if (isLoading && filteredPosts.isEmpty) {
          return const Center(child: FuturisticLoadingIndicator());
        }

        if (filteredPosts.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  widget.tabType == 'all'
                      ? Icons.grid_view_rounded
                      : widget.tabType == 'posts'
                      ? Icons.grid_on_rounded
                      : widget.tabType == 'journey'
                      ? Icons.timeline_rounded
                      : Icons.auto_awesome_mosaic_outlined,
                  size: 64,
                  color: theme.colorScheme.outline,
                ),
                const SizedBox(height: 16),
                Text(
                  widget.tabType == 'all'
                      ? 'No posts yet'
                      : 'No ${widget.title.toLowerCase()} yet',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: _loadPosts,
          child: GridView.builder(
            padding: const EdgeInsets.symmetric(vertical: 2),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 2,
              mainAxisSpacing: 2,
            ),
            itemCount: filteredPosts.length,
            itemBuilder: (context, index) {
              final postModel = filteredPosts[index];
              return ProfileGridPostItem(
                post: postModel,
                index: posts.indexOf(postModel),
                userId: widget.userId,
                posts: posts,
                tabType: null,
              );
            },
          ),
        );
      },
    );
  }
}
