import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/futuristic_loading_indicator.dart';
import '../models/mandi_price_model.dart';
import '../providers/mandi_price_provider.dart';
import '../widgets/mandi_filter_sheet.dart';
import '../widgets/mandi_price_card.dart';
import '../widgets/mandi_price_ticker.dart';
import '../widgets/mandi_trend_dialog.dart';

class MandiPricesScreen extends StatefulWidget {
  const MandiPricesScreen({super.key});

  @override
  State<MandiPricesScreen> createState() => _MandiPricesScreenState();
}

class _MandiPricesScreenState extends State<MandiPricesScreen> {
  final TextEditingController _searchController = TextEditingController();

  final List<Map<String, dynamic>> _categories = [
    {'label': 'सभी (All)', 'category': CommodityCategory.all},
    {'label': '🌾 अनाज (Cereals)', 'category': CommodityCategory.cereals},
    {'label': '🥣 दालें (Pulses)', 'category': CommodityCategory.pulses},
    {'label': '🌻 तिलहन (Oilseeds)', 'category': CommodityCategory.oilseeds},
    {'label': '🥔 सब्जियां (Vegetables)', 'category': CommodityCategory.vegetables},
    {'label': '🍎 फल (Fruits)', 'category': CommodityCategory.fruits},
    {'label': '☁️ व्यापारिक (Commercial)', 'category': CommodityCategory.commercial},
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MandiPriceProvider>().loadPrices();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<MandiPriceProvider>();
    final records = provider.filteredPrices;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.storefront_rounded, color: Colors.white, size: 22),
            SizedBox(width: 8),
            Text(
              'मंडी भाव (Mandi Rates)',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded, color: Colors.white),
            tooltip: 'फिल्टर करें',
            onPressed: () {
              MandiFilterSheet.show(
                context,
                currentFilter: provider.filter,
                availableStates: provider.availableStates,
                onApply: provider.applyFilter,
                onReset: provider.resetFilter,
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            tooltip: 'ताज़ा करें',
            onPressed: () => provider.loadPrices(refresh: true),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Live Commodity Ticker
            MandiPriceTicker(
              records: provider.allPrices,
              onTap: (item) => MandiTrendDialog.show(context, item),
            ),

            // Search Bar & Filter Chips
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: isDark ? const Color(0xFF0F172A) : Colors.white,
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: provider.setSearchQuery,
                    decoration: InputDecoration(
                      hintText: 'फसल, मंडी, जिला या राज्य खोजें...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () {
                                _searchController.clear();
                                provider.setSearchQuery('');
                              },
                            )
                          : null,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                      filled: true,
                      fillColor: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFF8FAFC),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Commodity Categories Carousel
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final cat = _categories[index];
                        final isSelected =
                            provider.filter.category == cat['category'];

                        return ChoiceChip(
                          label: Text(cat['label']),
                          selected: isSelected,
                          onSelected: (_) =>
                              provider.setCategory(cat['category']),
                          selectedColor: AppTheme.primaryGreen,
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSelected ? Colors.white : null,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            // Content Area
            Expanded(
              child: ResponsivePageShell(
                child: provider.isLoading
                    ? const Center(
                        child: FuturisticLoadingIndicator(radius: 20),
                      )
                    : provider.errorMessage != null
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.error_outline_rounded,
                                  color: AppTheme.dangerAlert,
                                  size: 40,
                                ),
                                const SizedBox(height: 10),
                                Text(provider.errorMessage!),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: () =>
                                      provider.loadPrices(refresh: true),
                                  child: const Text('पुनः प्रयास करें'),
                                ),
                              ],
                            ),
                          )
                        : records.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.search_off_rounded,
                                      size: 48,
                                      color: Colors.grey,
                                    ),
                                    const SizedBox(height: 12),
                                    const Text(
                                      'कोई मंडी रिकॉर्ड नहीं मिला',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    const Text('कृपया अपने खोज या फिल्टर बदलें'),
                                    const SizedBox(height: 12),
                                    TextButton(
                                      onPressed: provider.resetFilter,
                                      child: const Text('सभी फिल्टर हटाएं'),
                                    ),
                                  ],
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: () =>
                                    provider.loadPrices(refresh: true),
                                child: ListView.builder(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  itemCount: records.length,
                                  itemBuilder: (context, index) {
                                    final record = records[index];
                                    return MandiPriceCard(
                                      record: record,
                                      onTap: () => MandiTrendDialog.show(
                                        context,
                                        record,
                                      ),
                                      onBookmarkToggle: () => provider
                                          .toggleBookmark(record.id),
                                    );
                                  },
                                ),
                              ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.agroMitra),
        backgroundColor: AppTheme.primaryGreen,
        icon: const Icon(Icons.psychology_rounded, color: Colors.white),
        label: const Text(
          'AgroMitra से पूछें',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
