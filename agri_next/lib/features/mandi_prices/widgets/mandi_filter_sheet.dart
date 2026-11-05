import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../models/mandi_price_model.dart';

class MandiFilterSheet extends StatefulWidget {
  final MandiFilterModel currentFilter;
  final List<String> availableStates;
  final ValueChanged<MandiFilterModel> onApply;
  final VoidCallback onReset;

  const MandiFilterSheet({
    super.key,
    required this.currentFilter,
    required this.availableStates,
    required this.onApply,
    required this.onReset,
  });

  static void show(
    BuildContext context, {
    required MandiFilterModel currentFilter,
    required List<String> availableStates,
    required ValueChanged<MandiFilterModel> onApply,
    required VoidCallback onReset,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => MandiFilterSheet(
        currentFilter: currentFilter,
        availableStates: availableStates,
        onApply: onApply,
        onReset: onReset,
      ),
    );
  }

  @override
  State<MandiFilterSheet> createState() => _MandiFilterSheetState();
}

class _MandiFilterSheetState extends State<MandiFilterSheet> {
  late String? _selectedState;
  late MandiSortOption _selectedSort;
  late bool _onlyFavorites;

  @override
  void initState() {
    super.initState();
    _selectedState = widget.currentFilter.state;
    _selectedSort = widget.currentFilter.sortBy;
    _onlyFavorites = widget.currentFilter.onlyFavorites;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'मंडी फिल्टर और क्रमबद्ध करें',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: () {
                  widget.onReset();
                  Navigator.pop(context);
                },
                child: const Text('रीसेट करें'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          const Text('राज्य चुनें:', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: _selectedState,
            decoration: InputDecoration(
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            hint: const Text('सभी राज्य (All States)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('सभी राज्य')),
              ...widget.availableStates.map(
                (s) => DropdownMenuItem(value: s, child: Text(s)),
              ),
            ],
            onChanged: (val) => setState(() => _selectedState = val),
          ),

          const SizedBox(height: 16),

          const Text('क्रमबद्ध करें (Sort By):', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildSortChip('भाव: उच्चतम से निम्न', MandiSortOption.priceHighToLow),
              _buildSortChip('भाव: निम्न से उच्चतम', MandiSortOption.priceLowToHigh),
              _buildSortChip('सर्वाधिक बदलाव (%)', MandiSortOption.highestChange),
              _buildSortChip('सर्वाधिक आवक (टन)', MandiSortOption.highestArrivals),
            ],
          ),

          const SizedBox(height: 16),

          CheckboxListTile(
            title: const Text('केवल पसंदीदा मंडियां दिखाएं'),
            value: _onlyFavorites,
            contentPadding: EdgeInsets.zero,
            onChanged: (val) => setState(() => _onlyFavorites = val ?? false),
          ),

          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryGreen,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                widget.onApply(
                  widget.currentFilter.copyWith(
                    state: _selectedState,
                    sortBy: _selectedSort,
                    onlyFavorites: _onlyFavorites,
                  ),
                );
                Navigator.pop(context);
              },
              child: const Text(
                'लागू करें (Apply Filter)',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSortChip(String label, MandiSortOption option) {
    final isSelected = _selectedSort == option;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedSort = option),
      selectedColor: AppTheme.primaryGreen.withValues(alpha: 0.15),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? AppTheme.primaryGreen : null,
      ),
    );
  }
}
