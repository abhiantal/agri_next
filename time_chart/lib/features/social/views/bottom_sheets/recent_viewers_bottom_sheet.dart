// lib/features/social/views/bottom_sheets/recent_viewers_bottom_sheet.dart
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/features/social/views/models/post_views_model.dart';
import 'package:time_chart/features/social/views/providers/post_view_provider.dart';
import 'package:time_chart/features/social/views/widgets/analytics_chart.dart';
import 'package:time_chart/features/social/views/bottom_sheets/public_post_telemetry_bottom_sheet.dart';
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class RecentViewersBottomSheet extends StatefulWidget {
  final String postId;
  final String postOwnerId;
  final String currentUserId;
  final bool isBottomSheet;

  const RecentViewersBottomSheet({
    super.key,
    required this.postId,
    required this.postOwnerId,
    required this.currentUserId,
    this.isBottomSheet = true,
  });

  static Future<void> show({
    required BuildContext context,
    required String postId,
    required String postOwnerId,
    required String currentUserId,
  }) {
    if (postOwnerId != currentUserId) {
      return PublicPostTelemetryBottomSheet.show(
        context: context,
        postId: postId,
      );
    }
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) => RecentViewersBottomSheet(
        postId: postId,
        postOwnerId: postOwnerId,
        currentUserId: currentUserId,
        isBottomSheet: true,
      ),
    );
  }

  @override
  State<RecentViewersBottomSheet> createState() =>
      _RecentViewersBottomSheetState();
}

typedef RecentViewersScreen = RecentViewersBottomSheet;

class _RecentViewersBottomSheetState extends State<RecentViewersBottomSheet>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = ScrollController();
  final Map<String, String?> _avatarCache = {};
  bool _isLoading = false;
  bool _isOwner = false;
  String _filterType = 'all'; // 'all', 'mutual', 'follower', 'non_follower'
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _isOwner = widget.postOwnerId == widget.currentUserId;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isOwner) _loadViewers();
    });

    _scrollController.addListener(_onScroll);
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 400) {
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
        refresh: true,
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
        setState(() => _avatarCache[userId] = validUrl);
      }
    } catch (e) {
      logE('Error loading avatar', error: e);
    }
  }

  List<StoryViewer> _getFilteredViewers(List<StoryViewer> viewers) {
    List<StoryViewer> list = viewers;

    if (_filterType == 'mutual') {
      list = list.where((v) => v.isMutual).toList();
    } else if (_filterType == 'follower') {
      list = list.where((v) => v.isFollower).toList();
    } else if (_filterType == 'non_follower') {
      list = list.where((v) => !v.isFollower && !v.isMutual).toList();
    }

    if (_searchQuery.isNotEmpty) {
      list = list.where((v) {
        final u = v.viewerUsername.toLowerCase();
        final d = v.viewerDisplayName?.toLowerCase() ?? '';
        return u.contains(_searchQuery) || d.contains(_searchQuery);
      }).toList();
    }

    return list;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Privacy guard: If not post owner, show public telemetry
    if (!_isOwner) {
      return PublicPostTelemetryBottomSheet(postId: widget.postId);
    }

    final provider = context.watch<PostViewProvider>();
    final viewersList = provider.getStoryViewers(widget.postId);

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  StandardBottomSheetHeader(
                    title: 'Audience Viewers Studio',
                    subtitle:
                        'Real-time viewer identities & engagement fidelity',
                    icon: Icons.people_alt_rounded,
                    showDragHandle: true,
                    showDivider: true,
                    showCloseButton: true,
                    onClose: () => Navigator.of(context).pop(),
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: _loadViewers,
                      tooltip: 'Refresh',
                    ),
                  ),
                  // Search & Filter Bar
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Search viewers by name or handle...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => _searchController.clear(),
                              )
                            : null,
                        filled: true,
                        fillColor: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.05),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: (isDark ? Colors.white : Colors.black)
                                .withValues(alpha: 0.1),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: (isDark ? Colors.white : Colors.black)
                                .withValues(alpha: 0.1),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Row(
                      children: [
                        _buildFilterChip(
                          'All Viewers',
                          'all',
                          const Color(0xFF00F0FF),
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          'Mutual',
                          'mutual',
                          const Color(0xFFFF007F),
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          'Followers',
                          'follower',
                          const Color(0xFF8A2BE2),
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          'Discoveries',
                          'non_follower',
                          const Color(0xFF00E676),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child:
                        _isLoading &&
                            (viewersList == null || viewersList.viewers.isEmpty)
                        ? const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FuturisticLoadingIndicator(),
                                SizedBox(height: 12),
                                Text('Fetching audience list...'),
                              ],
                            ),
                          )
                        : viewersList == null || viewersList.viewers.isEmpty
                        ? _buildEmptyState(theme)
                        : _buildViewersList(theme, viewersList, isDark),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterChip(String label, String value, Color accentColor) {
    final isSelected = _filterType == value;
    return InkWell(
      onTap: () => setState(() => _filterType = value),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? accentColor
                : Colors.white.withValues(alpha: 0.15),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected
                ? accentColor
                : Colors.white.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }

  Widget _buildViewersList(
    ThemeData theme,
    StoryViewersListModel viewersList,
    bool isDark,
  ) {
    final filtered = _getFilteredViewers(viewersList.viewers);

    if (filtered.isEmpty) {
      return Center(
        child: AnalyticsEmptyState(
          title: 'No viewers matching filter',
          description: _searchQuery.isNotEmpty
              ? 'Try searching for a different handle'
              : 'No audience members match this criteria',
          icon: Icons.person_search,
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: filtered.length + (viewersList.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == filtered.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: FuturisticLoadingIndicator(strokeWidth: 2),
              ),
            ),
          );
        }

        final viewer = filtered[index];
        _loadAvatar(viewer.viewerUserId, viewer.viewerProfileUrl);
        return _buildViewerCard(theme, viewer, isDark);
      },
    );
  }

  Widget _buildViewerCard(ThemeData theme, StoryViewer viewer, bool isDark) {
    final isOwn = viewer.viewerUserId == widget.currentUserId;
    final watchPercent = viewer.viewPercent.clamp(0, 100);
    final watchColor = watchPercent >= 90
        ? const Color(0xFF00E676)
        : watchPercent >= 50
        ? const Color(0xFF00F0FF)
        : const Color(0xFFFFB300);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: (isDark ? const Color(0xFF131924) : Colors.grey.shade100),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
        ),
      ),
      child: InkWell(
        onTap: isOwn ? null : () => _navigateToProfile(viewer.viewerUserId),
        borderRadius: BorderRadius.circular(14),
        child: Row(
          children: [
            // Avatar with watch progress ring
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 48,
                  height: 48,
                  child: CircularProgressIndicator(
                    value: watchPercent / 100.0,
                    strokeWidth: 2.5,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                    valueColor: AlwaysStoppedAnimation(watchColor),
                  ),
                ),
                CircleAvatar(
                  radius: 20,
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
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(width: 14),
            // User info & badges
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          isOwn
                              ? 'You'
                              : (viewer.viewerDisplayName?.isNotEmpty == true
                                    ? viewer.viewerDisplayName!
                                    : viewer.viewerUsername),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (viewer.isMutual)
                        _buildStatusBadge('Mutual', const Color(0xFFFF007F))
                      else if (viewer.isFollower)
                        _buildStatusBadge(
                          'Follows you',
                          const Color(0xFF00F0FF),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Text(
                        '@${viewer.viewerUsername}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '•  ${viewer.timeAgo} ago',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // Engagement % Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: watchColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: watchColor.withValues(alpha: 0.3)),
              ),
              child: Text(
                viewer.completed ? '100% ✓' : '$watchPercent%',
                style: TextStyle(
                  color: watchColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: AnalyticsEmptyState(
        title: 'No Viewers Yet',
        description:
            'Views will materialize here with complete engagement telemetry as audiences discover your post.',
        icon: Icons.remove_red_eye_outlined,
      ),
    );
  }

  void _navigateToProfile(String userId) {
    context.push('/profile/$userId');
  }
}
