import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/custom_text_field.dart';
import '../../../../widgets/logger.dart';
import '../../../../widgets/feature_info_widgets.dart';
import '../../../../widgets/futuristic_loading_indicator.dart';
import '../../../personal/category_model/models/category_model.dart';
import '../../../personal/category_model/providers/category_provider.dart';
import '../../model/chat_model.dart';
import '../../providers/chat_provider.dart';
import '../../widgets/common/user_avatar_cached.dart';

class DiscoverCommunitiesScreen extends StatefulWidget {
  const DiscoverCommunitiesScreen({super.key});

  @override
  State<DiscoverCommunitiesScreen> createState() =>
      _DiscoverCommunitiesScreenState();
}

class _DiscoverCommunitiesScreenState extends State<DiscoverCommunitiesScreen>
    with SingleTickerProviderStateMixin {
  bool _isLoading = true;
  final List<ChatModel> _featuredCommunities = [];
  final List<ChatModel> _popularCommunities = [];
  final List<ChatModel> _newCommunities = [];
  final List<ChatModel> _allPublicCommunities = [];

  // Search & Filter State
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  Timer? _debounceTimer;
  String _searchQuery = '';
  bool _isSearching = false;
  List<ChatModel> _searchResults = [];

  // Category State
  List<dynamic> _categories = [];
  String? _selectedCategoryId;
  bool _isLoadingCategory = false;
  List<ChatModel> _categoryCommunities = [];

  // Sort Filter (0: Trending, 1: Newest, 2: All)
  int _activeTab = 0;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    try {
      setState(() => _isLoading = true);

      final chatProvider = context.read<ChatProvider>();
      final categoryProvider = context.read<CategoryProvider>();

      final results = await Future.wait([
        chatProvider.getFeaturedCommunities(),
        chatProvider.getTrendingCommunities(limit: 15),
        chatProvider.getNewCommunities(limit: 15),
        chatProvider.getPublicCommunities(limit: 30),
      ]);

      var realCategories = categoryProvider.allCategories;
      if (realCategories.isEmpty) {
        await categoryProvider.loadCategoriesByType('community');
        realCategories = categoryProvider.allCategories;
      }

      if (mounted) {
        setState(() {
          _featuredCommunities.clear();
          _featuredCommunities.addAll(results[0]);

          _popularCommunities.clear();
          _popularCommunities.addAll(results[1]);

          _newCommunities.clear();
          _newCommunities.addAll(results[2]);

          _allPublicCommunities.clear();
          _allPublicCommunities.addAll(results[3]);

          _categories = realCategories;
          _isLoading = false;
        });
      }
    } catch (e, st) {
      logE(
        'DiscoverCommunitiesScreen.loadInitialData error',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbar.error('Could not load communities.');
      }
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      _performSearch(query.trim());
    });
  }

  Future<void> _performSearch(String query) async {
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _searchQuery = '';
          _isSearching = false;
          _searchResults.clear();
        });
      }
      return;
    }

    if (!mounted) return;
    setState(() {
      _searchQuery = query;
      _isSearching = true;
    });

    try {
      final chatProvider = context.read<ChatProvider>();
      final results = await chatProvider.getPublicCommunities(
        query: query,
        categoryId: _selectedCategoryId,
        limit: 30,
      );

      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    } catch (e, st) {
      logE('DiscoverCommunitiesScreen.search error', error: e, stackTrace: st);
      if (mounted) {
        setState(() => _isSearching = false);
        AppSnackbar.error('Community search failed.');
      }
    }
  }

  Future<void> _selectCategory(String categoryId) async {
    HapticFeedback.selectionClick();
    if (_selectedCategoryId == categoryId) {
      setState(() {
        _selectedCategoryId = null;
        _categoryCommunities.clear();
      });
      if (_searchQuery.isNotEmpty) _performSearch(_searchQuery);
      return;
    }

    setState(() {
      _selectedCategoryId = categoryId;
      _isLoadingCategory = true;
    });

    try {
      final chatProvider = context.read<ChatProvider>();
      final communities = await chatProvider.getPublicCommunities(
        categoryId: categoryId,
        query: _searchQuery.isNotEmpty ? _searchQuery : null,
        limit: 30,
      );

      if (mounted) {
        setState(() {
          _categoryCommunities = communities;
          _isLoadingCategory = false;
        });
      }
    } catch (e, st) {
      logE(
        'DiscoverCommunitiesScreen.loadCategoryCommunities error',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        setState(() => _isLoadingCategory = false);
        AppSnackbar.error('Failed to load category communities.');
      }
    }
  }

  Future<void> _joinCommunity(ChatModel community) async {
    HapticFeedback.heavyImpact();
    final result = await context.read<ChatProvider>().joinCommunity(
      community.id,
    );

    if (result.isSuccess) {
      AppSnackbar.success(
        'Joined ${community.name ?? 'Community'}!',
        description: 'You are now an active member.',
      );
      _loadInitialData();
    } else {
      AppSnackbar.error(result.errorMessage ?? 'Failed to join community');
    }
  }

  void _previewCommunity(ChatModel community) {
    HapticFeedback.lightImpact();
    context.pushNamed(
      'communityPreviewScreen',
      pathParameters: {'communityId': community.id},
      extra: community,
    );
  }

  Color _parseColor(dynamic colorVal, Color defaultColor) {
    if (colorVal is Color) return colorVal;
    if (colorVal is String) {
      try {
        if (colorVal.startsWith('#')) {
          return Color(int.parse(colorVal.replaceFirst('#', '0xFF')));
        }
      } catch (_) {}
    }
    return defaultColor;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusBarHeight = MediaQuery.of(context).padding.top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: colorScheme.surface,
      ),
      child: SafeArea(
        top: false,
        child: Scaffold(
          resizeToAvoidBottomInset: true,
          backgroundColor: theme.scaffoldBackgroundColor,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- Header Block (Surface Color) ---
              Container(
                color: colorScheme.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Status bar spacer
                    SizedBox(height: statusBarHeight),

                    // App bar row
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          _IconBtn(
                            icon: Icons.arrow_back_rounded,
                            onTap: () => Navigator.of(context).pop(),
                            colorScheme: colorScheme,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Discover Communities',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 19,
                                    letterSpacing: -0.3,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Explore & join open hub networks',
                                  style: TextStyle(
                                    color: colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.75),
                                    fontWeight: FontWeight.w500,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _IconBtn(
                            icon: Icons.help_outline_rounded,
                            onTap: () => FeatureInfoCard.showEliteDialog(
                              context,
                              EliteFeatures.community,
                            ),
                            colorScheme: colorScheme,
                          ),
                        ],
                      ),
                    ),

                    // Search input
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                      child: SizedBox(
                        height: 44,
                        child: CustomTextField(
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          hint: 'Search communities by name, topic, tags…',
                          prefixIcon: Icons.search_rounded,
                          showClearButton: true,
                          onChanged: _onSearchChanged,
                          onSubmitted: (query) => _performSearch(query.trim()),
                          isDense: true,
                          showBorder: true,
                          filled: true,
                          fillColor: colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.6),
                          borderColor: colorScheme.outlineVariant.withValues(
                            alpha: 0.4,
                          ),
                          focusedBorderColor: colorScheme.primary,
                          borderRadius: BorderRadius.circular(22),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 0,
                          ),
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 14,
                            color: colorScheme.onSurface,
                          ),
                          hintStyle: TextStyle(
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.55,
                            ),
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),

                    // Hairline separator
                    Container(
                      height: 0.5,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ],
                ),
              ),

              // --- Body Content ---
              Expanded(
                child: _isLoading
                    ? const Center(child: FuturisticLoadingIndicator())
                    : RefreshIndicator(
                        onRefresh: _loadInitialData,
                        color: colorScheme.primary,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          slivers: [
                            if (_categories.isNotEmpty)
                              _buildCategoryChips(colorScheme),

                            if (_searchQuery.isNotEmpty)
                              _buildSearchResults(theme)
                            else if (_selectedCategoryId != null)
                              _buildCategoryResults(theme)
                            else ...[
                              _buildFilterTabs(colorScheme),
                              if (_activeTab == 0) ...[
                                if (_featuredCommunities.isNotEmpty)
                                  _buildFeaturedSection(colorScheme),
                                _buildSectionHeader(
                                  'Trending Hubs',
                                  'Most active communities',
                                ),
                                _buildCommunityGrid(_popularCommunities),
                              ] else if (_activeTab == 1) ...[
                                _buildSectionHeader(
                                  'Fresh Arrivals',
                                  'Newly created syndicates & groups',
                                ),
                                _buildCommunityGrid(_newCommunities),
                              ] else ...[
                                _buildSectionHeader(
                                  'All Communities',
                                  'Explore all open hubs',
                                ),
                                _buildCommunityGrid(_allPublicCommunities),
                              ],
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 85),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChips(ColorScheme colorScheme) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 2),
        child: SizedBox(
          height: 38,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: _categories.length,
            itemBuilder: (context, index) {
              final cat = _categories[index];
              String catId = '';
              String catName = 'Category';
              Color catColor = colorScheme.primary;

              if (cat is Category) {
                catId = cat.id;
                catName = cat.categoryType.isNotEmpty
                    ? cat.categoryType
                    : 'Category';
                catColor = _parseColor(cat.color, colorScheme.primary);
              } else if (cat is Map) {
                catId = cat['id']?.toString() ?? '';
                catName =
                    cat['category_type']?.toString() ??
                    cat['name']?.toString() ??
                    'Category';
                catColor = _parseColor(cat['color'], colorScheme.primary);
              }
              final isSelected = _selectedCategoryId == catId;

              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.5,
                          ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: colorScheme.primary.withValues(
                                alpha: 0.25,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : [],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _selectCategory(catId),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 13,
                              color: isSelected
                                  ? colorScheme.onPrimary
                                  : catColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              catName,
                              style: TextStyle(
                                color: isSelected
                                    ? colorScheme.onPrimary
                                    : colorScheme.onSurface,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFilterTabs(ColorScheme colorScheme) {
    final tabs = ['🔥 Trending', '✨ Fresh Arrivals', '🌐 All Hubs'];
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
        child: Container(
          padding: const EdgeInsets.all(3.5),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: List.generate(tabs.length, (index) {
              final isSelected = _activeTab == index;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _activeTab = index);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(vertical: 7.5),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colorScheme.surface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      border: isSelected
                          ? Border.all(
                              color: colorScheme.primary.withValues(
                                alpha: 0.35,
                              ),
                              width: 1,
                            )
                          : null,
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.08),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : [],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      tabs[index],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildFeaturedSection(ColorScheme colorScheme) {
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeaderContent(
            'Featured Spotlight',
            'Handpicked premier communities',
          ),
          SizedBox(
            height: 235,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _featuredCommunities.length,
              itemBuilder: (context, index) {
                final community = _featuredCommunities[index];
                return _FuturisticFeaturedCard(
                  community: community,
                  onTap: () => _previewCommunity(community),
                  onJoin: () => _joinCommunity(community),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderContent(String title, String subtitle) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11.5,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, String subtitle) {
    return SliverToBoxAdapter(child: _buildHeaderContent(title, subtitle));
  }

  Widget _buildCommunityGrid(List<ChatModel> communities) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (communities.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Center(
            child: Column(
              children: [
                Icon(
                  Icons.groups_3_rounded,
                  size: 48,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 12),
                Text(
                  'No communities found in this category.',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Check back later or explore other categories.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final community = communities[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _FuturisticCommunityCard(
              community: community,
              onTap: () => _previewCommunity(community),
              onJoin: () => _joinCommunity(community),
            ),
          );
        }, childCount: communities.length),
      ),
    );
  }

  Widget _buildSearchResults(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    if (_isSearching) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: FuturisticLoadingIndicator()),
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Center(
            child: Column(
              children: [
                Icon(
                  Icons.search_off_rounded,
                  size: 48,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 12),
                Text(
                  'No results found for "$_searchQuery"',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Try searching for a different keyword or create a new hub.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final community = _searchResults[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _FuturisticCommunityCard(
              community: community,
              onTap: () => _previewCommunity(community),
              onJoin: () => _joinCommunity(community),
            ),
          );
        }, childCount: _searchResults.length),
      ),
    );
  }

  Widget _buildCategoryResults(ThemeData theme) {
    if (_isLoadingCategory) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: FuturisticLoadingIndicator()),
        ),
      );
    }

    if (_categoryCommunities.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Center(
            child: Text(
              'No communities found in this category.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final community = _categoryCommunities[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _FuturisticCommunityCard(
              community: community,
              onTap: () => _previewCommunity(community),
              onJoin: () => _joinCommunity(community),
            ),
          );
        }, childCount: _categoryCommunities.length),
      ),
    );
  }
}

class _FuturisticFeaturedCard extends StatelessWidget {
  final ChatModel community;
  final VoidCallback onTap;
  final VoidCallback onJoin;

  const _FuturisticFeaturedCard({
    required this.community,
    required this.onTap,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: 310,
      margin: const EdgeInsets.only(right: 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Banner with Avatar & Badge overlay
                SizedBox(
                  height: 90,
                  width: double.infinity,
                  child: Stack(
                    clipBehavior: Clip.none,
                    fit: StackFit.expand,
                    children: [
                      // Banner Image or Aesthetic Gradient
                      if (community.banner != null &&
                          community.banner!.isNotEmpty)
                        ResolvedMediaWidget(
                          pathOrUrl: community.banner!,
                          bucket: MediaBucket.chatMedia,
                          builder: (resolvedUrl, isLocal) {
                            return Image(
                              image: isLocal
                                  ? FileImage(File(resolvedUrl))
                                        as ImageProvider
                                  : CachedNetworkImageProvider(resolvedUrl),
                              fit: BoxFit.cover,
                            );
                          },
                          loadingBuilder: () => Container(
                            color: colorScheme.surfaceContainerHighest,
                          ),
                          errorBuilder: () => _buildBannerFallback(colorScheme),
                        )
                      else
                        _buildBannerFallback(colorScheme),

                      // Gradient overlay for contrast
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.3),
                              Colors.black.withValues(alpha: 0.65),
                            ],
                          ),
                        ),
                      ),

                      // Top right member count pill
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('⚡ ', style: TextStyle(fontSize: 10)),
                              Text(
                                '${community.totalMembers} Members',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Bottom Left Avatar overlapping
                      Positioned(
                        bottom: -16,
                        left: 14,
                        child: Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: BoxDecoration(
                            color: colorScheme.surface,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                          child: UserAvatarCached(
                            imageUrl: community.avatar,
                            name: community.displayName,
                            size: 44,
                            isGroup: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Content area below banner
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 18, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Title + Verified
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                community.displayName,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (community.metadata['is_verified'] == true) ...[
                              const SizedBox(width: 4),
                              Icon(
                                Icons.verified_rounded,
                                color: colorScheme.primary,
                                size: 15,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),

                        // Description
                        Expanded(
                          child: Text(
                            community.description?.isNotEmpty == true
                                ? community.description!
                                : 'Explore topics, learn, collaborate, and share with this community.',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.35,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),

                        const SizedBox(height: 6),

                        // Action Button
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colorScheme.primary.withValues(alpha: 0.3),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Preview Community Hub',
                                style: TextStyle(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_rounded,
                                color: colorScheme.primary,
                                size: 13,
                              ),
                            ],
                          ),
                        ),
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
  }

  Widget _buildBannerFallback(ColorScheme colorScheme) {
    return Image.asset(
      'assets/community/default_community_background.png',
      fit: BoxFit.cover,
      errorBuilder: (ctx, err, stack) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colorScheme.primary.withValues(alpha: 0.4),
              colorScheme.tertiary.withValues(alpha: 0.3),
            ],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.groups_rounded,
            size: 32,
            color: Colors.white.withValues(alpha: 0.25),
          ),
        ),
      ),
    );
  }
}

class _FuturisticCommunityCard extends StatelessWidget {
  final ChatModel community;
  final VoidCallback onTap;
  final VoidCallback onJoin;

  const _FuturisticCommunityCard({
    required this.community,
    required this.onTap,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final tags = (community.metadata['tags'] as List?)?.cast<String>() ?? [];
    final rules = (community.metadata['rules'] as List?) ?? [];
    final requireApproval = community.metadata['require_approval'] == true;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row (Avatar, Name, Member count & Preview Action)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    UserAvatarCached(
                      imageUrl: community.avatar,
                      name: community.displayName,
                      size: 46,
                      isGroup: true,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  community.displayName,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    letterSpacing: -0.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (community.metadata['is_verified'] ==
                                  true) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.verified_rounded,
                                  size: 15,
                                  color: colorScheme.primary,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                Icons.people_outline_rounded,
                                size: 13,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${community.totalMembers} Members',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                width: 3,
                                height: 3,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Active Hub',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 10,
                            color: colorScheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Description text
                if (community.description?.isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(
                    community.description!,
                    style: TextStyle(
                      fontSize: 12,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.9,
                      ),
                      height: 1.35,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                // Tags & Rules Chips Row
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (requireApproval)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.secondaryContainer.withValues(
                            alpha: 0.5,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              size: 10.5,
                              color: colorScheme.secondary,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              'Approval Required',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (rules.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.6,
                          ),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                        child: Text(
                          '📋 ${rules.length} Rules',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ...tags.take(3).map((tag) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.6,
                          ),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                        child: Text(
                          '#$tag',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: colorScheme.primary,
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.onTap,
    required this.colorScheme,
  });
  final IconData icon;
  final VoidCallback onTap;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, size: 19, color: colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
