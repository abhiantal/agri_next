// ============================================================
// FILE: lib/features/Notebook/bottom_sheet/sketch_custom_color_picker_bottom_sheet.dart
// PURPOSE: Full Custom Color Picker & Color Scales Bottom Sheet
// FOLLOWING: Standard app bottom sheet theme & StandardBottomSheetHeader
// ============================================================

import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class _ColorScaleFamily {
  final String name;
  final String category;
  final MaterialColor materialColor;

  const _ColorScaleFamily({
    required this.name,
    required this.category,
    required this.materialColor,
  });
}

class SketchCustomColorPickerBottomSheet extends StatefulWidget {
  final Color initialColor;

  const SketchCustomColorPickerBottomSheet({
    super.key,
    required this.initialColor,
  });

  /// Standard app bottom sheet display method
  static Future<Color?> show(
    BuildContext context, {
    required Color initialColor,
  }) {
    return showModalBottomSheet<Color>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) =>
          SketchCustomColorPickerBottomSheet(initialColor: initialColor),
    );
  }

  @override
  State<SketchCustomColorPickerBottomSheet> createState() =>
      _SketchCustomColorPickerBottomSheetState();
}

class _SketchCustomColorPickerBottomSheetState
    extends State<SketchCustomColorPickerBottomSheet> {
  late HSVColor _hsv;
  String _selectedFilter = 'All';

  static const List<int> _shadeWeights = [
    50,
    100,
    200,
    300,
    400,
    500,
    600,
    700,
    800,
    900,
  ];

  static const List<_ColorScaleFamily> _allColorScales = [
    _ColorScaleFamily(name: 'Red', category: 'Warm', materialColor: Colors.red),
    _ColorScaleFamily(
      name: 'Pink',
      category: 'Warm',
      materialColor: Colors.pink,
    ),
    _ColorScaleFamily(
      name: 'Purple',
      category: 'Vibrant',
      materialColor: Colors.purple,
    ),
    _ColorScaleFamily(
      name: 'Deep Purple',
      category: 'Vibrant',
      materialColor: Colors.deepPurple,
    ),
    _ColorScaleFamily(
      name: 'Indigo',
      category: 'Cool',
      materialColor: Colors.indigo,
    ),
    _ColorScaleFamily(
      name: 'Blue',
      category: 'Cool',
      materialColor: Colors.blue,
    ),
    _ColorScaleFamily(
      name: 'Light Blue',
      category: 'Cool',
      materialColor: Colors.lightBlue,
    ),
    _ColorScaleFamily(
      name: 'Cyan',
      category: 'Cool',
      materialColor: Colors.cyan,
    ),
    _ColorScaleFamily(
      name: 'Teal',
      category: 'Cool',
      materialColor: Colors.teal,
    ),
    _ColorScaleFamily(
      name: 'Green',
      category: 'Cool',
      materialColor: Colors.green,
    ),
    _ColorScaleFamily(
      name: 'Light Green',
      category: 'Vibrant',
      materialColor: Colors.lightGreen,
    ),
    _ColorScaleFamily(
      name: 'Lime',
      category: 'Vibrant',
      materialColor: Colors.lime,
    ),
    _ColorScaleFamily(
      name: 'Yellow',
      category: 'Warm',
      materialColor: Colors.yellow,
    ),
    _ColorScaleFamily(
      name: 'Amber',
      category: 'Warm',
      materialColor: Colors.amber,
    ),
    _ColorScaleFamily(
      name: 'Orange',
      category: 'Warm',
      materialColor: Colors.orange,
    ),
    _ColorScaleFamily(
      name: 'Deep Orange',
      category: 'Warm',
      materialColor: Colors.deepOrange,
    ),
    _ColorScaleFamily(
      name: 'Brown',
      category: 'Neutral',
      materialColor: Colors.brown,
    ),
    _ColorScaleFamily(
      name: 'Blue Grey',
      category: 'Neutral',
      materialColor: Colors.blueGrey,
    ),
    _ColorScaleFamily(
      name: 'Grey',
      category: 'Neutral',
      materialColor: Colors.grey,
    ),
  ];

  static const List<Color> _quickSwatches = [
    Colors.white,
    Color(0xFFE2E8F0),
    Color(0xFF94A3B8),
    Color(0xFF475569),
    Color(0xFF1E293B),
    Colors.black,
    Color(0xFF00E5FF),
    Color(0xFF10B981),
    Color(0xFFFBBF24),
    Color(0xFFF97316),
    Color(0xFFEF4444),
    Color(0xFFA855F7),
    Color(0xFFEC4899),
  ];

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
  }

  String _formatHex(Color c) {
    final r = (c.r * 255)
        .round()
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    final g = (c.g * 255)
        .round()
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    final b = (c.b * 255)
        .round()
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    return '#$r$g$b';
  }

  List<Color> _generateDynamicShadeScale(HSVColor base) {
    return List.generate(10, (i) {
      final t = i / 9.0;
      if (t <= 0.45) {
        final ratio = t / 0.45;
        final s = ui.lerpDouble(0.12, base.saturation, ratio)!;
        final v = ui.lerpDouble(1.0, base.value.clamp(0.7, 1.0), ratio)!;
        return HSVColor.fromAHSV(
          1.0,
          base.hue,
          s.clamp(0.0, 1.0),
          v.clamp(0.0, 1.0),
        ).toColor();
      } else {
        final ratio = (t - 0.45) / 0.55;
        final s = base.saturation.clamp(0.4, 1.0);
        final v = ui.lerpDouble(base.value.clamp(0.7, 1.0), 0.18, ratio)!;
        return HSVColor.fromAHSV(
          1.0,
          base.hue,
          s.clamp(0.0, 1.0),
          v.clamp(0.0, 1.0),
        ).toColor();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final activeColor = _hsv.toColor();
    final isLight = activeColor.computeLuminance() > 0.5;
    final dynamicShades = _generateDynamicShadeScale(_hsv);

    final filteredFamilies = _selectedFilter == 'All'
        ? _allColorScales
        : _allColorScales.where((f) => f.category == _selectedFilter).toList();

    final isDarkActive = activeColor.computeLuminance() < 0.35;
    final isVeryLightActive = activeColor.computeLuminance() > 0.7;
    final effectiveHeaderIconColor = isDark
        ? (isDarkActive ? const Color(0xFF00E5FF) : activeColor)
        : (isVeryLightActive ? colorScheme.primary : activeColor);
    final effectiveHeaderIconBg = isDark
        ? (isDarkActive
              ? const Color(0xFF00E5FF).withValues(alpha: 0.16)
              : activeColor.withValues(alpha: 0.22))
        : (isVeryLightActive
              ? colorScheme.primary.withValues(alpha: 0.16)
              : activeColor.withValues(alpha: 0.20));

    return DraggableScrollableSheet(
      initialChildSize: 0.90,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              bottom: false,
              child: Column(
                children: [
                  // Standard Header adhering to app design system
                  StandardBottomSheetHeader(
                    title: 'Color Scales & Palette',
                    subtitle: 'All color families, shades, and 2D spectrum',
                    icon: Icons.palette_rounded,
                    iconColor: effectiveHeaderIconColor,
                    iconBackgroundColor: effectiveHeaderIconBg,
                    showDragHandle: true,
                    showCloseButton: true,
                    showDivider: true,
                  ),

                  // Scrollable Body
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      children: [
                        // Live Preview Card
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark
                                ? colorScheme.surfaceContainer
                                : colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: activeColor.withValues(alpha: 0.35),
                              width: 1.5,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: activeColor,
                                  boxShadow: [
                                    BoxShadow(
                                      color: activeColor.withValues(
                                        alpha: 0.45,
                                      ),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.5),
                                    width: 2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _formatHex(activeColor),
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1.1,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'RGB(${(activeColor.r * 255).round()}, ${(activeColor.g * 255).round()}, ${(activeColor.b * 255).round()})',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? colorScheme.surfaceContainerHighest
                                      : colorScheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 9,
                                      height: 9,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: activeColor,
                                        border: Border.all(
                                          color: isLight
                                              ? Colors.black45
                                              : Colors.white70,
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Active Shade',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // 2D INTERACTIVE COLOR SCALE PLANE
                        _buildSectionHeader(
                          context,
                          '2D COLOR SCALE (SATURATION × BRIGHTNESS)',
                        ),
                        const SizedBox(height: 8),
                        _build2DColorScaleBox(_hsv),
                        const SizedBox(height: 16),

                        // HUE SPECTRUM RAINBOW SCALE
                        _buildSliderLabel(
                          context,
                          'HUE SPECTRUM SCALE',
                          '${_hsv.hue.round()}°',
                        ),
                        const SizedBox(height: 6),
                        _buildSliderTrack(
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFFFF0000),
                              Color(0xFFFFFF00),
                              Color(0xFF00FF00),
                              Color(0xFF00FFFF),
                              Color(0xFF0000FF),
                              Color(0xFFFF00FF),
                              Color(0xFFFF0000),
                            ],
                          ),
                          slider: Slider(
                            value: _hsv.hue.clamp(0.0, 360.0),
                            min: 0.0,
                            max: 360.0,
                            onChanged: (val) {
                              setState(() {
                                _hsv = _hsv.withHue(val);
                              });
                            },
                          ),
                        ),
                        const SizedBox(height: 18),

                        // ACTIVE COLOR SHADE SCALE (ALL 10 LEVELS VISIBLE)
                        _buildSectionHeader(
                          context,
                          'CURRENT COLOR SHADE SCALE (50 → 900)',
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 40,
                          child: Row(
                            children: List.generate(dynamicShades.length, (i) {
                              final shadeColor = dynamicShades[i];
                              final weight = _shadeWeights[i];
                              final isSel =
                                  (activeColor.r - shadeColor.r).abs() < 0.02 &&
                                  (activeColor.g - shadeColor.g).abs() < 0.02 &&
                                  (activeColor.b - shadeColor.b).abs() < 0.02;
                              final isShadeLight =
                                  shadeColor.computeLuminance() > 0.5;

                              return Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _hsv = HSVColor.fromColor(shadeColor);
                                    });
                                  },
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: shadeColor,
                                      border: Border.all(
                                        color: isSel
                                            ? Colors.white
                                            : Colors.white24,
                                        width: isSel ? 2.5 : 1,
                                      ),
                                      boxShadow: isSel
                                          ? [
                                              BoxShadow(
                                                color: shadeColor.withValues(
                                                  alpha: 0.6,
                                                ),
                                                blurRadius: 6,
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Center(
                                      child: isSel
                                          ? Icon(
                                              Icons.check_rounded,
                                              size: 14,
                                              color: isShadeLight
                                                  ? Colors.black
                                                  : Colors.white,
                                            )
                                          : Text(
                                              '$weight',
                                              style: TextStyle(
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.bold,
                                                color: isShadeLight
                                                    ? Colors.black.withValues(
                                                        alpha: 0.75,
                                                      )
                                                    : Colors.white.withValues(
                                                        alpha: 0.75,
                                                      ),
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                        const SizedBox(height: 22),

                        // ALL COLOR SCALES (MATERIAL COLOR FAMILIES)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildSectionHeader(
                              context,
                              'ALL COLOR SCALES (19 FAMILIES)',
                            ),
                            Text(
                              '190 Shades',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Category Filters
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children:
                                [
                                  'All',
                                  'Cool',
                                  'Warm',
                                  'Vibrant',
                                  'Neutral',
                                ].map((cat) {
                                  final isCatSel = _selectedFilter == cat;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(cat),
                                      selected: isCatSel,
                                      onSelected: (val) {
                                        if (val) {
                                          HapticFeedback.selectionClick();
                                          setState(() => _selectedFilter = cat);
                                        }
                                      },
                                      labelStyle: TextStyle(
                                        fontSize: 11,
                                        fontWeight: isCatSel
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: isCatSel
                                            ? Colors.black
                                            : colorScheme.onSurface,
                                      ),
                                      selectedColor: const Color(0xFF00E5FF),
                                      backgroundColor: isDark
                                          ? colorScheme.surfaceContainerHighest
                                          : colorScheme.surfaceContainerHigh,
                                      side: BorderSide(
                                        color: isCatSel
                                            ? const Color(0xFF00E5FF)
                                            : colorScheme.outlineVariant
                                                  .withValues(alpha: 0.3),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                    ),
                                  );
                                }).toList(),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Color Scale Rows
                        ...filteredFamilies.map((family) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? colorScheme.surfaceContainer
                                    : colorScheme.surfaceContainerHighest
                                          .withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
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
                                          color: family.materialColor[500],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${family.name} Scale',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: colorScheme.onSurface,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '50 → 900',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    height: 32,
                                    child: Row(
                                      children: _shadeWeights.map((weight) {
                                        final shadeColor =
                                            family.materialColor[weight]!;
                                        final isSel =
                                            (activeColor.r - shadeColor.r)
                                                    .abs() <
                                                0.02 &&
                                            (activeColor.g - shadeColor.g)
                                                    .abs() <
                                                0.02 &&
                                            (activeColor.b - shadeColor.b)
                                                    .abs() <
                                                0.02;
                                        return Expanded(
                                          child: GestureDetector(
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                _hsv = HSVColor.fromColor(
                                                  shadeColor,
                                                );
                                              });
                                            },
                                            child: Container(
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 1.5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: shadeColor,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: isSel
                                                    ? Border.all(
                                                        color: Colors.white,
                                                        width: 2,
                                                      )
                                                    : null,
                                                boxShadow: isSel
                                                    ? [
                                                        BoxShadow(
                                                          color: shadeColor
                                                              .withValues(
                                                                alpha: 0.7,
                                                              ),
                                                          blurRadius: 6,
                                                        ),
                                                      ]
                                                    : null,
                                              ),
                                              child: isSel
                                                  ? Icon(
                                                      Icons.check,
                                                      size: 14,
                                                      color:
                                                          shadeColor
                                                                  .computeLuminance() >
                                                              0.5
                                                          ? Colors.black
                                                          : Colors.white,
                                                    )
                                                  : null,
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 10),

                        // QUICK ESSENTIAL SWATCHES
                        _buildSectionHeader(
                          context,
                          'QUICK ESSENTIAL SWATCHES',
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _quickSwatches.map((swatch) {
                            final isSelected = activeColor == swatch;
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _hsv = HSVColor.fromColor(swatch);
                                });
                              },
                              child: Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: swatch,
                                  border: Border.all(
                                    color: isSelected
                                        ? colorScheme.onSurface
                                        : Colors.white24,
                                    width: isSelected ? 2.5 : 1,
                                  ),
                                  boxShadow: isSelected
                                      ? [
                                          BoxShadow(
                                            color: swatch.withValues(
                                              alpha: 0.6,
                                            ),
                                            blurRadius: 8,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: isSelected
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: swatch.computeLuminance() > 0.5
                                            ? Colors.black
                                            : Colors.white,
                                      )
                                    : null,
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),

                  // Fixed Bottom Action Button Bar with High-Contrast Styling
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      10,
                      20,
                      14 + MediaQuery.of(context).padding.bottom,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      border: Border(
                        top: BorderSide(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.25,
                          ),
                          width: 1,
                        ),
                      ),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: activeColor,
                          foregroundColor: isLight
                              ? Colors.black
                              : Colors.white,
                          side: BorderSide(
                            color: isLight ? Colors.black38 : Colors.white54,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 3,
                        ),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          Navigator.pop(context, activeColor);
                        },
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: activeColor,
                                border: Border.all(
                                  color: isLight
                                      ? Colors.black54
                                      : Colors.white,
                                  width: 2,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: isLight
                                        ? Colors.black26
                                        : Colors.white24,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Use This Color  •  ${_formatHex(activeColor)}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                letterSpacing: 0.4,
                                color: isLight ? Colors.black : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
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

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.0,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildSliderLabel(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.0,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildSliderTrack({
    required Gradient gradient,
    required Widget slider,
  }) {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white24, width: 1),
      ),
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 0,
          activeTrackColor: Colors.transparent,
          inactiveTrackColor: Colors.transparent,
          thumbColor: Colors.white,
          thumbShape: const RoundSliderThumbShape(
            enabledThumbRadius: 10,
            elevation: 4,
          ),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        ),
        child: slider,
      ),
    );
  }

  Widget _build2DColorScaleBox(HSVColor currentHsv) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const height = 130.0;

        void handleTouch(Offset localPosition) {
          final s = (localPosition.dx / width).clamp(0.0, 1.0);
          final v = (1.0 - (localPosition.dy / height)).clamp(0.0, 1.0);
          setState(() {
            _hsv = currentHsv.withSaturation(s).withValue(v);
          });
        }

        return GestureDetector(
          onPanStart: (d) => handleTouch(d.localPosition),
          onPanUpdate: (d) => handleTouch(d.localPosition),
          onTapDown: (d) => handleTouch(d.localPosition),
          child: Container(
            height: height,
            width: width,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white24, width: 1.5),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                children: [
                  // Hue base color with horizontal white saturation gradient
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white,
                          HSVColor.fromAHSV(
                            1.0,
                            currentHsv.hue,
                            1.0,
                            1.0,
                          ).toColor(),
                        ],
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                      ),
                    ),
                  ),
                  // Vertical black brightness gradient
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.transparent, Colors.black],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                  // Draggable thumb/indicator
                  Positioned(
                    left: (currentHsv.saturation * width - 10).clamp(
                      0.0,
                      width - 20,
                    ),
                    top: ((1.0 - currentHsv.value) * height - 10).clamp(
                      0.0,
                      height - 20,
                    ),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: currentHsv.toColor(),
                        border: Border.all(color: Colors.white, width: 2.5),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 4),
                        ],
                      ),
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
