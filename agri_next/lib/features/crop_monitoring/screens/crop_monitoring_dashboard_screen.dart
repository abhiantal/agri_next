import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/routes/app_routes.dart';
import '../providers/crop_monitoring_provider.dart';
import '../utils/crop_monitoring_constants.dart';
import '../widgets/crop_card.dart';
import '../widgets/crop_stat_card.dart';

class CropMonitoringDashboardScreen extends StatefulWidget {
  const CropMonitoringDashboardScreen({super.key});

  @override
  State<CropMonitoringDashboardScreen> createState() =>
      _CropMonitoringDashboardScreenState();
}

class _CropMonitoringDashboardScreenState
    extends State<CropMonitoringDashboardScreen> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<CropMonitoringProvider>();

    return Scaffold(
      backgroundColor:
          isDark ? CropMonitoringConstants.deepBg : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Crop & Field Monitoring',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            Text(
              'फसल स्वास्थ्य एवं विकास निगरानी • Precision Telemetry',
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? CropMonitoringConstants.neonEmerald
                    : const Color(0xFF047857),
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh Telemetry',
            onPressed: () => provider.loadCrops(refresh: true),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: CropMonitoringConstants.neonEmerald,
        onRefresh: () => provider.loadCrops(refresh: true),
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Search Bar
                    _buildSearchBar(provider, isDark),
                    const SizedBox(height: 14),

                    // Top Vital Overview Metrics
                    Row(
                      children: [
                        CropStatCard(
                          title: 'Monitored Land',
                          value: '${provider.totalAcresMonitored.toStringAsFixed(1)} Ac',
                          subtitle: '${provider.allCrops.length} Active Plots',
                          icon: Icons.landscape_rounded,
                          accentColor: CropMonitoringConstants.neonEmerald,
                          trendBadge: 'Active',
                        ),
                        const SizedBox(width: 10),
                        CropStatCard(
                          title: 'Healthy Crops',
                          value: '${provider.healthyCropsCount}',
                          subtitle: 'Good Vigor',
                          icon: Icons.check_circle_outline_rounded,
                          accentColor: CropMonitoringConstants.cyanGlow,
                        ),
                        const SizedBox(width: 10),
                        CropStatCard(
                          title: 'Action Alerts',
                          value: '${provider.attentionRequiredCount}',
                          subtitle: 'Need Attention',
                          icon: Icons.warning_amber_rounded,
                          accentColor: provider.attentionRequiredCount > 0
                              ? CropMonitoringConstants.vitalAmber
                              : CropMonitoringConstants.sensorBlue,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Filter Chips
                    _buildFilterChips(provider, isDark),
                  ],
                ),
              ),
            ),

            // Monitored Fields List
            if (provider.isLoading && provider.crops.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(
                    color: CropMonitoringConstants.neonEmerald,
                  ),
                ),
              )
            else if (provider.crops.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildEmptyState(
                  isDark: isDark,
                  onAddCrop: () => context.push(AppRoutes.addCropMonitoring),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final crop = provider.crops[index];
                      return CropCard(
                        crop: crop,
                        onTap: () {
                          provider.selectCrop(crop);
                          context.push(
                            AppRoutes.cropMonitoringDetail,
                            extra: crop,
                          );
                        },
                      );
                    },
                    childCount: provider.crops.length,
                  ),
                ),
              ),

            const SliverToBoxAdapter(
              child: SizedBox(height: 80),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.addCropMonitoring),
        backgroundColor: CropMonitoringConstants.neonEmerald,
        foregroundColor: Colors.black,
        elevation: 6,
        icon: const Icon(Icons.add_location_alt_rounded, size: 22),
        label: const Text(
          'Register New Field',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
    );
  }

  Widget _buildSearchBar(CropMonitoringProvider provider, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? CropMonitoringConstants.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? CropMonitoringConstants.borderGlow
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
        controller: _searchCtrl,
        onChanged: provider.setSearchQuery,
        decoration: InputDecoration(
          hintText: 'Search fields, crops (Wheat, Paddy), or varieties...',
          hintStyle: TextStyle(
            fontSize: 14,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: CropMonitoringConstants.neonEmerald,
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

  Widget _buildFilterChips(CropMonitoringProvider provider, bool isDark) {
    final filters = [
      {'key': 'all', 'label': 'All Fields (${provider.allCrops.length})'},
      {'key': 'healthy', 'label': 'Healthy / उत्तम (${provider.healthyCropsCount})'},
      {'key': 'attention', 'label': 'Attention / ध्यान दें (${provider.attentionRequiredCount})'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((f) {
          final isSelected = provider.filterStatus == f['key'];

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(f['label']!),
              selected: isSelected,
              onSelected: (_) => provider.filterByStatus(f['key']!),
              selectedColor: CropMonitoringConstants.neonEmerald,
              backgroundColor: isDark
                  ? CropMonitoringConstants.cardDark
                  : const Color(0xFFF1F5F9),
              labelStyle: TextStyle(
                color: isSelected
                    ? Colors.black
                    : (isDark ? Colors.white70 : Colors.black87),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontSize: 13,
              ),
              side: BorderSide(
                color: isSelected
                    ? CropMonitoringConstants.neonEmerald
                    : (isDark
                        ? CropMonitoringConstants.borderGlow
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

  Widget _buildEmptyState({
    required bool isDark,
    required VoidCallback onAddCrop,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: CropMonitoringConstants.neonEmerald.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.satellite_alt_rounded,
                size: 54,
                color: CropMonitoringConstants.neonEmerald,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'No Crops Under Monitoring',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Register your farm plots to track Days After Sowing, soil moisture index, growth stages, and disease stress.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white60 : Colors.black54,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onAddCrop,
              style: ElevatedButton.styleFrom(
                backgroundColor: CropMonitoringConstants.neonEmerald,
                foregroundColor: Colors.black,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.add_location_alt_rounded, size: 18),
              label: const Text(
                'Register First Field',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
