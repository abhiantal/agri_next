import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../models/crop_filter_model.dart';

class CropFilterSheet extends StatefulWidget {
  final CropFilterModel initialFilters;
  final ValueChanged<CropFilterModel> onApply;

  const CropFilterSheet({
    super.key,
    required this.initialFilters,
    required this.onApply,
  });

  static Future<void> show(
    BuildContext context, {
    required CropFilterModel initialFilters,
    required ValueChanged<CropFilterModel> onApply,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CropFilterSheet(
        initialFilters: initialFilters,
        onApply: onApply,
      ),
    );
  }

  @override
  State<CropFilterSheet> createState() => _CropFilterSheetState();
}

class _CropFilterSheetState extends State<CropFilterSheet> {
  late String _category;
  late String _qualityGrade;
  late String _state;
  late bool _onlyVerified;
  late bool _onlyBulkDiscount;
  late CropSortOption _sortBy;

  @override
  void initState() {
    super.initState();
    _category = widget.initialFilters.category;
    _qualityGrade = widget.initialFilters.qualityGrade ?? 'All';
    _state = widget.initialFilters.state ?? 'All';
    _onlyVerified = widget.initialFilters.onlyVerified;
    _onlyBulkDiscount = widget.initialFilters.onlyBulkDiscount;
    _sortBy = widget.initialFilters.sortBy;
  }

  void _reset() {
    setState(() {
      _category = 'All';
      _qualityGrade = 'All';
      _state = 'All';
      _onlyVerified = false;
      _onlyBulkDiscount = false;
      _sortBy = CropSortOption.newest;
    });
  }

  void _apply() {
    final updated = widget.initialFilters.copyWith(
      category: _category,
      qualityGrade: _qualityGrade == 'All' ? null : _qualityGrade,
      state: _state == 'All' ? null : _state,
      onlyVerified: _onlyVerified,
      onlyBulkDiscount: _onlyBulkDiscount,
      sortBy: _sortBy,
    );
    widget.onApply(updated);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F1711) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: isDark ? const Color(0xFF1E3322) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Notch Bar
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.black12,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.tune_rounded,
                            color: isDark
                                ? AppTheme.emeraldAccent
                                : AppTheme.primaryGreen,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Marketplace Filters',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: _reset,
                        child: Text(
                          'Reset',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const Divider(height: 1),

                // 1. Sort Order
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'SORT BY',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: CropSortOption.values.map((option) {
                      final selected = _sortBy == option;
                      return ChoiceChip(
                        label: Text(option.label),
                        selected: selected,
                        onSelected: (_) => setState(() => _sortBy = option),
                        selectedColor: isDark
                            ? AppTheme.emeraldAccent.withValues(alpha: 0.25)
                            : AppTheme.primaryGreen.withValues(alpha: 0.15),
                        backgroundColor: isDark
                            ? const Color(0xFF142419)
                            : const Color(0xFFF1F5F9),
                        labelStyle: TextStyle(
                          color: selected
                              ? (isDark
                                  ? AppTheme.emeraldAccent
                                  : AppTheme.primaryGreen)
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12,
                        ),
                        side: BorderSide(
                          color: selected
                              ? (isDark
                                  ? AppTheme.emeraldAccent
                                  : AppTheme.primaryGreen)
                              : Colors.transparent,
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // 2. Crop Category
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'CATEGORY',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: CropFilterModel.categories.map((cat) {
                      final selected = _category == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: selected,
                        onSelected: (_) => setState(() => _category = cat),
                        selectedColor: isDark
                            ? AppTheme.emeraldAccent.withValues(alpha: 0.25)
                            : AppTheme.primaryGreen.withValues(alpha: 0.15),
                        backgroundColor: isDark
                            ? const Color(0xFF142419)
                            : const Color(0xFFF1F5F9),
                        labelStyle: TextStyle(
                          color: selected
                              ? (isDark
                                  ? AppTheme.emeraldAccent
                                  : AppTheme.primaryGreen)
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12,
                        ),
                        side: BorderSide(
                          color: selected
                              ? (isDark
                                  ? AppTheme.emeraldAccent
                                  : AppTheme.primaryGreen)
                              : Colors.transparent,
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // 3. Quality Grade
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'QUALITY GRADE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: CropFilterModel.qualityGrades.map((grade) {
                      final selected = _qualityGrade == grade;
                      return ChoiceChip(
                        label: Text(grade),
                        selected: selected,
                        onSelected: (_) => setState(() => _qualityGrade = grade),
                        selectedColor: isDark
                            ? const Color(0xFFF59E0B).withValues(alpha: 0.25)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.15),
                        backgroundColor: isDark
                            ? const Color(0xFF142419)
                            : const Color(0xFFF1F5F9),
                        labelStyle: TextStyle(
                          color: selected
                              ? const Color(0xFFD97706)
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12,
                        ),
                        side: BorderSide(
                          color: selected
                              ? const Color(0xFFD97706)
                              : Colors.transparent,
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // 4. Region / State
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    'FARM LOCATION (STATE)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: CropFilterModel.indianStates.map((st) {
                      final selected = _state == st;
                      return ChoiceChip(
                        label: Text(st),
                        selected: selected,
                        onSelected: (_) => setState(() => _state = st),
                        selectedColor: isDark
                            ? const Color(0xFF0284C7).withValues(alpha: 0.25)
                            : const Color(0xFF0284C7).withValues(alpha: 0.15),
                        backgroundColor: isDark
                            ? const Color(0xFF142419)
                            : const Color(0xFFF1F5F9),
                        labelStyle: TextStyle(
                          color: selected
                              ? const Color(0xFF0284C7)
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF334155)),
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12,
                        ),
                        side: BorderSide(
                          color: selected
                              ? const Color(0xFF0284C7)
                              : Colors.transparent,
                        ),
                      );
                    }).toList(),
                  ),
                ),

                // 5. Switches (Verified & Bulk Discount)
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text('Verified Produce Only'),
                  subtitle: const Text('Directly inspected farm harvests'),
                  value: _onlyVerified,
                  activeThumbColor: AppTheme.emeraldAccent,
                  onChanged: (v) => setState(() => _onlyVerified = v),
                ),
                SwitchListTile(
                  title: const Text('Bulk Discount Available'),
                  subtitle: const Text('Wholesale orders with negotiable rates'),
                  value: _onlyBulkDiscount,
                  activeThumbColor: AppTheme.emeraldAccent,
                  onChanged: (v) => setState(() => _onlyBulkDiscount = v),
                ),

                // Apply Button
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _apply,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark
                            ? AppTheme.emeraldAccent
                            : AppTheme.primaryGreen,
                        foregroundColor:
                            isDark ? const Color(0xFF04210D) : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Apply Filters',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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
}
