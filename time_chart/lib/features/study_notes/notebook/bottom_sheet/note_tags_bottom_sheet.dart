// ============================================================
// FILE: lib/features/notes/bottom_sheet/note_tags_bottom_sheet.dart
// PURPOSE: Bottom sheet for managing and selecting note tags
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class NoteTagsBottomSheet extends StatefulWidget {
  final List<String> currentTags;
  final List<String> availableTags;

  const NoteTagsBottomSheet({
    super.key,
    required this.currentTags,
    required this.availableTags,
  });

  static Future<List<String>?> show(
    BuildContext context, {
    required List<String> currentTags,
    required List<String> availableTags,
  }) {
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => NoteTagsBottomSheet(
        currentTags: currentTags,
        availableTags: availableTags,
      ),
    );
  }

  @override
  State<NoteTagsBottomSheet> createState() => _NoteTagsBottomSheetState();
}

class _NoteTagsBottomSheetState extends State<NoteTagsBottomSheet> {
  late List<String> _selectedTags;
  final TextEditingController _customTagController = TextEditingController();

  static const List<String> defaultSuggestions = [
    'Work',
    'Personal',
    'Ideas',
    'Sprint',
    'Architecture',
    'To-Do',
    'Research',
    'Meeting',
    'Project',
  ];

  @override
  void initState() {
    super.initState();
    _selectedTags = List.from(widget.currentTags);
  }

  @override
  void dispose() {
    _customTagController.dispose();
    super.dispose();
  }

  void _addTag(String raw) {
    var tag = raw.trim();
    if (tag.isEmpty) return;
    if (!tag.startsWith('#')) tag = '#$tag';
    if (!_selectedTags.contains(tag)) {
      HapticFeedback.selectionClick();
      setState(() {
        _selectedTags.add(tag);
        _customTagController.clear();
      });
    }
  }

  void _toggleTag(String tag) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedTags.contains(tag)) {
        _selectedTags.remove(tag);
      } else {
        _selectedTags.add(tag);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    // Combine available tags and default suggestions
    final allSuggestions = <String>{};
    for (final t in widget.availableTags) {
      if (t != 'All' && t.isNotEmpty) {
        allSuggestions.add(t.startsWith('#') ? t : '#$t');
      }
    }
    for (final t in defaultSuggestions) {
      allSuggestions.add('#$t');
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomInset),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    // Standard Header
                    StandardBottomSheetHeader(
                      title: 'Manage Note Tags',
                      subtitle:
                          'Categorize notes for fast filtering and grouping',
                      icon: Icons.tag_rounded,
                      showDragHandle: true,
                      showDivider: true,
                    ),

                    // Tag Input & Chips
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                        children: [
                          // Tag Input Field
                          Container(
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: colorScheme.outlineVariant.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(left: 14),
                                  child: Icon(
                                    Icons.tag_rounded,
                                    size: 20,
                                    color: Colors.blueAccent,
                                  ),
                                ),
                                Expanded(
                                  child: TextField(
                                    controller: _customTagController,
                                    decoration: const InputDecoration(
                                      hintText: 'Enter new tag name...',
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 14,
                                      ),
                                    ),
                                    onSubmitted: _addTag,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.add_circle_rounded,
                                    color: Colors.blueAccent,
                                  ),
                                  onPressed: () =>
                                      _addTag(_customTagController.text),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 20),

                          // Active Selected Tags
                          Text(
                            'ASSIGNED TAGS (${_selectedTags.length})',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),

                          if (_selectedTags.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Text(
                                'No tags assigned yet. Select or type above.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.6),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: _selectedTags.map((tag) {
                                return Chip(
                                  label: Text(
                                    tag,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                  backgroundColor: colorScheme.primaryContainer,
                                  deleteIcon: const Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                  ),
                                  onDeleted: () => _toggleTag(tag),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                );
                              }).toList(),
                            ),

                          const SizedBox(height: 24),

                          // Quick Suggestions
                          Text(
                            'RECOMMENDED TAGS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),

                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: allSuggestions.map((tag) {
                              final isSelected = _selectedTags.contains(tag);
                              return FilterChip(
                                label: Text(tag),
                                selected: isSelected,
                                selectedColor: colorScheme.primaryContainer,
                                onSelected: (_) => _toggleTag(tag),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  side: BorderSide(
                                    color: isSelected
                                        ? colorScheme.primary
                                        : colorScheme.outlineVariant.withValues(
                                            alpha: 0.3,
                                          ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),

                    Divider(
                      height: 1,
                      color: colorScheme.outline.withValues(alpha: 0.15),
                    ),

                    // Actions Footer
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
                              onPressed: () {
                                HapticFeedback.mediumImpact();
                                Navigator.pop(context, _selectedTags);
                              },
                              child: const Text('Save Tags'),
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
