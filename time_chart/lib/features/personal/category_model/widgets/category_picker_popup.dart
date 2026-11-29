// lib/features/personal/post_shared/task_model/category_model/message_bubbles/category_picker_popup.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../models/category_model.dart';
import '../providers/category_provider.dart';
import 'create_category_dialog.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class CategoryPickerResult {
  final Category category;
  final String? subType;

  CategoryPickerResult({required this.category, this.subType});

  String get categoryId => category.id;
  String get categoryType => category.categoryType;
  String get categoryIcon => category.icon;
  String get categoryColor => category.color;
}

class CategoryPickerPopup {
  /// Show category_model picker as bottom sheet
  static Future<CategoryPickerResult?> show({
    required BuildContext context,
    required String categoryFor,
    CategoryPickerResult? initialSelection,
    bool showSubTypeSelector = true,
    bool allowCreate = true,
  }) async {
    return await showModalBottomSheet<CategoryPickerResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      useSafeArea: true,
      builder: (context) => CategoryPickerSheet(
        categoryFor: categoryFor,
        initialSelection: initialSelection,
        showSubTypeSelector: showSubTypeSelector,
        allowCreate: allowCreate,
      ),
    );
  }

  /// Show category_model picker as dialog (alternative)
  static Future<CategoryPickerResult?> showAsDialog({
    required BuildContext context,
    required String categoryFor,
    CategoryPickerResult? initialSelection,
    bool showSubTypeSelector = true,
    bool allowCreate = true,
  }) async {
    return await showDialog<CategoryPickerResult?>(
      context: context,
      barrierDismissible: true,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
            maxWidth: 500,
          ),
          child: CategoryPickerContent(
            categoryFor: categoryFor,
            initialSelection: initialSelection,
            showSubTypeSelector: showSubTypeSelector,
            allowCreate: allowCreate,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// BOTTOM SHEET
// ============================================================

class CategoryPickerSheet extends StatelessWidget {
  final String categoryFor;
  final CategoryPickerResult? initialSelection;
  final bool showSubTypeSelector;
  final bool allowCreate;

  const CategoryPickerSheet({
    super.key,
    required this.categoryFor,
    this.initialSelection,
    this.showSubTypeSelector = true,
    this.allowCreate = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                top: false,
                child: CategoryPickerContent(
                  categoryFor: categoryFor,
                  initialSelection: initialSelection,
                  showSubTypeSelector: showSubTypeSelector,
                  allowCreate: allowCreate,
                  scrollController: scrollController,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================================================
// MAIN CONTENT
// ============================================================

class CategoryPickerContent extends StatefulWidget {
  final String categoryFor;
  final CategoryPickerResult? initialSelection;
  final bool showSubTypeSelector;
  final bool allowCreate;
  final ScrollController? scrollController;

  const CategoryPickerContent({
    super.key,
    required this.categoryFor,
    this.initialSelection,
    this.showSubTypeSelector = true,
    this.allowCreate = true,
    this.scrollController,
  });

  @override
  State<CategoryPickerContent> createState() => _CategoryPickerContentState();
}

class _CategoryPickerContentState extends State<CategoryPickerContent> {
  final TextEditingController _searchController = TextEditingController();
  Category? _selectedCategory;
  String? _selectedSubType;
  String _searchQuery = '';
  bool _showOnlyUserCategories = false;

  @override
  void initState() {
    super.initState();
    _initializeSelection();
    _loadCategories();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _initializeSelection() {
    if (widget.initialSelection != null) {
      _selectedCategory = widget.initialSelection!.category;
      _selectedSubType = widget.initialSelection!.subType;
    }
  }

  void _loadCategories() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CategoryProvider>().loadCategoriesByType(widget.categoryFor);
    });
  }

  List<Category> _getFilteredCategories(CategoryProvider provider) {
    var categories = provider.getCategoriesByType(widget.categoryFor);

    // Filter by user/global
    if (_showOnlyUserCategories) {
      categories = categories.where((cat) => !cat.isGlobal).toList();
    }

    // Filter by search query - CLIENT SIDE
    if (_searchQuery.isNotEmpty) {
      final lowerQuery = _searchQuery.toLowerCase();
      categories = categories.where((cat) {
        final matchesName = cat.categoryType.toLowerCase().contains(lowerQuery);
        final matchesDescription =
            cat.description?.toLowerCase().contains(lowerQuery) ?? false;
        return matchesName || matchesDescription;
      }).toList();
    }

    return categories;
  }

  void _selectCategory(Category category) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCategory = category;
      // Reset sub-type if new category doesn't have the previously selected sub-type
      if (_selectedSubType != null &&
          !category.subTypes.contains(_selectedSubType)) {
        _selectedSubType = null;
      }
    });
  }

  void _selectSubType(String? subType) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedSubType = subType;
    });
  }

  void _confirmSelection() {
    if (_selectedCategory == null) {
      AppSnackbar.warning('Please select a category');
      return;
    }

    HapticFeedback.lightImpact();
    Navigator.pop(
      context,
      CategoryPickerResult(
        category: _selectedCategory!,
        subType: _selectedSubType,
      ),
    );
  }

  Future<void> _createNewCategory() async {
    final result = await showDialog<Category>(
      context: context,
      builder: (context) =>
          CreateCategoryDialog(categoryFor: widget.categoryFor),
    );

    if (result != null && mounted) {
      final categoryProvider = context.read<CategoryProvider>();
      await categoryProvider.refreshCategories(widget.categoryFor);
      if (!mounted) return;
      setState(() {
        _selectedCategory = result;
        _selectedSubType = null;
      });
    }
  }

  Future<void> _editCategory(Category category) async {
    final result = await showDialog<Category>(
      context: context,
      builder: (context) => CreateCategoryDialog(
        categoryFor: widget.categoryFor,
        initialCategory: category,
      ),
    );

    if (result != null && mounted) {
      final categoryProvider = context.read<CategoryProvider>();
      await categoryProvider.refreshCategories(widget.categoryFor);
      if (!mounted) return;
      setState(() {
        _selectedCategory = result;
      });
    }
  }

  Future<void> _deleteCategory(Category category) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category'),
        content: Text(
          'Are you sure you want to delete "${category.categoryType}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final categoryProvider = context.read<CategoryProvider>();
      final success = await categoryProvider.deleteCategory(category.id);
      if (!mounted) return;
      if (success) {
        AppSnackbar.success('Category deleted');
        if (_selectedCategory?.id == category.id) {
          setState(() {
            _selectedCategory = null;
            _selectedSubType = null;
          });
        }
      } else {
        AppSnackbar.error(
          categoryProvider.error ?? 'Failed to delete category',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      children: [
        StandardBottomSheetHeader(
          title: 'Select Category',
          subtitle: CategoryForType.getDisplayName(widget.categoryFor),
          icon: Icons.category_rounded,
          showDragHandle: true,
        ),

        const SizedBox(height: 8),

        // Search Bar
        _buildSearchBar(context, colorScheme, isDark),

        // Filter Pills & "+ NEW" Button Row
        _buildFilterRow(context, colorScheme, isDark),

        Divider(
          height: 1,
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outline.withValues(alpha: 0.15),
        ),

        // Categories List
        Expanded(
          child: Consumer<CategoryProvider>(
            builder: (context, categoryProvider, _) {
              if (categoryProvider.isLoading) {
                return const Center(child: FuturisticLoadingIndicator());
              }

              final filteredCategories = _getFilteredCategories(
                categoryProvider,
              );

              if (filteredCategories.isEmpty) {
                if (categoryProvider.error != null) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 48,
                              color: colorScheme.error,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              categoryProvider.error!,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => categoryProvider
                                  .refreshCategories(widget.categoryFor),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                return _buildEmptyState(context, isDark);
              }

              return ListView.builder(
                controller: widget.scrollController,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: filteredCategories.length,
                itemBuilder: (context, index) {
                  final category = filteredCategories[index];
                  final isSelected = _selectedCategory?.id == category.id;

                  return _CategoryCard(
                    category: category,
                    isSelected: isSelected,
                    isDark: isDark,
                    onTap: () => _selectCategory(category),
                    onEdit: category.isGlobal
                        ? null
                        : () => _editCategory(category),
                    onDelete: category.isGlobal
                        ? null
                        : () => _deleteCategory(category),
                  );
                },
              );
            },
          ),
        ),

        // Sub-Type Selector (if applicable)
        if (widget.showSubTypeSelector &&
            _selectedCategory != null &&
            _selectedCategory!.subTypes.isNotEmpty)
          _buildSubTypeSelector(context, isDark),

        // Confirm Selection Button
        if (_selectedCategory != null) _buildConfirmButton(context, isDark),
      ],
    );
  }

  Widget _buildSearchBar(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF18181A)
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.outlineVariant,
            width: 1,
          ),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          style: TextStyle(
            color: isDark ? Colors.white : colorScheme.onSurface,
            fontSize: 14,
          ),
          cursorColor: isDark ? const Color(0xFF22D3EE) : colorScheme.primary,
          decoration: InputDecoration(
            hintText: 'Search categories...',
            hintStyle: TextStyle(
              color: isDark ? Colors.grey[500] : colorScheme.onSurfaceVariant,
              fontSize: 14,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: isDark ? Colors.grey[400] : colorScheme.onSurfaceVariant,
              size: 20,
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.clear_rounded,
                      size: 18,
                      color: isDark
                          ? Colors.grey[400]
                          : colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 13,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterRow(
    BuildContext context,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final activePillColor = isDark
        ? const Color(0xFF38BDF8)
        : colorScheme.primary;
    final inactivePillColor = isDark
        ? const Color(0xFF1E1E22)
        : colorScheme.surfaceContainerHighest;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // "All" Pill
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showOnlyUserCategories = false);
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: !_showOnlyUserCategories
                            ? activePillColor
                            : inactivePillColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'All',
                        maxLines: 1,
                        style: TextStyle(
                          color: !_showOnlyUserCategories
                              ? (isDark ? Colors.black : Colors.white)
                              : (isDark
                                    ? Colors.white70
                                    : colorScheme.onSurface),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // "Custom" Pill
                  InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showOnlyUserCategories = true);
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _showOnlyUserCategories
                            ? activePillColor
                            : inactivePillColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        'Custom',
                        maxLines: 1,
                        style: TextStyle(
                          color: _showOnlyUserCategories
                              ? (isDark ? Colors.black : Colors.white)
                              : (isDark
                                    ? Colors.white70
                                    : colorScheme.onSurface),
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          // "+ NEW" Button
          if (widget.allowCreate)
            InkWell(
              onTap: () {
                HapticFeedback.lightImpact();
                _createNewCategory();
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF22D3EE),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF22D3EE).withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 16, color: Colors.black),
                    SizedBox(width: 4),
                    Text(
                      'NEW',
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSubTypeSelector(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF141416)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Select Sub-Category (Optional)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white70 : colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 120),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  // None option
                  ChoiceChip(
                    label: const Text('None'),
                    selected: _selectedSubType == null,
                    selectedColor: isDark
                        ? const Color(0xFF22D3EE)
                        : colorScheme.primaryContainer,
                    backgroundColor: isDark
                        ? const Color(0xFF222226)
                        : colorScheme.surfaceContainerHighest,
                    labelStyle: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: _selectedSubType == null
                          ? (isDark
                                ? Colors.black
                                : colorScheme.onPrimaryContainer)
                          : (isDark ? Colors.white70 : colorScheme.onSurface),
                    ),
                    checkmarkColor: isDark
                        ? Colors.black
                        : colorScheme.onPrimaryContainer,
                    side: BorderSide(
                      color: _selectedSubType == null
                          ? const Color(0xFF22D3EE)
                          : (isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : colorScheme.outlineVariant),
                    ),
                    onSelected: (selected) {
                      if (selected) _selectSubType(null);
                    },
                  ),
                  // Sub-types
                  ..._selectedCategory!.subTypes.map((subType) {
                    final isSelected = _selectedSubType == subType;
                    return ChoiceChip(
                      label: Text(subType),
                      selected: isSelected,
                      selectedColor: isDark
                          ? const Color(0xFF22D3EE)
                          : colorScheme.primaryContainer,
                      backgroundColor: isDark
                          ? const Color(0xFF222226)
                          : colorScheme.surfaceContainerHighest,
                      labelStyle: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isSelected
                            ? (isDark
                                  ? Colors.black
                                  : colorScheme.onPrimaryContainer)
                            : (isDark ? Colors.white70 : colorScheme.onSurface),
                      ),
                      checkmarkColor: isDark
                          ? Colors.black
                          : colorScheme.onPrimaryContainer,
                      side: BorderSide(
                        color: isSelected
                            ? const Color(0xFF22D3EE)
                            : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : colorScheme.outlineVariant),
                      ),
                      onSelected: (selected) {
                        if (selected) _selectSubType(subType);
                      },
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmButton(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 50,
          child: FilledButton(
            onPressed: _confirmSelection,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF22D3EE),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _selectedCategory!.icon,
                  style: const TextStyle(fontSize: 20),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _selectedSubType != null
                          ? '${_selectedCategory!.categoryType} • $_selectedSubType'
                          : _selectedCategory!.categoryType,
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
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

  Widget _buildEmptyState(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.category_outlined,
                size: 72,
                color: isDark
                    ? Colors.grey[700]
                    : colorScheme.outline.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 20),
              Text(
                _showOnlyUserCategories
                    ? 'No Custom Categories'
                    : 'No Categories Found',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _showOnlyUserCategories
                    ? 'Create your first custom category'
                    : _searchQuery.isNotEmpty
                    ? 'Try a different search term'
                    : 'No categories available',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark
                      ? Colors.grey[500]
                      : colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              if (widget.allowCreate) ...[
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _createNewCategory,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create Category'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF22D3EE),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
// CATEGORY CARD
// ============================================================

class _CategoryCard extends StatelessWidget {
  final Category category;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _CategoryCard({
    required this.category,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final categoryColor = Category.parseHexColor(
      category.color,
      fallback: const Color(0xFF22D3EE),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF141416)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSelected
              ? const Color(0xFF22D3EE)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : colorScheme.outline.withValues(alpha: 0.12)),
          width: isSelected ? 1.5 : 1,
        ),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: const Color(0xFF22D3EE).withValues(alpha: 0.12),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Left Icon Container matching image 1
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1D2424)
                        : categoryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : categoryColor.withValues(alpha: 0.15),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    category.icon,
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
                const SizedBox(width: 14),

                // Center Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              category.categoryType,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                                color: isDark
                                    ? Colors.white
                                    : colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (category.isGlobal) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF11383E),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(
                                    0xFF22D3EE,
                                  ).withValues(alpha: 0.3),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.verified_rounded,
                                    size: 11,
                                    color: Color(0xFF22D3EE),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'SYSTEM',
                                    style: TextStyle(
                                      color: Color(0xFF22D3EE),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF2D1B4E)
                                    : const Color(0xFFF3E8FF),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(
                                    0xFFA855F7,
                                  ).withValues(alpha: 0.4),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.person_rounded,
                                    size: 11,
                                    color: Color(0xFFA855F7),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'CUSTOM',
                                    style: TextStyle(
                                      color: Color(0xFFA855F7),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (category.description != null &&
                          category.description!.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          category.description!,
                          style: TextStyle(
                            color: isDark
                                ? Colors.grey[400]
                                : colorScheme.onSurfaceVariant,
                            fontSize: 12,
                            height: 1.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (category.subTypes.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: category.subTypes.take(4).map((subType) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF252528)
                                    : colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : colorScheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                subType,
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[300]
                                      : colorScheme.onSurface,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                // Right column: edit + delete (custom only) + radio circle
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!category.isGlobal &&
                        onEdit != null &&
                        onDelete != null) ...[
                      GestureDetector(
                        onTap: onEdit,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? const Color(0xFF0E3040)
                                : const Color(0xFFE0F7FA),
                            border: Border.all(
                              color: const Color(
                                0xFF22D3EE,
                              ).withValues(alpha: 0.4),
                            ),
                          ),
                          child: const Icon(
                            Icons.edit_rounded,
                            size: 15,
                            color: Color(0xFF22D3EE),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: onDelete,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? const Color(0xFF3B0F0F)
                                : const Color(0xFFFFEBEE),
                            border: Border.all(
                              color: colorScheme.error.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Icon(
                            Icons.delete_rounded,
                            size: 15,
                            color: colorScheme.error,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    // Radio circle
                    if (!isSelected)
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark
                                ? Colors.grey[700]!
                                : Colors.grey[400]!,
                            width: 2,
                          ),
                        ),
                      )
                    else
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF22D3EE),
                            width: 2,
                          ),
                        ),
                        child: Center(
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF22D3EE),
                            ),
                          ),
                        ),
                      ),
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
