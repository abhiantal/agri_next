import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../models/crop_filter_model.dart';
import '../providers/crop_selling_provider.dart';
import '../services/crop_selling_service.dart';
import '../widgets/crop_filter_sheet.dart';
import '../widgets/crop_listing_card.dart';
import '../widgets/crop_stat_card.dart';

class CropMarketplaceScreen extends StatefulWidget {
  const CropMarketplaceScreen({super.key});

  @override
  State<CropMarketplaceScreen> createState() => _CropMarketplaceScreenState();
}

class _CropMarketplaceScreenState extends State<CropMarketplaceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CropSellingProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filters = provider.filters;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF090F0B) : const Color(0xFFF8FAF7),
      appBar: AppBar(
        title: const Text('Crop Exchange & Selling'),
        actions: [
          IconButton(
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.tune_rounded),
                if (filters.hasActiveFilters)
                  Positioned(
                    top: -2,
                    right: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF59E0B),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            tooltip: 'Filter Marketplace',
            onPressed: () {
              CropFilterSheet.show(
                context,
                initialFilters: filters,
                onApply: (updated) => provider.updateFilters(updated),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.hub_rounded),
            tooltip: 'Wholesale Buyer Demands',
            onPressed: () => context.push(AppRoutes.cropBuyer),
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => provider.loadMarketplace(refresh: true),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: isDark ? const Color(0xFF0F1710) : AppTheme.primaryGreen,
            child: TabBar(
              controller: _tabController,
              indicatorColor: AppTheme.emeraldAccent,
              indicatorWeight: 3.5,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
                letterSpacing: 0.3,
              ),
              tabs: [
                Tab(
                  icon: const Icon(Icons.storefront_rounded, size: 18),
                  text: 'Live Market (${provider.totalActiveCount})',
                ),
                Tab(
                  icon: const Icon(Icons.agriculture_rounded, size: 18),
                  text: 'My Listings (${provider.myListings.length})',
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Live Marketplace
          _buildMarketplaceTab(context, provider, isDark),

          // Tab 2: My Harvest Listings
          _buildMyListingsTab(context, provider, isDark),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addCropListing),
        backgroundColor:
            isDark ? AppTheme.emeraldAccent : AppTheme.secondaryGreen,
        foregroundColor: isDark ? const Color(0xFF04210D) : Colors.white,
        elevation: 6,
        icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
        label: const Text(
          'Sell My Crop',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  Widget _buildMarketplaceTab(
    BuildContext context,
    CropSellingProvider provider,
    bool isDark,
  ) {
    final listings = provider.listings;
    final filters = provider.filters;

    return RefreshIndicator(
      onRefresh: () => provider.loadMarketplace(refresh: true),
      color: AppTheme.emeraldAccent,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          // Top Search Bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF131D16) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF223626)
                        : const Color(0xFFE2E8F0),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search wheat, rice, mandi location, variety...',
                    hintStyle: TextStyle(
                      color: isDark
                          ? const Color(0xFF64748B)
                          : const Color(0xFF94A3B8),
                      fontSize: 13.5,
                    ),
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: AppTheme.emeraldAccent),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              provider.setSearchQuery('');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                  ),
                  onChanged: (query) => provider.setSearchQuery(query),
                ),
              ),
            ),
          ),

          // Futuristic Stat Banner
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: CropStatCard(
                activeCount: provider.totalActiveCount,
                totalQuantity: provider.totalMarketQuantity,
                totalValuation: provider.totalMarketValuation,
              ),
            ),
          ),

          // Horizontal Category Selector Chips
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                height: 42,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  physics: const BouncingScrollPhysics(),
                  itemCount: CropFilterModel.categories.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final cat = CropFilterModel.categories[index];
                    final isSelected = filters.category == cat;
                    final catIcon = CropSellingService.getCategoryIcon(cat);

                    return ChoiceChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            catIcon,
                            size: 14,
                            color: isSelected
                                ? (isDark
                                    ? const Color(0xFF04210D)
                                    : Colors.white)
                                : (isDark
                                    ? AppTheme.emeraldAccent
                                    : AppTheme.primaryGreen),
                          ),
                          const SizedBox(width: 5),
                          Text(cat),
                        ],
                      ),
                      selected: isSelected,
                      onSelected: (_) => provider.setCategory(cat),
                      selectedColor: isDark
                          ? AppTheme.emeraldAccent
                          : AppTheme.primaryGreen,
                      backgroundColor: isDark
                          ? const Color(0xFF131D16)
                          : const Color(0xFFF1F5F9),
                      labelStyle: TextStyle(
                        color: isSelected
                            ? (isDark
                                ? const Color(0xFF04210D)
                                : Colors.white)
                            : (isDark
                                ? Colors.white
                                : const Color(0xFF1E293B)),
                        fontWeight:
                            isSelected ? FontWeight.w800 : FontWeight.w600,
                        fontSize: 12,
                      ),
                      side: BorderSide(
                        color: isSelected
                            ? Colors.transparent
                            : (isDark
                                ? const Color(0xFF1F2E22)
                                : const Color(0xFFE2E8F0)),
                      ),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                    );
                  },
                ),
              ),
            ),
          ),

          // Active Filter Chips Preview
          if (filters.hasActiveFilters)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Text(
                      'Filtered by: ',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                    if (filters.category != 'All')
                      _buildActiveFilterChip(filters.category, () {
                        provider.setCategory('All');
                      }),
                    if (filters.state != null)
                      _buildActiveFilterChip(filters.state!, () {
                        provider.updateFilters(filters.copyWith(state: 'All'));
                      }),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => provider.resetFilters(),
                      child: Text(
                        'Clear all',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppTheme.emeraldAccent
                              : AppTheme.primaryGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Listings Grid/List
          if (provider.isLoading && listings.isEmpty)
            const SliverFillRemaining(
              child: Center(
                child: CircularProgressIndicator(
                  color: AppTheme.emeraldAccent,
                ),
              ),
            )
          else if (listings.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(
                icon: Icons.search_off_rounded,
                title: 'No crops found matching filters',
                subtitle:
                    'Try clearing your search query or adjusting category filters.',
                actionLabel: 'Reset Filters',
                onAction: () => provider.resetFilters(),
                isDark: isDark,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = listings[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: CropListingCard(
                        listing: item,
                        isOwner: item.farmerId == provider.currentFarmerId,
                        onTap: () => context.push(
                          AppRoutes.cropDetail,
                          extra: item,
                        ),
                      ),
                    );
                  },
                  childCount: listings.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMyListingsTab(
    BuildContext context,
    CropSellingProvider provider,
    bool isDark,
  ) {
    final myListings = provider.myListings;

    if (myListings.isEmpty) {
      return _buildEmptyState(
        icon: Icons.add_circle_outline_rounded,
        title: 'You have not listed any crops yet',
        subtitle:
            'Start selling your farm produce directly to wholesale buyers and food processors at the best rates!',
        actionLabel: 'List Your First Crop',
        onAction: () => context.push(AppRoutes.addCropListing),
        isDark: isDark,
      );
    }

    return RefreshIndicator(
      onRefresh: () => provider.loadMyListings(),
      color: AppTheme.emeraldAccent,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        physics: const BouncingScrollPhysics(),
        itemCount: myListings.length,
        separatorBuilder: (_, _) => const SizedBox(height: 14),
        itemBuilder: (context, index) {
          final item = myListings[index];
          return CropListingCard(
            listing: item,
            isOwner: true,
            onTap: () => context.push(
              AppRoutes.cropDetail,
              extra: item,
            ),
            onMarkSold: item.isActive
                ? () async {
                    final confirm = await _showConfirmDialog(
                      context,
                      title: 'Mark as Sold?',
                      message:
                          'This will mark ${item.cropName} as sold out in the marketplace.',
                    );
                    if (confirm == true) {
                      provider.markListingAsSold(item.id);
                    }
                  }
                : null,
            onDelete: () async {
              final confirm = await _showConfirmDialog(
                context,
                title: 'Delete Listing?',
                message:
                    'Are you sure you want to remove this crop listing permanently?',
              );
              if (confirm == true) {
                provider.deleteCropListing(item.id);
              }
            },
          );
        },
      ),
    );
  }

  Widget _buildActiveFilterChip(String label, VoidCallback onRemove) {
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.emeraldAccent.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: AppTheme.emeraldAccent,
            ),
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onRemove,
            child: const Icon(Icons.close_rounded, size: 12, color: AppTheme.emeraldAccent),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String actionLabel,
    required VoidCallback onAction,
    required bool isDark,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF142419)
                    : const Color(0xFFE8F5E9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 50,
                color: isDark
                    ? AppTheme.emeraldAccent
                    : AppTheme.primaryGreen,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool?> _showConfirmDialog(
    BuildContext context, {
    required String title,
    required String message,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }
}
