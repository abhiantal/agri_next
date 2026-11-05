// ============================================================
// FILE: lib/features/analytics/mentoring/bottom_sheet/relationship_selector_bottom_sheet.dart
// Bottom sheet for selecting relationship type in mentorship
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/mentorship_model.dart';
import '../widgets/mentoring_utils.dart';

/// Bottom sheet modal to select mentorship relationship type
class RelationshipSelectorBottomSheet extends StatefulWidget {
  final RelationshipType selectedType;
  final String? customLabel;

  const RelationshipSelectorBottomSheet({
    super.key,
    required this.selectedType,
    this.customLabel,
  });

  /// Displays the relationship selector bottom sheet
  static Future<(RelationshipType, String?)?> show(
    BuildContext context, {
    required RelationshipType selectedType,
    String? customLabel,
  }) {
    return showModalBottomSheet<(RelationshipType, String?)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => RelationshipSelectorBottomSheet(
        selectedType: selectedType,
        customLabel: customLabel,
      ),
    );
  }

  @override
  State<RelationshipSelectorBottomSheet> createState() =>
      _RelationshipSelectorBottomSheetState();
}

/// Backward compatibility alias
typedef RelationshipSelectorMenu = RelationshipSelectorBottomSheet;

class _RelationshipSelectorBottomSheetState
    extends State<RelationshipSelectorBottomSheet> {
  late RelationshipType _selectedType;
  final TextEditingController _customLabelController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedType = widget.selectedType;
    if (widget.customLabel != null) {
      _customLabelController.text = widget.customLabel!;
    }
  }

  @override
  void dispose() {
    _customLabelController.dispose();
    super.dispose();
  }

  bool get _isValid =>
      _selectedType != RelationshipType.custom ||
      _customLabelController.text.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.82,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    // Drag Handle on black background
                    Center(
                      child: Container(
                        margin: const EdgeInsets.only(top: 12, bottom: 8),
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: colorScheme.outline.withAlpha(
                            (255 * 0.3).toInt(),
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header (Grey elevated container)
                    Container(
                      color: colorScheme.surfaceContainer,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.handshake,
                              color: colorScheme.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Select Relationship',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  'Select relationship type for tailored permissions',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(context),
                            icon: Icon(
                              Icons.close,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                    ),

                    Divider(
                      height: 1,
                      color: colorScheme.outline.withValues(alpha: 0.15),
                    ),

                    // Relationship Options
                    Expanded(
                      child: SingleChildScrollView(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          children: [
                            ...RelationshipType.values.map((type) {
                              final isSelected = _selectedType == type;
                              final color =
                                  MentoringColors.getRelationshipColor(type);

                              return _RelationshipOptionTile(
                                type: type,
                                color: color,
                                isSelected: isSelected,
                                onTap: () {
                                  setState(() => _selectedType = type);
                                  HapticFeedback.selectionClick();
                                },
                              );
                            }),

                            // Custom Label Field
                            if (_selectedType == RelationshipType.custom) ...[
                              const SizedBox(height: 16),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ),
                                child: TextField(
                                  controller: _customLabelController,
                                  decoration: InputDecoration(
                                    labelText: 'Custom Label',
                                    hintText: 'e.g., "Math Teacher"',
                                    filled: true,
                                    fillColor:
                                        colorScheme.surfaceContainerHighest,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: BorderSide.none,
                                    ),
                                    prefixIcon: const Icon(Icons.edit),
                                  ),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    const Divider(height: 1),

                    // Actions
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: _isValid
                                  ? () {
                                      final label =
                                          _selectedType ==
                                                  RelationshipType.custom &&
                                              _customLabelController
                                                  .text
                                                  .isNotEmpty
                                          ? _customLabelController.text
                                          : null;
                                      Navigator.pop(context, (
                                        _selectedType,
                                        label,
                                      ));
                                    }
                                  : null,
                              child: const Text('Apply'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RelationshipOptionTile extends StatelessWidget {
  final RelationshipType type;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _RelationshipOptionTile({
    required this.type,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        color: isSelected ? color.withAlpha((255 * 0.1).toInt()) : null,
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isSelected ? color : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(type.emoji, style: const TextStyle(fontSize: 24)),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    type.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${type.mentorLabel} monitors ${type.ownerLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: isSelected ? color : colorScheme.outline,
            ),
          ],
        ),
      ),
    );
  }
}
