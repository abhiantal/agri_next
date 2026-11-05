import 'package:flutter/material.dart';
import '../models/service_filter_model.dart';
import '../utils/service_constants.dart';

class ServiceFilterSheet extends StatefulWidget {
  final ServiceFilterModel initialFilters;
  final ValueChanged<ServiceFilterModel> onApply;

  const ServiceFilterSheet({
    super.key,
    required this.initialFilters,
    required this.onApply,
  });

  static Future<void> show(
    BuildContext context, {
    required ServiceFilterModel initialFilters,
    required ValueChanged<ServiceFilterModel> onApply,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ServiceFilterSheet(
        initialFilters: initialFilters,
        onApply: onApply,
      ),
    );
  }

  @override
  State<ServiceFilterSheet> createState() => _ServiceFilterSheetState();
}

class _ServiceFilterSheetState extends State<ServiceFilterSheet> {
  late String _selectedCategory;
  late String? _selectedState;
  late bool _onlyVerified;
  late bool _onlyImmediate;
  late String _sortBy;

  @override
  void initState() {
    super.initState();
    final f = widget.initialFilters;
    _selectedCategory = f.category;
    _selectedState = f.state;
    _onlyVerified = f.onlyVerified;
    _onlyImmediate = f.onlyImmediate;
    _sortBy = f.sortBy;
  }

  void _reset() {
    setState(() {
      _selectedCategory = 'All';
      _selectedState = null;
      _onlyVerified = false;
      _onlyImmediate = false;
      _sortBy = 'popular';
    });
  }

  void _apply() {
    final updated = widget.initialFilters.copyWith(
      category: _selectedCategory,
      state: _selectedState,
      onlyVerified: _onlyVerified,
      onlyImmediate: _onlyImmediate,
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
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: isDark ? ServiceConstants.deepBg : Colors.white,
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
                        color: ServiceConstants.amberMachinery
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.tune_rounded,
                        color: ServiceConstants.amberMachinery,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Filter Farm Services',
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

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader('Sort Services By', isDark),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildChip(
                        label: 'Most Popular',
                        selected: _sortBy == 'popular',
                        onSelected: () => setState(() => _sortBy = 'popular'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Highest Rated ★',
                        selected: _sortBy == 'rating',
                        onSelected: () => setState(() => _sortBy = 'rating'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Price: Low to High',
                        selected: _sortBy == 'price_low',
                        onSelected: () => setState(() => _sortBy = 'price_low'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Price: High to Low',
                        selected: _sortBy == 'price_high',
                        onSelected: () =>
                            setState(() => _sortBy = 'price_high'),
                        isDark: isDark,
                      ),
                      _buildChip(
                        label: 'Newest Listed',
                        selected: _sortBy == 'newest',
                        onSelected: () => setState(() => _sortBy = 'newest'),
                        isDark: isDark,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  _buildSectionHeader('Service & Equipment Category', isDark),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: ServiceConstants.categories.map((cat) {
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

                  _buildSectionHeader('Operating State / Region', isDark),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? ServiceConstants.darkCard
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? ServiceConstants.borderGlow
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedState ?? 'All',
                        isExpanded: true,
                        dropdownColor: isDark
                            ? ServiceConstants.darkCard
                            : Colors.white,
                        items: ServiceConstants.states.map((s) {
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

                  _buildSectionHeader('Provider Credentials & Urgency', isDark),
                  SwitchListTile(
                    title: const Text('Verified Operators Only'),
                    subtitle: const Text('Show certified pilots and experienced machine owners'),
                    value: _onlyVerified,
                    activeThumbColor: ServiceConstants.amberMachinery,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _onlyVerified = v),
                  ),
                  SwitchListTile(
                    title: const Text('Same Day / Immediate Availability'),
                    subtitle: const Text('Filter for machinery ready to deploy today'),
                    value: _onlyImmediate,
                    activeThumbColor: ServiceConstants.amberMachinery,
                    contentPadding: EdgeInsets.zero,
                    onChanged: (v) => setState(() => _onlyImmediate = v),
                  ),
                ],
              ),
            ),
          ),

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
                  backgroundColor: ServiceConstants.amberMachinery,
                  foregroundColor: const Color(0xFF0F172A),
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
              ? ServiceConstants.amberMachinery
              : isDark
                  ? ServiceConstants.darkCard
                  : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? ServiceConstants.orangeGlow
                : isDark
                    ? ServiceConstants.borderGlow
                    : const Color(0xFFCBD5E1),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected
                ? const Color(0xFF0F172A)
                : isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}
