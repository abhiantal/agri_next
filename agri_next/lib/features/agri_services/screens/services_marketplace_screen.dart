import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/app_routes.dart';
import '../models/service_booking_model.dart';
import '../providers/agri_services_provider.dart';
import '../utils/service_constants.dart';
import '../widgets/service_card.dart';
import '../widgets/service_filter_sheet.dart';
import '../widgets/service_stat_card.dart';

class ServicesMarketplaceScreen extends StatefulWidget {
  const ServicesMarketplaceScreen({super.key});

  @override
  State<ServicesMarketplaceScreen> createState() =>
      _ServicesMarketplaceScreenState();
}

class _ServicesMarketplaceScreenState extends State<ServicesMarketplaceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showContactDialog(String phone, String name) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).brightness == Brightness.dark
            ? ServiceConstants.darkCard
            : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.phone_in_talk_rounded,
                color: ServiceConstants.amberMachinery),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Contact $name',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Direct Phone & WhatsApp Support:',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            SelectableText(
              phone.isNotEmpty ? phone : '+91 98765 43210',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: ServiceConstants.amberMachinery,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(
                  text: phone.isNotEmpty ? phone : '+91 98765 43210'));
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Phone number copied to clipboard!'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: ServiceConstants.amberMachinery,
              foregroundColor: Colors.black,
            ),
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copy Number'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<AgriServicesProvider>();

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF070D16) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Agri Services & Machinery',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              'कृषि उपकरण एवं सेवाएं • Rentals & Operators',
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? ServiceConstants.amberMachinery
                    : const Color(0xFF2E7D32),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Filter Services',
            onPressed: () {
              ServiceFilterSheet.show(
                context,
                initialFilters: provider.filters,
                onApply: provider.updateFilters,
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: () => provider.loadServices(refresh: true),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: ServiceConstants.amberMachinery,
          indicatorWeight: 3,
          labelColor:
              isDark ? Colors.white : ServiceConstants.deepBg,
          unselectedLabelColor:
              isDark ? Colors.white60 : Colors.black54,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold),
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.agriculture_rounded, size: 18),
                  const SizedBox(width: 6),
                  Text('Rentals (${provider.services.length})'),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.handyman_rounded, size: 18),
                  const SizedBox(width: 6),
                  Text('Mine (${provider.myServices.length})'),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.calendar_month_rounded, size: 18),
                  const SizedBox(width: 6),
                  Text('Bookings (${provider.myBookings.length})'),
                ],
              ),
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMarketplaceTab(context, provider, isDark),
          _buildMyServicesTab(context, provider, isDark),
          _buildMyBookingsTab(context, provider, isDark),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addAgriService),
        backgroundColor: ServiceConstants.amberMachinery,
        foregroundColor: Colors.black,
        elevation: 6,
        icon: const Icon(Icons.add_circle_outline_rounded, size: 22),
        label: const Text(
          'List Farm Service',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 1: ALL AVAILABLE SERVICES & MACHINERY
  // -------------------------------------------------------------------------
  Widget _buildMarketplaceTab(
    BuildContext context,
    AgriServicesProvider provider,
    bool isDark,
  ) {
    if (provider.isLoading && provider.services.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(
          color: ServiceConstants.amberMachinery,
        ),
      );
    }

    return RefreshIndicator(
      color: ServiceConstants.amberMachinery,
      onRefresh: () => provider.loadServices(refresh: true),
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Futuristic Search Field
                  _buildSearchBar(provider, isDark),
                  const SizedBox(height: 14),

                  // Analytics Pulse Cards
                  Row(
                    children: [
                      ServiceStatCard(
                        title: 'Active Units',
                        value: '${provider.totalActiveCount}',
                        subtitle: 'Ready to book',
                        icon: Icons.check_circle_outline_rounded,
                        accentColor: ServiceConstants.emeraldGreen,
                        trendBadge: 'Live',
                      ),
                      const SizedBox(width: 10),
                      ServiceStatCard(
                        title: 'Verified',
                        value: '${provider.verifiedProvidersCount}',
                        subtitle: 'Govt & KYC approved',
                        icon: Icons.verified_rounded,
                        accentColor: ServiceConstants.blueAzure,
                      ),
                      const SizedBox(width: 10),
                      ServiceStatCard(
                        title: 'Booked',
                        value: '${provider.totalBookingsCompleted}',
                        subtitle: 'Farm reservations',
                        icon: Icons.task_alt_rounded,
                        accentColor: ServiceConstants.amberMachinery,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Horizontal Category Filter Chips
                  _buildCategoryChips(provider, isDark),
                  const SizedBox(height: 12),

                  // Active Filter Badges with Quick Clear
                  if (provider.filters.hasActiveFilters)
                    _buildActiveFiltersIndicator(provider, isDark),
                ],
              ),
            ),
          ),

          // Listing Results
          if (provider.services.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(
                isDark: isDark,
                icon: Icons.search_off_rounded,
                title: 'No Agricultural Services Found',
                message:
                    'Try modifying your category, maximum rate, or location filters.',
                actionLabel: 'Reset All Filters',
                onAction: () {
                  _searchCtrl.clear();
                  provider.resetFilters();
                },
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final service = provider.services[index];
                    return ServiceCard(
                      service: service,
                      onTap: () {
                        context.push(
                          AppRoutes.agriServiceDetail,
                          extra: service,
                        );
                      },
                    );
                  },
                  childCount: provider.services.length,
                ),
              ),
            ),

          const SliverToBoxAdapter(
            child: SizedBox(height: 80),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 2: MY LISTED SERVICES (PROVIDER DASHBOARD)
  // -------------------------------------------------------------------------
  Widget _buildMyServicesTab(
    BuildContext context,
    AgriServicesProvider provider,
    bool isDark,
  ) {
    final myServices = provider.myServices;

    if (myServices.isEmpty) {
      return _buildEmptyState(
        isDark: isDark,
        icon: Icons.agriculture_rounded,
        title: 'You Have Not Listed Any Services Yet',
        message:
            'Offer your tractor, drone sprayer, harvesters, or agricultural labor to local farmers and start earning.',
        actionLabel: 'List Your Service Now',
        onAction: () => context.push(AppRoutes.addAgriService),
      );
    }

    return RefreshIndicator(
      color: ServiceConstants.amberMachinery,
      onRefresh: () => provider.loadMyServices(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: myServices.length + 1,
        itemBuilder: (context, index) {
          if (index == myServices.length) {
            return const SizedBox(height: 80);
          }
          final srv = myServices[index];
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: isDark ? ServiceConstants.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? ServiceConstants.borderGlow
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: ServiceConstants.amberMachinery
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          ServiceConstants.getCategoryIcon(srv.category),
                          color: ServiceConstants.amberMachinery,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              srv.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              '${srv.district}, ${srv.state} • ${srv.formattedPrice}',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white70 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (srv.isActive
                                  ? ServiceConstants.emeraldGreen
                                  : Colors.grey)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          srv.isActive ? 'ACTIVE' : 'PAUSED',
                          style: TextStyle(
                            color: srv.isActive
                                ? ServiceConstants.emeraldGreen
                                : Colors.grey,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Bookings: ${srv.bookingsCount}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () {
                              context.push(
                                AppRoutes.agriServiceDetail,
                                extra: srv,
                              );
                            },
                            icon: const Icon(Icons.visibility_outlined,
                                size: 16),
                            label: const Text('View Specs'),
                          ),
                          const SizedBox(width: 8),
                          Switch.adaptive(
                            value: srv.isActive,
                            activeThumbColor: ServiceConstants.emeraldGreen,
                            onChanged: (val) async {
                              await provider.updateServiceStatus(
                                  srv.id, val ? 'active' : 'paused');
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // TAB 3: MY SERVICE BOOKINGS (RESERVATIONS STATUS)
  // -------------------------------------------------------------------------
  Widget _buildMyBookingsTab(
    BuildContext context,
    AgriServicesProvider provider,
    bool isDark,
  ) {
    final bookings = provider.myBookings;

    if (bookings.isEmpty) {
      return _buildEmptyState(
        isDark: isDark,
        icon: Icons.event_available_rounded,
        title: 'No Bookings Recorded Yet',
        message:
            'Browse available machinery and tap "Reserve / Book" to submit an equipment rental reservation.',
        actionLabel: 'Explore Services',
        onAction: () => _tabController.animateTo(0),
      );
    }

    return RefreshIndicator(
      color: ServiceConstants.amberMachinery,
      onRefresh: () => provider.loadMyBookings(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: bookings.length + 1,
        itemBuilder: (context, index) {
          if (index == bookings.length) {
            return const SizedBox(height: 80);
          }
          final booking = bookings[index];
          return _buildBookingCard(booking, isDark);
        },
      ),
    );
  }

  Widget _buildBookingCard(ServiceBookingModel booking, bool isDark) {
    final statusColor = ServiceConstants.getBookingStatusColor(booking.status);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark ? ServiceConstants.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? ServiceConstants.borderGlow
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    booking.serviceTitle ?? 'Agricultural Service',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    booking.status.toUpperCase(),
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.calendar_today_rounded,
                  size: 14,
                  color: isDark ? Colors.white60 : Colors.black45,
                ),
                const SizedBox(width: 6),
                Text(
                  'Reserved Date: ${booking.bookingDate.toString().split(' ')[0]}',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
                const Spacer(),
                Text(
                  booking.formattedCost,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: ServiceConstants.emeraldGreen,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Job Scope: ${booking.areaOrHours.toStringAsFixed(1)} ${booking.unit}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            if (booking.notes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Notes: ${booking.notes}',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
              ),
            ],
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Client: ${booking.farmerName}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                IconButton.filledTonal(
                  icon: const Icon(Icons.phone_rounded, size: 18),
                  tooltip: 'Contact Details',
                  onPressed: () =>
                      _showContactDialog(booking.farmerPhone, booking.farmerName),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // SUB-WIDGETS: SEARCH BAR & CATEGORY CHIPS
  // -------------------------------------------------------------------------
  Widget _buildSearchBar(AgriServicesProvider provider, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? ServiceConstants.darkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? ServiceConstants.borderGlow : const Color(0xFFE2E8F0),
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
        controller: _searchCtrl,
        onChanged: provider.setSearchQuery,
        decoration: InputDecoration(
          hintText: 'Search tractors, drones, soil tests, harvesters...',
          hintStyle: TextStyle(
            fontSize: 14,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: ServiceConstants.amberMachinery,
          ),
          suffixIcon: _searchCtrl.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _searchCtrl.clear();
                    provider.setSearchQuery('');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }

  Widget _buildCategoryChips(AgriServicesProvider provider, bool isDark) {
    final categories = ServiceConstants.categories;
    final selected = provider.filters.category;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: categories.map((cat) {
          final isSelected =
              (cat == 'All' && selected.isEmpty) ||
                  selected == cat;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(cat),
              selected: isSelected,
              onSelected: (_) {
                if (cat == 'All') {
                  provider.setCategory('');
                } else {
                  provider.setCategory(cat);
                }
              },
              selectedColor: ServiceConstants.amberMachinery,
              backgroundColor: isDark
                  ? ServiceConstants.darkCard
                  : const Color(0xFFF1F5F9),
              labelStyle: TextStyle(
                color: isSelected
                    ? Colors.black
                    : (isDark ? Colors.white70 : Colors.black87),
                fontWeight:
                    isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 13,
              ),
              side: BorderSide(
                color: isSelected
                    ? ServiceConstants.amberMachinery
                    : (isDark
                        ? ServiceConstants.borderGlow
                        : const Color(0xFFE2E8F0)),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildActiveFiltersIndicator(
    AgriServicesProvider provider,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: ServiceConstants.amberMachinery.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.filter_list_rounded,
            size: 16,
            color: ServiceConstants.amberMachinery,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Filtered by: ${provider.filters.category.isNotEmpty ? provider.filters.category : "All Categories"} '
              '${provider.filters.state != null ? "• ${provider.filters.state}" : ""}',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          InkWell(
            onTap: () {
              _searchCtrl.clear();
              provider.resetFilters();
            },
            child: const Text(
              'Clear',
              style: TextStyle(
                color: ServiceConstants.amberMachinery,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // GENERIC EMPTY STATE
  // -------------------------------------------------------------------------
  Widget _buildEmptyState({
    required bool isDark,
    required IconData icon,
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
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
                color: ServiceConstants.amberMachinery.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 54,
                color: ServiceConstants.amberMachinery,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white60 : Colors.black54,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onAction,
              style: ElevatedButton.styleFrom(
                backgroundColor: ServiceConstants.amberMachinery,
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                actionLabel,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
