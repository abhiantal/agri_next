// lib/features/social/views/screens/recent_viewers_screen.dart
import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:agri_next/features/social/views/models/post_views_model.dart';
import 'package:agri_next/features/social/views/providers/post_view_provider.dart';
import 'package:agri_next/features/social/views/widgets/analytics_chart.dart';
import 'package:agri_next/widgets/error_handler.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart' hide AppSnackbar, FuturisticLoadingIndicator, ResponsiveContext, logE, logI, logW, logD;
import 'package:agri_next/widgets/logger.dart';
import 'package:agri_next/widgets/app_snackbar.dart';

class RecentViewersScreen extends StatefulWidget {
  final String postId;
  final String postOwnerId;
  final String currentUserId;
  final bool isBottomSheet;

  const RecentViewersScreen({
    super.key,
    required this.postId,
    required this.postOwnerId,
    required this.currentUserId,
    this.isBottomSheet = false,
  });

  @override
  State<RecentViewersScreen> createState() => _RecentViewersScreenState();
}

class _RecentViewersScreenState extends State<RecentViewersScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late TabController _tabController;
  final ScrollController _scrollController = ScrollController();
  final Map<String, String?> _avatarCache = {};
  bool _isLoading = false;
  bool _isOwner = false;
  String _filterTimeRange = 'all';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _isOwner = widget.postOwnerId == widget.currentUserId;
    _tabController = TabController(length: _isOwner ? 3 : 1, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadViewers();
    });

    _scrollController.addListener(_onScroll);
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 500) {
      _loadMoreViewers();
    }
  }

  void _onSearchChanged() {
    setState(() => _searchQuery = _searchController.text.toLowerCase());
  }

  Future<void> _loadViewers() async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    try {
      await context.read<PostViewProvider>().loadStoryViewers(
        storyId: widget.postId,
      );

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      logE('Error loading viewers', error: e);
      if (mounted) {
        setState(() => _isLoading = false);
        ErrorHandler.showErrorSnackbar('Failed to load viewers');
      }
    }
  }

  Future<void> _loadMoreViewers() async {
    if (_isLoading) return;

    try {
      await context.read<PostViewProvider>().loadMoreStoryViewers(
        widget.postId,
      );
    } catch (e) {
      logE('Error loading more viewers', error: e);
    }
  }

  Future<void> _loadAvatar(String userId, String? url) async {
    if (url == null || _avatarCache.containsKey(userId)) return;

    try {
      final validUrl = await mediaService.getValidSignedUrl(url);
      if (mounted) {
        setState(() {
          _avatarCache[userId] = validUrl;
        });
      }
    } catch (e) {
      logE('Error loading avatar', error: e);
    }
  }

  List<StoryViewer> _getFilteredViewers(List<StoryViewer> viewers) {
    List<StoryViewer> filtered = viewers;

    // Apply time filter
    if (_filterTimeRange != 'all' && _isOwner) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final weekAgo = now.subtract(const Duration(days: 7));
      final monthAgo = now.subtract(const Duration(days: 30));

      filtered = filtered.where((v) {
        switch (_filterTimeRange) {
          case 'today':
            return v.viewedAt.isAfter(today);
          case 'week':
            return v.viewedAt.isAfter(weekAgo);
          case 'month':
            return v.viewedAt.isAfter(monthAgo);
          default:
            return true;
        }
      }).toList();
    }

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      filtered = filtered
          .where(
            (v) =>
                v.viewerUsername.toLowerCase().contains(_searchQuery) ||
                (v.viewerDisplayName?.toLowerCase().contains(_searchQuery) ??
                    false),
          )
          .toList();
    }

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final provider = context.watch<PostViewProvider>();
    final viewersList = provider.getStoryViewers(widget.postId);

    if (widget.isBottomSheet) {
      return _buildBottomSheet(theme, viewersList);
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        title: Text(_isOwner ? 'Recent Viewers' : 'Viewers'),
        centerTitle: true,
        elevation: 0,
        actions: [
          if (_isOwner)
            PopupMenuButton<String>(
              icon: const Icon(Icons.filter_list),
              onSelected: (value) {
                setState(() => _filterTimeRange = value);
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'all',
                  child: Row(
                    children: [
                      if (_filterTimeRange == 'all')
                        Icon(
                          Icons.check,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      SizedBox(width: _filterTimeRange == 'all' ? 8 : 18),
                      const Text('All Time'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'today',
                  child: Row(
                    children: [
                      if (_filterTimeRange == 'today')
                        Icon(
                          Icons.check,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      SizedBox(width: _filterTimeRange == 'today' ? 8 : 18),
                      const Text('Today'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'week',
                  child: Row(
                    children: [
                      if (_filterTimeRange == 'week')
                        Icon(
                          Icons.check,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      SizedBox(width: _filterTimeRange == 'week' ? 8 : 18),
                      const Text('This Week'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'month',
                  child: Row(
                    children: [
                      if (_filterTimeRange == 'month')
                        Icon(
                          Icons.check,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      SizedBox(width: _filterTimeRange == 'month' ? 8 : 18),
                      const Text('This Month'),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: viewersList == null || viewersList.viewers.isEmpty
          ? _buildEmptyState(theme)
          : Column(
              children: [
                // Search Bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search viewers...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: theme.colorScheme.primary,
                          width: 2,
                        ),
                      ),
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),

                // Stats Bar
                if (viewersList.viewers.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.colorScheme.outline.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildStatItem(
                            theme,
                            viewersList.viewerCountText,
                            'Total',
                            Icons.people,
                          ),
                          _buildStatItem(
                            theme,
                            viewersList.formattedCount,
                            'Displayed',
                            Icons.visibility,
                          ),
                          if (viewersList.hasMore)
                            _buildStatItem(
                              theme,
                              'Load more',
                              'Available',
                              Icons.expand_more,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],

                // Viewers List
                Expanded(child: _buildViewersList(theme, viewersList)),
              ],
            ),
    );
  }

  Widget _buildBottomSheet(
    ThemeData theme,
    StoryViewersListModel? viewersList,
  ) {
    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, sheetController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            color: theme.scaffoldBackgroundColor,
            child: NotificationListener<ScrollNotification>(
              onNotification: (ScrollNotification scrollInfo) {
                if (scrollInfo.metrics.extentAfter < 500) {
                  _loadMoreViewers();
                }
                return false;
              },
              child: CustomScrollView(
                controller: sheetController,
                slivers: [
                  // Handle
                  SliverToBoxAdapter(
                    child: Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 4),
                        height: 4,
                        width: 40,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.3,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),

                  // Header
                  SliverAppBar(
                    automaticallyImplyLeading: false,
                    title: Text(_isOwner ? 'Recent Viewers' : 'Viewers'),
                    centerTitle: true,
                    pinned: true,
                    elevation: 0,
                    actions: [
                      if (viewersList != null)
                        Center(
                          child: Container(
                            margin: const EdgeInsets.only(right: 16),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.1,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              viewersList.formattedCount,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),

                  // Search Bar
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search viewers...',
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Content
                  if (viewersList == null || viewersList.viewers.isEmpty)
                    SliverFillRemaining(child: _buildEmptyState(theme))
                  else
                    _buildViewersSliverList(theme, viewersList),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildViewersSliverList(
    ThemeData theme,
    StoryViewersListModel viewersList,
  ) {
    final filteredViewers = _getFilteredViewers(viewersList.viewers);

    if (filteredViewers.isEmpty) {
      return SliverFillRemaining(
        child: Center(
          child: AnalyticsEmptyState(
            title: 'No viewers found',
            description: _searchQuery.isNotEmpty
                ? 'Try searching for a different username'
                : 'No viewers match this filter',
            icon: Icons.person_search,
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.all(12),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          if (index == filteredViewers.length) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(
                      theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
            );
          }

          final viewer = filteredViewers[index];
          _loadAvatar(viewer.viewerUserId, viewer.viewerProfileUrl);

          return _buildViewerTile(theme, viewer);
        }, childCount: filteredViewers.length + (viewersList.hasMore ? 1 : 0)),
      ),
    );
  }

  Widget _buildViewersList(
    ThemeData theme,
    StoryViewersListModel viewersList, [
    ScrollController? sheetController,
  ]) {
    final filteredViewers = _getFilteredViewers(viewersList.viewers);

    if (filteredViewers.isEmpty) {
      return Center(
        child: AnalyticsEmptyState(
          title: 'No viewers found',
          description: _searchQuery.isNotEmpty
              ? 'Try searching for a different username'
              : 'No viewers match this filter',
          icon: Icons.person_search,
        ),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (ScrollNotification scrollInfo) {
        if (scrollInfo.metrics.extentAfter < 500) {
          _loadMoreViewers();
        }
        return false;
      },
      child: ListView.builder(
        controller: sheetController ?? _scrollController,
        padding: const EdgeInsets.all(12),
        itemCount: filteredViewers.length + (viewersList.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == filteredViewers.length) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 32,
                  height: 32,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(
                      theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
            );
          }

          final viewer = filteredViewers[index];
          _loadAvatar(viewer.viewerUserId, viewer.viewerProfileUrl);

          return _buildViewerTile(theme, viewer);
        },
      ),
    );
  }

  Widget _buildViewerTile(ThemeData theme, StoryViewer viewer) {
    final isOwnView = viewer.viewerUserId == widget.currentUserId;
    final isOwnerView = viewer.viewerUserId == widget.postOwnerId;
    final isDarkMode = theme.brightness == Brightness.dark;

    final gradientColors = isDarkMode
        ? (isOwnerView
            ? [const Color(0xFF1E3A2B), const Color(0xFF14271E)]
            : [const Color(0xFF1A2621), const Color(0xFF121B17)])
        : (isOwnerView
            ? [const Color(0xFFE8F5E9), const Color(0xFFC8E6C9)]
            : [const Color(0xFFF1F8F4), const Color(0xFFE2EFE7)]);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            gradientColors[0].withValues(alpha: 0.15),
            gradientColors[1].withValues(alpha: 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: gradientColors[0].withValues(alpha: 0.3),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: gradientColors[0].withValues(alpha: 0.05),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isOwnView
              ? null
              : () => _navigateToProfile(viewer.viewerUserId),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                // Avatar
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [gradientColors[0], gradientColors[2]],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: isOwnerView
                        ? [
                            BoxShadow(
                              color: gradientColors[0].withValues(alpha: 0.5),
                              blurRadius: 8,
                              spreadRadius: 0,
                            ),
                          ]
                        : null,
                  ),
                  child: CircleAvatar(
                    radius: 24,
                    backgroundColor: theme.colorScheme.surface,
                    backgroundImage: _avatarCache[viewer.viewerUserId] != null
                        ? NetworkImage(_avatarCache[viewer.viewerUserId]!)
                        : null,
                    child: _avatarCache[viewer.viewerUserId] == null
                        ? Text(
                            (viewer.viewerDisplayName?.isNotEmpty == true
                                    ? viewer.viewerDisplayName!
                                    : viewer.viewerUsername)
                                .substring(0, 1)
                                .toUpperCase(),
                            style: TextStyle(
                              color: gradientColors[0],
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 16),

                // User Info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              isOwnView
                                  ? 'You'
                                  : isOwnerView
                                  ? '${viewer.viewerDisplayName?.isNotEmpty == true ? viewer.viewerDisplayName! : viewer.viewerUsername} (Author)'
                                  : (viewer.viewerDisplayName?.isNotEmpty ==
                                            true
                                        ? viewer.viewerDisplayName!
                                        : viewer.viewerUsername),
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isOwnerView) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: gradientColors[0].withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: gradientColors[0].withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                              child: Text(
                                'Author',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: gradientColors[0],
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Time info
                      Row(
                        children: [
                          Icon(
                            Icons.access_time_rounded,
                            size: 14,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _getDetailedTime(viewer.viewedAt),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (_isOwner) ...[
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: gradientColors[0].withValues(
                                  alpha: 0.15,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.remove_red_eye_rounded,
                                    size: 12,
                                    color: gradientColors[0],
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'View',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: gradientColors[0],
                                      fontWeight: FontWeight.w600,
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),

                // Actions
                if (_isOwner && !isOwnView)
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: theme.colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    color: theme.colorScheme.surfaceContainerHighest,
                    elevation: 8,
                    onSelected: (value) {
                      if (value == 'profile') {
                        _navigateToProfile(viewer.viewerUserId);
                      } else if (value == 'hide') {
                        _showHideConfirmation(theme, viewer);
                      }
                    },
                    itemBuilder: (BuildContext context) => [
                      PopupMenuItem<String>(
                        value: 'profile',
                        child: Row(
                          children: [
                            Icon(
                              Icons.person_rounded,
                              size: 20,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 12),
                            const Text('View profile'),
                          ],
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'hide',
                        child: Row(
                          children: [
                            Icon(
                              Icons.visibility_off_rounded,
                              size: 20,
                              color: theme.colorScheme.error,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Hide from user',
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: AnalyticsEmptyState(
        title: _isOwner ? 'No views yet' : 'No one has viewed this post',
        description: _isOwner
            ? 'When people view your post, they will appear here'
            : 'This post hasn\'t been viewed by anyone yet',
        icon: Icons.visibility_off,
      ),
    );
  }

  Widget _buildStatItem(
    ThemeData theme,
    String value,
    String label,
    IconData icon,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.primary),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  void _showHideConfirmation(ThemeData theme, StoryViewer viewer) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hide from user?'),
        content: Text(
          'This user will no longer see your profile views.',
          style: theme.textTheme.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(color: theme.colorScheme.onSurface),
            ),
          ),
          FilledButton(
            onPressed: () {
              // Implement hide functionality
              Navigator.pop(context);
              AppSnackbar.info(
                title: '${viewer.viewerUsername} has been hidden',
              );
            },
            child: const Text('Hide'),
          ),
        ],
      ),
    );
  }

  String _getDetailedTime(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inSeconds < 60) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else if (difference.inDays == 1) {
      return 'Yesterday';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else {
      return '${date.day}/${date.month}/${date.year}';
    }
  }

  void _navigateToProfile(String userId) {
    if (userId == widget.currentUserId) {
      context.go('/');
    } else {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': userId},
      );
    }
  }
}

final mediaService = UniversalMediaService();
