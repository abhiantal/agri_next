import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../models/category_model.dart';
import '../providers/category_provider.dart';

class CreateCategoryDialog extends StatefulWidget {
  final String categoryFor;
  final Category? initialCategory;

  const CreateCategoryDialog({
    super.key,
    required this.categoryFor,
    this.initialCategory,
  });

  @override
  State<CreateCategoryDialog> createState() => _CreateCategoryDialogState();
}

class _CreateCategoryDialogState extends State<CreateCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _categoryNameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _subTypeController = TextEditingController();
  final _subTypeFocusNode = FocusNode();
  final _iconScrollController = ScrollController();

  String _selectedColor = '#6366F1';
  String _selectedIcon = '📁';
  final List<String> _subTypes = [];
  bool _isSubmitting = false;

  // Curated modern color palette
  final List<String> _colorOptions = [
    '#6366F1', // Indigo
    '#4CAF50', // Emerald
    '#2196F3', // Blue
    '#00BCD4', // Cyan
    '#00B894', // Mint Green
    '#FF9800', // Amber
    '#FF5722', // Deep Orange
    '#E91E63', // Rose Pink
    '#9C27B0', // Purple
    '#6C5CE7', // Lavender Indigo
    '#0984E3', // Electric Blue
    '#FD79A8', // Pastel Pink
    '#F44336', // Coral Red
    '#F39C12', // Golden Orange
    '#607D8B', // Blue Grey
    '#34495E', // Slate Dark
  ];

  // Curated modern emoji icons
  final List<String> _iconOptions = [
    '📁',
    '🎯',
    '⭐',
    '💼',
    '🏃',
    '📚',
    '💪',
    '🎨',
    '💰',
    '🏠',
    '🌟',
    '🔥',
    '✨',
    '🚀',
    '💎',
    '🎓',
    '❤️',
    '🎵',
    '🍎',
    '⚽',
    '🎮',
    '📱',
    '✈️',
    '🏆',
    '📝',
    '🛠️',
    '🎬',
    '📷',
    '🎤',
    '🎪',
    '🎭',
    '🎹',
    '💡',
    '☕',
    '🧘',
    '🌿',
    '🧭',
    '🔬',
    '💻',
    '🤝',
  ];

  @override
  void initState() {
    super.initState();
    _setContextualDefaults();
    _categoryNameController.addListener(_onFieldChanged);
    _descriptionController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  void _setContextualDefaults() {
    if (widget.initialCategory != null) {
      final cat = widget.initialCategory!;
      _categoryNameController.text = cat.categoryType;
      _descriptionController.text = cat.description ?? '';
      _selectedColor = cat.color;
      _selectedIcon = cat.icon;
      _subTypes.addAll(cat.subTypes);
      return;
    }

    switch (widget.categoryFor) {
      case CategoryForType.longGoal:
        _selectedIcon = '🎯';
        _selectedColor = '#6366F1';
        break;
      case CategoryForType.bucket:
        _selectedIcon = '⭐';
        _selectedColor = '#FF9800';
        break;
      case CategoryForType.dayTask:
        _selectedIcon = '✅';
        _selectedColor = '#2196F3';
        break;
      case CategoryForType.weeklyTask:
        _selectedIcon = '📅';
        _selectedColor = '#9C27B0';
        break;
      case CategoryForType.community:
        _selectedIcon = '👥';
        _selectedColor = '#00B894';
        break;
      default:
        _selectedIcon = '📁';
        _selectedColor = '#4CAF50';
        break;
    }
  }

  @override
  void dispose() {
    _categoryNameController.removeListener(_onFieldChanged);
    _descriptionController.removeListener(_onFieldChanged);
    _categoryNameController.dispose();
    _descriptionController.dispose();
    _subTypeController.dispose();
    _subTypeFocusNode.dispose();
    _iconScrollController.dispose();
    super.dispose();
  }

  List<String> _getSuggestedSubTypes() {
    List<String> rawSuggestions;
    switch (widget.categoryFor) {
      case CategoryForType.dayTask:
        rawSuggestions = [
          'Deep Work',
          'Meetings',
          'Planning',
          'Review',
          'Admin',
          'Research',
        ];
        break;
      case CategoryForType.longGoal:
        rawSuggestions = [
          'Milestone',
          'Learning',
          'Execution',
          'Habit',
          'Finance',
          'Strategy',
        ];
        break;
      case CategoryForType.bucket:
        rawSuggestions = [
          'Adventure',
          'Travel',
          'Experience',
          'Skill',
          'Personal',
          'Fitness',
        ];
        break;
      case CategoryForType.weeklyTask:
        rawSuggestions = [
          'High Priority',
          'Routine',
          'Health',
          'Finance',
          'Review',
          'Errands',
        ];
        break;
      case CategoryForType.community:
        rawSuggestions = [
          'Discussion',
          'Project',
          'Study',
          'Events',
          'Networking',
        ];
        break;
      default:
        rawSuggestions = ['General', 'Priority', 'Routine', 'Project'];
        break;
    }

    // Filter out already added subtypes
    return rawSuggestions
        .where(
          (s) => !_subTypes.any(
            (existing) => existing.toLowerCase() == s.toLowerCase(),
          ),
        )
        .toList();
  }

  void _addSubType([String? value]) {
    final textToAdd = value ?? _subTypeController.text;
    if (textToAdd.trim().isEmpty) return;

    // Support comma-separated items (e.g. "Cardio, Gym, Running")
    final candidates = textToAdd
        .split(',')
        .map((e) => e.replaceAll('"', '').trim())
        .where((e) => e.isNotEmpty);

    bool changed = false;
    for (final item in candidates) {
      if (!_subTypes.any((st) => st.toLowerCase() == item.toLowerCase())) {
        _subTypes.add(item);
        changed = true;
      }
    }

    if (changed) {
      setState(() {
        if (value == null) {
          _subTypeController.clear();
        }
      });
    } else if (value == null) {
      _subTypeController.clear();
    }
  }

  void _removeSubType(String subType) {
    setState(() {
      _subTypes.remove(subType);
    });
  }

  Future<void> _saveCategory() async {
    if (_isSubmitting) return;

    // 1. Critical Fix: Auto-add any uncommitted text typed in the sub-category field
    if (_subTypeController.text.trim().isNotEmpty) {
      _addSubType();
    }

    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    try {
      final provider = context.read<CategoryProvider>();
      final isEdit = widget.initialCategory != null;

      final trimmedName = _categoryNameController.text.trim();
      final trimmedDesc = _descriptionController.text.trim();
      final finalDesc = trimmedDesc.isEmpty ? null : trimmedDesc;

      // Ensure clean, unique list of subTypes
      final cleanSubTypes = _subTypes
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();

      Category? result;

      if (isEdit) {
        final success = await provider.updateCategory(
          categoryId: widget.initialCategory!.id,
          categoryType: trimmedName,
          description: finalDesc,
          color: _selectedColor,
          icon: _selectedIcon,
          subTypes: cleanSubTypes,
        );

        if (success) {
          result = widget.initialCategory!.copyWith(
            categoryType: trimmedName,
            description: finalDesc,
            color: _selectedColor,
            icon: _selectedIcon,
            subTypes: cleanSubTypes,
          );
        }
      } else {
        result = await provider.createCategory(
          categoryFor: widget.categoryFor,
          categoryType: trimmedName,
          description: finalDesc,
          color: _selectedColor,
          icon: _selectedIcon,
          subTypes: cleanSubTypes,
        );
      }

      if (mounted) {
        if (result != null) {
          Navigator.of(context).pop(result);
          AppSnackbar.success(
            'Category "$trimmedName" ${isEdit ? 'updated' : 'created'} successfully!',
          );
        } else {
          AppSnackbar.error(provider.error ?? 'Failed to save category');
        }
      }
    } catch (e) {
      logE('Category creation error', error: e);
      if (mounted) {
        AppSnackbar.error('Failed to save category. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final selectedColor = Category.parseHexColor(
      _selectedColor,
      fallback: Colors.blue,
    );
    final screenHeight = MediaQuery.sizeOf(context).height;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Container(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: screenHeight * 0.88,
        ),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.12),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header with smooth gradient and live preview
              _buildHeader(theme, selectedColor),

              // Form Scrollable Body
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Live Interactive Card Preview
                        _buildLivePreviewCard(theme, selectedColor),
                        const SizedBox(height: 24),

                        // Section 1: Basic Information
                        _buildSectionHeader(
                          theme,
                          'BASIC DETAILS',
                          Icons.info_outline_rounded,
                          selectedColor,
                        ),
                        const SizedBox(height: 12),
                        _buildStyledTextField(
                          controller: _categoryNameController,
                          label: 'Category Name *',
                          hint: 'e.g., Fitness, Learning, Finance',
                          icon: Icons.bookmark_border_rounded,
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Please enter a category name';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        _buildStyledTextField(
                          controller: _descriptionController,
                          label: 'Short Description',
                          hint:
                              'Optional description or goal of this category...',
                          icon: Icons.notes_rounded,
                          maxLines: 2,
                        ),
                        const SizedBox(height: 24),

                        // Section 2: Appearance
                        _buildSectionHeader(
                          theme,
                          'APPEARANCE',
                          Icons.palette_outlined,
                          selectedColor,
                        ),
                        const SizedBox(height: 12),

                        // Icon Selector
                        Text(
                          'Choose Icon',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface.withValues(
                              alpha: 0.75,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildIconPicker(colorScheme, selectedColor),
                        const SizedBox(height: 18),

                        // Color Selector
                        Text(
                          'Accent Color',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface.withValues(
                              alpha: 0.75,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildColorPicker(colorScheme),
                        const SizedBox(height: 24),

                        // Section 3: Sub-Categories
                        _buildSectionHeader(
                          theme,
                          'SUB-CATEGORIES / TAGS',
                          Icons.tag_rounded,
                          selectedColor,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Organize activities under specific sub-types (e.g., Running, Gym, Swimming)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurface.withValues(
                              alpha: 0.55,
                            ),
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildSubTypeInput(theme, colorScheme, selectedColor),
                        const SizedBox(height: 12),

                        // Suggested Tags if available
                        _buildSuggestedTagsSection(
                          theme,
                          colorScheme,
                          selectedColor,
                        ),

                        // Current Subtypes Chips
                        _buildSubTypesChipsList(
                          theme,
                          colorScheme,
                          selectedColor,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Bottom Action Buttons
              _buildBottomActions(theme, colorScheme, selectedColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, Color selectedColor) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [selectedColor, selectedColor.withValues(alpha: 0.85)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Text(_selectedIcon, style: const TextStyle(fontSize: 28)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.initialCategory != null
                      ? 'Edit Category'
                      : 'Create Custom Category',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        CategoryForType.getDisplayName(
                          widget.categoryFor,
                        ).toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 10,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    Text(
                      '${_subTypes.length} sub-types',
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, color: Colors.white),
            tooltip: 'Close',
            style: IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: 0.15),
              padding: const EdgeInsets.all(8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLivePreviewCard(ThemeData theme, Color selectedColor) {
    final name = _categoryNameController.text.trim().isEmpty
        ? 'Category Preview'
        : _categoryNameController.text.trim();
    final desc = _descriptionController.text.trim();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: selectedColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selectedColor.withValues(alpha: 0.28),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: selectedColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  _selectedIcon,
                  style: const TextStyle(fontSize: 24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (desc.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        desc,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.65,
                          ),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: selectedColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${_subTypes.length} tags',
                  style: TextStyle(
                    color: Category.contrastTextFor(selectedColor),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (_subTypes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final st in _subTypes.take(5))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: selectedColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: selectedColor.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      st,
                      style: TextStyle(
                        color: selectedColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (_subTypes.length > 5)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    child: Text(
                      '+${_subTypes.length - 5} more',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.5,
                        ),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(
    ThemeData theme,
    String title,
    IconData icon,
    Color color,
  ) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w900,
              letterSpacing: 1.2,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStyledTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface.withValues(alpha: 0.8),
            ),
          ),
        ),
        CustomTextField(
          controller: controller,
          maxLines: maxLines,
          validator: validator,
          hint: hint,
          prefixIcon: icon,
          filled: true,
          fillColor: colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.35,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ],
    );
  }

  Widget _buildIconPicker(ColorScheme colorScheme, Color selectedColor) {
    return Container(
      height: 140,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.12)),
      ),
      child: RawScrollbar(
        controller: _iconScrollController,
        thumbVisibility: true,
        radius: const Radius.circular(8),
        thickness: 3,
        child: GridView.builder(
          controller: _iconScrollController,
          padding: const EdgeInsets.only(right: 6),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 8,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemCount: _iconOptions.length,
          itemBuilder: (context, index) {
            final icon = _iconOptions[index];
            final isSelected = _selectedIcon == icon;
            return InkWell(
              onTap: () => setState(() => _selectedIcon = icon),
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: isSelected
                      ? selectedColor.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? selectedColor : Colors.transparent,
                    width: 2,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  icon,
                  style: TextStyle(fontSize: isSelected ? 22 : 19),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildColorPicker(ColorScheme colorScheme) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: _colorOptions.map((hex) {
        final color = Category.parseHexColor(hex, fallback: Colors.blue);
        final isSelected = _selectedColor.toLowerCase() == hex.toLowerCase();
        return InkWell(
          onTap: () => setState(() => _selectedColor = hex),
          borderRadius: BorderRadius.circular(50),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected ? colorScheme.onSurface : Colors.transparent,
                width: 2.5,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.6),
                        blurRadius: 10,
                        spreadRadius: 1.5,
                      ),
                    ]
                  : null,
            ),
            child: isSelected
                ? Icon(
                    Icons.check_rounded,
                    color: Category.contrastTextFor(color),
                    size: 18,
                  )
                : null,
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSubTypeInput(
    ThemeData theme,
    ColorScheme colorScheme,
    Color selectedColor,
  ) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _subTypeController,
            focusNode: _subTypeFocusNode,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              _addSubType();
              _subTypeFocusNode.requestFocus();
            },
            decoration: InputDecoration(
              hintText: 'e.g. Cardio, Gym (press Enter)',
              hintStyle: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.4),
              ),
              prefixIcon: Icon(
                Icons.subdirectory_arrow_right_rounded,
                color: selectedColor,
                size: 20,
              ),
              suffixIcon: _subTypeController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () =>
                          setState(() => _subTypeController.clear()),
                    )
                  : null,
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.35,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: colorScheme.outline.withValues(alpha: 0.15),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(
                  color: colorScheme.outline.withValues(alpha: 0.15),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: selectedColor, width: 2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton.icon(
          onPressed: () {
            _addSubType();
            _subTypeFocusNode.requestFocus();
          },
          style: FilledButton.styleFrom(
            backgroundColor: selectedColor,
            foregroundColor: Category.contrastTextFor(selectedColor),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 2,
          ),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text(
            'Add',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _buildSuggestedTagsSection(
    ThemeData theme,
    ColorScheme colorScheme,
    Color selectedColor,
  ) {
    final suggestions = _getSuggestedSubTypes();
    if (suggestions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.auto_awesome_rounded,
              size: 14,
              color: selectedColor.withValues(alpha: 0.8),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Quick suggestions for this category:',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: suggestions.map((suggestion) {
              return Padding(
                padding: const EdgeInsets.only(right: 6, bottom: 4),
                child: ActionChip(
                  label: Text('+ $suggestion'),
                  labelStyle: TextStyle(
                    color: selectedColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                  backgroundColor: selectedColor.withValues(alpha: 0.08),
                  side: BorderSide(
                    color: selectedColor.withValues(alpha: 0.25),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  onPressed: () => _addSubType(suggestion),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildSubTypesChipsList(
    ThemeData theme,
    ColorScheme colorScheme,
    Color selectedColor,
  ) {
    if (_subTypes.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.1),
            style: BorderStyle.solid,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 16,
              color: colorScheme.onSurface.withValues(alpha: 0.4),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'No sub-categories added yet. Type above or tap a suggestion.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.5),
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Added Sub-Categories (${_subTypes.length})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
            if (_subTypes.length > 2)
              TextButton(
                onPressed: () => setState(() => _subTypes.clear()),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Clear All',
                  style: TextStyle(
                    color: colorScheme.error,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _subTypes.map((st) {
            return Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              decoration: BoxDecoration(
                color: selectedColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selectedColor.withValues(alpha: 0.35),
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    st,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selectedColor,
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => _removeSubType(st),
                    borderRadius: BorderRadius.circular(50),
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: selectedColor.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: selectedColor,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildBottomActions(
    ThemeData theme,
    ColorScheme colorScheme,
    Color selectedColor,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: colorScheme.outline.withValues(alpha: 0.1)),
        ),
      ),
      child: Row(
        children: [
          if (widget.initialCategory != null) ...[
            IconButton(
              onPressed: _isSubmitting ? null : _confirmDelete,
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
              tooltip: 'Delete Category',
              style: IconButton.styleFrom(
                padding: const EdgeInsets.all(14),
                backgroundColor: Colors.red.withValues(alpha: 0.1),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: OutlinedButton(
              onPressed: _isSubmitting ? null : () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                side: BorderSide(
                  color: colorScheme.outline.withValues(alpha: 0.2),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Cancel',
                  maxLines: 1,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    selectedColor,
                    selectedColor.withValues(alpha: 0.85),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: selectedColor.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _saveCategory,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  foregroundColor: Category.contrastTextFor(selectedColor),
                  shadowColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            widget.initialCategory != null
                                ? Icons.save_rounded
                                : Icons.add_circle_outline_rounded,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                widget.initialCategory != null
                                    ? 'Save Changes'
                                    : 'Create Category',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Category?'),
        content: Text(
          'Are you sure you want to delete "${widget.initialCategory!.categoryType}"? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      setState(() => _isSubmitting = true);
      final provider = context.read<CategoryProvider>();
      final success = await provider.deleteCategory(widget.initialCategory!.id);
      if (success && mounted) {
        Navigator.of(context).pop('deleted');
        AppSnackbar.success('Category deleted successfully');
      } else if (mounted) {
        setState(() => _isSubmitting = false);
        AppSnackbar.error(provider.error ?? 'Failed to delete category');
      }
    }
  }
}
