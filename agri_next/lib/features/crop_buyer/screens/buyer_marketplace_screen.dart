import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/routes/app_routes.dart';
import '../../crop_selling/providers/crop_selling_provider.dart';
import '../../crop_selling/widgets/crop_listing_card.dart';
import '../providers/crop_buyer_provider.dart';
import '../utils/buyer_constants.dart';
import '../widgets/buyer_demand_trend_chart.dart';
import '../widgets/buyer_filter_sheet.dart';
import '../widgets/buyer_requirement_card.dart';
import '../widgets/buyer_stat_card.dart';

class BuyerMarketplaceScreen extends StatefulWidget {
  const BuyerMarketplaceScreen({super.key});

  @override
  State<BuyerMarketplaceScreen> createState() => _BuyerMarketplaceScreenState();
}

class _BuyerMarketplaceScreenState extends State<BuyerMarketplaceScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final buyerProvider = context.watch<CropBuyerProvider>();
    final farmerSellingProvider = context.watch<CropSellingProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filters = buyerProvider.filters;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF070D18) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Crop Buyer & Wholesale Hub'),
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
                        color: BuyerConstants.cyanNeon,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            tooltip: 'Filter Wholesale Demands',
            onPressed: () {
              BuyerFilterSheet.show(
                context,
                initialFilters: filters,
                onApply: (updated) => buyerProvider.updateFilters(updated),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () {
              buyerProvider.loadBuyerDemands(refresh: true);
              farmerSellingProvider.loadMarketplace(refresh: true);
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: isDark ? BuyerConstants.deepNavy : const Color(0xFF0284C7),
            child: TabBar(
              controller: _tabController,
              indicatorColor: BuyerConstants.cyanNeon,
              indicatorWeight: 3.5,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                letterSpacing: 0.3,
              ),
              tabs: [
                Tab(
                  icon: const Icon(Icons.hub_rounded, size: 17),
                  text: 'Buyer Demands (${buyerProvider.totalOpenCount})',
                ),
                Tab(
                  icon: const Icon(Icons.post_add_rounded, size: 17),
                  text: 'My Demands (${buyerProvider.myRequirements.length})',
                ),
                Tab(
                  icon: const Icon(Icons.agriculture_rounded, size: 17),
                  text: 'Farmer Stock (${farmerSellingProvider.totalActiveCount})',
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Live Buyer Wholesale Demands
          _buildBuyerDemandsTab(context, buyerProvider, isDark),

          // Tab 2: My Posted Demands
          _buildMyDemandsTab(context, buyerProvider, isDark),

          // Tab 3: Direct Farmer Stock (For Buyers to purchase directly)
          _buildFarmerProduceTab(context, farmerSellingProvider, isDark),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.cropBuyerPost),
        backgroundColor: BuyerConstants.cyanNeon,
        foregroundColor: const Color(0xFF04210D),
        elevation: 6,
        icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
        label: const Text(
          'Post Buying Demand',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 13.5,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // TAB 1: Live Wholesale Buyer Demands
  // ------------------------------------------------------------
  Widget _buildBuyerDemandsTab(
    BuildContext context,
    CropBuyerProvider provider,
    bool isDark,
  ) {
    final requirements = provider.requirements;
    final filters = provider.filters;

    return RefreshIndicator(
      onRefresh: () => provider.loadBuyerDemands(refresh: true),
      color: BuyerConstants.cyanNeon,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          // 1. Futuristic Search Bar
          Container(
            decoration: BoxDecoration(
              color: isDark ? BuyerConstants.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? BuyerConstants.borderGlow
                    : const Color(0xFFE2E8F0),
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
              onChanged: (val) => provider.setSearchQuery(val.trim()),
              decoration: InputDecoration(
                hintText:
                    'Search crop demands, millers, varieties, cities...',
                hintStyle: TextStyle(
                  fontSize: 13.5,
                  color: isDark
                      ? const Color(0xFF64748B)
                      : const Color(0xFF94A3B8),
                ),
                prefixIcon: const Icon(Icons.search_rounded,
                    color: BuyerConstants.cyanNeon),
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
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 2. Category Carousel Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: BuyerConstants.categories.map((cat) {
                final isSelected = filters.category == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(cat),
                    selected: isSelected,
                    onSelected: (_) => provider.setCategory(cat),
                    selectedColor: BuyerConstants.blueAzure,
                    backgroundColor: isDark
                        ? BuyerConstants.darkCard
                        : const Color(0xFFF1F5F9),
                    labelStyle: TextStyle(
                      color: isSelected
                          ? Colors.white
                          : isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF334155),
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      fontSize: 12.5,
                    ),
                    side: BorderSide(
                      color: isSelected
                          ? BuyerConstants.cyanNeon
                          : isDark
                              ? BuyerConstants.borderGlow
                              : const Color(0xFFCBD5E1),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),

          // 3. High Impact Futuristic Market Metrics Cards
          Row(
            children: [
              BuyerStatCard(
                title: 'Active Demands',
                value: '${provider.totalOpenCount}',
                subtitle: '${provider.urgentDemandsCount} urgent',
                icon: Icons.hub_rounded,
                accentColor: BuyerConstants.cyanNeon,
                trendBadge: 'Live',
              ),
              const SizedBox(width: 10),
              BuyerStatCard(
                title: 'Total Volume',
                value:
                    '${(provider.totalDemandQuantity).toInt()} Qtl',
                subtitle: 'Across India',
                icon: Icons.scale_rounded,
                accentColor: const Color(0xFF10B981),
              ),
              const SizedBox(width: 10),
              BuyerStatCard(
                title: 'Procurement Pool',
                value:
                    '₹${(provider.totalDemandBudget / 10000000).toStringAsFixed(1)} Cr',
                subtitle: '${provider.activeBuyersCount} Millers',
                icon: Icons.payments_rounded,
                accentColor: const Color(0xFFF59E0B),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // 4. Commodity Demand Trend Chart
          const BuyerDemandTrendChart(),
          const SizedBox(height: 18),

          // 5. Section Header & Active Results
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Live Institutional Requirements (${requirements.length})',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              if (filters.hasActiveFilters)
                TextButton(
                  onPressed: () {
                    _searchController.clear();
                    provider.resetFilters();
                  },
                  child: const Text('Clear Filters',
                      style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // 6. Requirements Cards List
          if (provider.isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            )
          else if (requirements.isEmpty)
            _buildEmptyState(
              icon: Icons.search_off_rounded,
              title: 'No Matching Crop Demands',
              subtitle:
                  'Try resetting filters or post your own wholesale requirement.',
              buttonLabel: 'Reset Filters',
              onAction: () {
                _searchController.clear();
                provider.resetFilters();
              },
              isDark: isDark,
            )
          else
            ...requirements.map((req) {
              return BuyerRequirementCard(
                requirement: req,
                onTap: () {
                  context.push(AppRoutes.cropBuyerDetail, extra: req);
                },
              );
            }),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // TAB 2: My Posted Demands
  // ------------------------------------------------------------
  Widget _buildMyDemandsTab(
    BuildContext context,
    CropBuyerProvider provider,
    bool isDark,
  ) {
    final myList = provider.myRequirements;

    if (myList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _buildEmptyState(
            icon: Icons.post_add_rounded,
            title: 'No Demands Posted Yet',
            subtitle:
                'Post your crop requirements to get competitive quotations directly from farmers and FPOs.',
            buttonLabel: 'Post First Demand',
            onAction: () => context.push(AppRoutes.cropBuyerPost),
            isDark: isDark,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      itemCount: myList.length,
      itemBuilder: (ctx, idx) {
        final req = myList[idx];
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          child: Stack(
            children: [
              BuyerRequirementCard(
                requirement: req,
                onTap: () {
                  context.push(AppRoutes.cropBuyerDetail, extra: req);
                },
              ),
              // Status Changer Dropdown for own posts
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: req.isFulfilled
                        ? BuyerConstants.successGreen.withValues(alpha: 0.2)
                        : BuyerConstants.cyanNeon.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: req.status,
                      dropdownColor: isDark
                          ? BuyerConstants.darkCard
                          : Colors.white,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: req.isFulfilled
                            ? BuyerConstants.successGreen
                            : BuyerConstants.cyanNeon,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'open', child: Text('Open')),
                        DropdownMenuItem(
                            value: 'in_negotiation',
                            child: Text('Negotiating')),
                        DropdownMenuItem(
                            value: 'fulfilled', child: Text('Fulfilled')),
                        DropdownMenuItem(
                            value: 'cancelled', child: Text('Closed')),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          provider.updateRequirementStatus(req.id, val);
                        }
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // TAB 3: Direct Farmer Produce Stock (To buy directly from Farmers)
  // ------------------------------------------------------------
  Widget _buildFarmerProduceTab(
    BuildContext context,
    CropSellingProvider farmerProvider,
    bool isDark,
  ) {
    final listings = farmerProvider.listings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: BuyerConstants.blueAzure.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: BuyerConstants.blueAzure.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.verified_rounded,
                  color: BuyerConstants.blueAzure, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Browse standing & harvested crops listed directly by registered farmers across India. Zero middleman margins.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: isDark ? Colors.white70 : const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (listings.isEmpty)
          _buildEmptyState(
            icon: Icons.eco_rounded,
            title: 'No Farmer Produce Listed',
            subtitle: 'Check back soon for freshly harvested crops.',
            buttonLabel: 'Refresh',
            onAction: () => farmerProvider.loadMarketplace(refresh: true),
            isDark: isDark,
          )
        else
          ...listings.map((item) {
            return CropListingCard(
              listing: item,
              onTap: () {
                context.push(AppRoutes.cropDetail, extra: item);
              },
            );
          }),
      ],
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
    required String buttonLabel,
    required VoidCallback onAction,
    required bool isDark,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? BuyerConstants.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? BuyerConstants.borderGlow
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 52, color: const Color(0xFF64748B)),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? const Color(0xFF94A3B8)
                  : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: onAction,
            style: ElevatedButton.styleFrom(
              backgroundColor: BuyerConstants.cyanNeon,
              foregroundColor: const Color(0xFF04210D),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              buttonLabel,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}
