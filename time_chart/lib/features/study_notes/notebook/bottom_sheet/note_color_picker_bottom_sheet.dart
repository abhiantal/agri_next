// ============================================================
// FILE: lib/features/notes/bottom_sheet/note_color_picker_bottom_sheet.dart
// PURPOSE: Bottom sheet for selecting note accent palette & ambient canvas theme
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class NoteColorOption {
  final String hex;
  final String name;
  final Color color;

  const NoteColorOption({
    required this.hex,
    required this.name,
    required this.color,
  });
}

class NoteColorPickerBottomSheet extends StatefulWidget {
  final String selectedHex;

  const NoteColorPickerBottomSheet({super.key, required this.selectedHex});

  static Future<String?> show(
    BuildContext context, {
    required String selectedHex,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) =>
          NoteColorPickerBottomSheet(selectedHex: selectedHex),
    );
  }

  @override
  State<NoteColorPickerBottomSheet> createState() =>
      _NoteColorPickerBottomSheetState();
}

class _NoteColorPickerBottomSheetState
    extends State<NoteColorPickerBottomSheet> {
  late String _currentHex;

  static const List<NoteColorOption> options = [
    NoteColorOption(
      hex: '#0F172A',
      name: 'Obsidian Night',
      color: Color(0xFF0F172A),
    ),
    NoteColorOption(
      hex: '#8B5CF6',
      name: 'Electric Violet',
      color: Color(0xFF8B5CF6),
    ),
    NoteColorOption(
      hex: '#00F2FE',
      name: 'Cyber Cyan',
      color: Color(0xFF00F2FE),
    ),
    NoteColorOption(
      hex: '#10B981',
      name: 'Emerald Zen',
      color: Color(0xFF10B981),
    ),
    NoteColorOption(
      hex: '#F59E0B',
      name: 'Solar Amber',
      color: Color(0xFFF59E0B),
    ),
    NoteColorOption(
      hex: '#EF4444',
      name: 'Crimson Pulse',
      color: Color(0xFFEF4444),
    ),
    NoteColorOption(
      hex: '#EC4899',
      name: 'Neon Rose',
      color: Color(0xFFEC4899),
    ),
    NoteColorOption(
      hex: '#6366F1',
      name: 'Deep Indigo',
      color: Color(0xFF6366F1),
    ),
    NoteColorOption(
      hex: '#14B8A6',
      name: 'Teal Horizon',
      color: Color(0xFF14B8A6),
    ),
    NoteColorOption(
      hex: '#F97316',
      name: 'Sunset Coral',
      color: Color(0xFFF97316),
    ),
    NoteColorOption(
      hex: '#64748B',
      name: 'Slate Steel',
      color: Color(0xFF64748B),
    ),
    NoteColorOption(
      hex: '#3B82F6',
      name: 'Cobalt Blue',
      color: Color(0xFF3B82F6),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _currentHex = widget.selectedHex;
  }

  Color _parseHex(String hex) {
    try {
      final clean = hex.replaceAll('#', '');
      return Color(int.parse('FF$clean', radix: 16));
    } catch (_) {
      return const Color(0xFF0F172A);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final activeColor = _parseHex(_currentHex);

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: theme.colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Note Theme & Ambient Palette',
                    subtitle:
                        'Adapts AppBar, Canvas, & Cards to your selected color',
                    icon: Icons.palette_rounded,
                    iconColor: activeColor == const Color(0xFF0F172A)
                        ? null
                        : activeColor,
                    iconBackgroundColor: activeColor.withValues(alpha: 0.2),
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Palette Options Grid
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      children: [
                        // Live Ambient Canvas Preview
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Color.alphaBlend(
                                    activeColor.withValues(alpha: 0.18),
                                    const Color(0xFF141414),
                                  )
                                : Color.alphaBlend(
                                    activeColor.withValues(alpha: 0.12),
                                    Colors.white,
                                  ),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: activeColor.withValues(alpha: 0.4),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: activeColor.withValues(alpha: 0.15),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: activeColor,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Canvas Preview',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      color:
                                          activeColor == const Color(0xFF0F172A)
                                          ? colorScheme.primary
                                          : activeColor,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    options
                                        .firstWhere(
                                          (o) =>
                                              o.hex.toLowerCase() ==
                                              _currentHex.toLowerCase(),
                                          orElse: () => options.first,
                                        )
                                        .name,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Design System Harmonization',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'AppBar and background seamlessly blend with this tone while preserving elite contrast.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        Text(
                          'SELECT AMBIENT COLOR',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Grid of Color Chips
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10,
                                childAspectRatio: 2.8,
                              ),
                          itemCount: options.length,
                          itemBuilder: (context, index) {
                            final opt = options[index];
                            final isSelected =
                                _currentHex.toLowerCase() ==
                                opt.hex.toLowerCase();

                            return InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _currentHex = opt.hex);
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? opt.color.withValues(
                                          alpha: isDark ? 0.25 : 0.15,
                                        )
                                      : (isDark
                                            ? colorScheme.surfaceContainer
                                            : colorScheme
                                                  .surfaceContainerHighest
                                                  .withValues(alpha: 0.5)),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isSelected
                                        ? opt.color
                                        : colorScheme.outlineVariant.withValues(
                                            alpha: 0.2,
                                          ),
                                    width: isSelected ? 2 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: opt.color,
                                        boxShadow: [
                                          BoxShadow(
                                            color: opt.color.withValues(
                                              alpha: 0.4,
                                            ),
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        opt.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: isSelected
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: isSelected
                                              ? (isDark
                                                    ? Colors.white
                                                    : colorScheme.onSurface)
                                              : colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    if (isSelected)
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 16,
                                        color: opt.color,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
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
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  activeColor == const Color(0xFF0F172A)
                                  ? colorScheme.primary
                                  : activeColor,
                              foregroundColor:
                                  ThemeData.estimateBrightnessForColor(
                                        activeColor,
                                      ) ==
                                      Brightness.dark
                                  ? Colors.white
                                  : Colors.black,
                            ),
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              Navigator.pop(context, _currentHex);
                            },
                            child: const Text('Apply Theme'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
