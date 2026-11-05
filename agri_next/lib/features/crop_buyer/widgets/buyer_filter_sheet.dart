import 'package:flutter/material.dart';
import '../models/buyer_filter_model.dart';
import '../utils/buyer_constants.dart';

class BuyerFilterSheet extends StatefulWidget {
  final BuyerFilterModel initialFilters;
  final ValueChanged<BuyerFilterModel> onApply;

  const BuyerFilterSheet({
    super.key,
    required this.initialFilters,
    required this.onApply,
  });

  static Future<void> show(
    BuildContext context, {
    required BuyerFilterModel initialFilters,
    required ValueChanged<BuyerFilterModel> onApply,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BuyerFilterSheet(
        initialFilters: initialFilters,
        onApply: onApply,
      ),
    );
  }

  @override
  State<BuyerFilterSheet> createState() => _BuyerFilterSheetState();
}

class _BuyerFilterSheetState extends State<BuyerFilterSheet> {
  late String _selectedCategory;
  late String? _selectedState;
  late String? _selectedQualityGrade;
  late String? _selectedTimeline;
  late bool _onlyOrganic;
  late bool _onlyVerified;
  late String _sortBy;
  final TextEditingController _minPriceCtrl = TextEditingController();
  final TextEditingController _maxPriceCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final f = widget.initialFilters;
    _selectedCategory = f.category;
    _selectedState = f.state;
    _selectedQualityGrade = f.qualityGrade;
    _selectedTimeline = f.timeline;
    _onlyOrganic = f.onlyOrganic;
    _onlyVerified = f.onlyVerified;
    _sortBy = f.sortBy;
    if (f.minPrice != null) _minPriceCtrl.text = f.minPrice!.toStringAsFixed(0);
    if (f.maxPrice != null) _maxPriceCtrl.text = f.maxPrice!.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _minPriceCtrl.dispose();
    _maxPriceCtrl.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _selectedCategory = 'All';
      _selectedState = null;
      _selectedQualityGrade = null;
      _selectedTimeline = null;
      _onlyOrganic = false;
      _onlyVerified = false;
      _sortBy = 'newest';
      _minPriceCtrl.clear();
      _maxPriceCtrl.clear();
    });
  }

  void _apply() {
    final double? minP = double.tryParse(_minPriceCtrl.text.trim());
    final double? maxP = double.tryParse(_maxPriceCtrl.text.trim());

    final updated = widget.initialFilters.copyWith(
      category: _selectedCategory,
      state: _selectedState,
      qualityGrade: _selectedQualityGrade,
      timeline: _selectedTimeline,
      minPrice: minP,
      maxPrice: maxP,
      onlyOrganic: _onlyOrganic,
      onlyVerified: _onlyVerified,
      sortBy: _sortBy,
    );

    widget.onApply(updated);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: isDark ? BuyerConstants.deepNavy : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 25,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header Drag Handle
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black12,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 14),

          // Title Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: BuyerConstants.cyanNeon.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.filter_list_rounded,
                        color: BuyerConstants.cyanNeon,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Filter Crop Demands',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: _reset,
                  child: const Text(
                    'Reset All',
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Scrollable filter options
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Sort By
                  _buildSectionHeader('Sort Results By', isDark),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip(
                        label: 'Newest First',
                        selected: _sortBy == 'newest',
                        onSelected: () => setState(() => _sortBy = 'newest'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Highest Price',
                        selected: _sortBy == 'price_high',
                        onSelected: () =>
                            setState(() => _sortBy = 'price_high'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Lowest Price',
                        selected: _sortBy == 'price_low',
                        onSelected: () => setState(() => _sortBy = 'price_low'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Bulk Quantity',
                        selected: _sortBy == 'quantity_high',
                        onSelected: () =>
                            setState(() => _sortBy = 'quantity_high'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Urgent Demands',
                        selected: _sortBy == 'urgency',
                        onSelected: () => setState(() => _sortBy = 'urgency'),
                        isDark: isDark,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 2. Crop Category
                  _buildSectionHeader('Crop Category', isDark),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: BuyerConstants.categories.map((cat) {
                      return _buildChip(
                        label: cat,
                        selected: _selectedCategory == cat,
                        onSelected: () =>
                            setState(() => _selectedCategory = cat),
                        isDark: isDark,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // 3. Price Bracket (₹ / Quintal)
                  _buildSectionHeader(
                      'Target Price Range (₹ / Quintal)', isDark),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _minPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Min Price (₹)',
                            filled: true,
                            fillColor: isDark
                                ? BuyerConstants.darkCard
                                : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _maxPriceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Max Price (₹)',
                            filled: true,
                            fillColor: isDark
                                ? BuyerConstants.darkCard
                                : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 4. Delivery State
                  _buildSectionHeader('Delivery Location (State)', isDark),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? BuyerConstants.darkCard
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? BuyerConstants.borderGlow
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedState ?? 'All',
                        isExpanded: true,
                        dropdownColor: isDark
                            ? BuyerConstants.darkCard
                            : Colors.white,
                        items: BuyerConstants.indianStates.map((s) {
                          return DropdownMenuItem<String>(
                            value: s,
                            child: Text(s),
                          );
                        }).toList(),
                        onChanged: (val) {
                          setState(() {
                            _selectedState = val == 'All' ? null : val;
                          });
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // 5. Urgency / Timeline
                  _buildSectionHeader('Delivery Timeline', isDark),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip(
                        label: 'All Timelines',
                        selected: _selectedTimeline == null,
                        onSelected: () =>
                            setState(() => _selectedTimeline = null),
                        isDark: isDark,
                      ),
                      ...BuyerConstants.timelines.map((time) {
                        return _buildChip(
                          label: time,
                          selected: _selectedTimeline == time,
                          onSelected: () =>
                              setState(() => _selectedTimeline = time),
                          isDark: isDark,
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 6. Quality Grade
                  _buildSectionHeader('Quality Grade', isDark),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip(
                        label: 'All Grades',
                        selected: _selectedQualityGrade == null,
                        onSelected: () =>
                            setState(() => _selectedQualityGrade = null),
                        isDark: isDark,
                      ),
                      ...BuyerConstants.qualityGrades.map((grade) {
                        return _buildChip(
                          label: grade,
                          selected: _selectedQualityGrade == grade,
                          onSelected: () =>
                              setState(() => _selectedQualityGrade = grade),
                          isDark: isDark,
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // 7. Toggles
                  _buildSectionHeader('Preferences', isDark),
                  SwitchListTile(
                    title: const Text('Organic Certified Only'),
                    subtitle: const Text('Only show buyers looking for organic produce'),
                    value: _onlyOrganic,
                    activeThumbColor: BuyerConstants.cyanNeon,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _onlyOrganic = v),
                  ),
                  SwitchListTile(
                    title: const Text('Verified Institutional Buyers Only'),
                    subtitle: const Text('Only show KYC verified corporate buyers & millers'),
                    value: _onlyVerified,
                    activeThumbColor: BuyerConstants.cyanNeon,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _onlyVerified = v),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),

          // Bottom Apply Button
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              12 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _apply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: BuyerConstants.blueAzure,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 4,
                ),
                child: const Text(
                  'Apply Filters',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _buildChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onSelected,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? BuyerConstants.blueAzure
              : isDark
                  ? BuyerConstants.darkCard
                  : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? BuyerConstants.cyanNeon
                : isDark
                    ? BuyerConstants.borderGlow
                    : const Color(0xFFCBD5E1),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected
                ? Colors.white
                : isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}
