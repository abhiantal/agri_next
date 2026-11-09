// ============================================================
// FILE: lib/media_utility/media_studio/widgets/studio_visual_fx_lab.dart
// PURPOSE: Visual FX, Color Filters, Real-Time Grading, and Deep Editor Launcher
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../color_filters.dart';
import '../../media_asset_model.dart';
import '../../media_editor_suite_screen.dart';

class StudioVisualFxLab extends StatefulWidget {
  final List<MediaAssetModel> assets;
  final int activeIndex;
  final String? activeFilterName;
  final Function(String? name, ColorFilter? filter) onFilterChanged;
  final double brightness;
  final ValueChanged<double> onBrightnessChanged;
  final double contrast;
  final ValueChanged<double> onContrastChanged;
  final double saturation;
  final ValueChanged<double> onSaturationChanged;
  final Function(List<MediaAssetModel>) onAssetsUpdated;

  const StudioVisualFxLab({
    super.key,
    required this.assets,
    required this.activeIndex,
    required this.activeFilterName,
    required this.onFilterChanged,
    required this.brightness,
    required this.onBrightnessChanged,
    required this.contrast,
    required this.onContrastChanged,
    required this.saturation,
    required this.onSaturationChanged,
    required this.onAssetsUpdated,
  });

  @override
  State<StudioVisualFxLab> createState() => _StudioVisualFxLabState();
}

class _StudioVisualFxLabState extends State<StudioVisualFxLab> {
  late List<Map<String, dynamic>> _filters;

  @override
  void initState() {
    super.initState();
    _filters = ColorFilters.getAllFilters()
        .where((f) => f['filter'] != null)
        .toList();
  }

  Future<void> _launchDeepEditor() async {
    HapticFeedback.mediumImpact();
    if (widget.assets.isEmpty) return;

    final result = await Navigator.push<List<MediaAssetModel>>(
      context,
      MaterialPageRoute(
        builder: (_) => MediaEditorScreen(mediaAssets: widget.assets),
      ),
    );

    if (result != null && result.isNotEmpty && mounted) {
      widget.onAssetsUpdated(result);
    }
  }

  MediaAssetModel? get _activeAsset {
    if (widget.assets.isEmpty) return null;
    if (widget.activeIndex >= 0 && widget.activeIndex < widget.assets.length) {
      return widget.assets[widget.activeIndex];
    }
    return widget.assets.first;
  }

  Widget _buildFilterThumbnail(ColorFilter? filter) {
    final asset = _activeAsset;
    final file = asset != null ? (asset.editedFile ?? asset.file) : null;
    final isVideo = asset?.type == MediaType.video;

    Widget visual;
    if (!isVideo && file != null && file.existsSync()) {
      visual = Image.file(
        file,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildFallbackSample(),
      );
    } else {
      visual = _buildFallbackSample();
    }

    if (filter != null) {
      visual = ColorFiltered(colorFilter: filter, child: visual);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: visual,
    );
  }

  Widget _buildFallbackSample() {
    return Container(
      width: 52,
      height: 52,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFF7E5F),
            Color(0xFFFEB47B),
            Color(0xFF86A8E7),
            Color(0xFF91EAE4),
          ],
        ),
      ),
      child: const Center(
        child: Icon(Icons.palette_rounded, size: 20, color: Colors.white),
      ),
    );
  }

  String _formatPercent(double val) {
    final pct = (val * 100).toInt();
    if (pct > 0) return '+$pct%';
    return '$pct%';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final hasActiveToneAdjustments = widget.brightness != 0 ||
        widget.contrast != 0 ||
        widget.saturation != 0;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 1. Deep Editor Suite Banner (Draw, Crop, Collage, Rotate) ──
          GestureDetector(
            onTap: _launchDeepEditor,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.3),
                ),
                boxShadow: [
                  BoxShadow(
                    color: colorScheme.shadow.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.brush_rounded,
                      color: colorScheme.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Open Deep Studio Suite',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Freeform Crop, Collage Layout, Brush Drawing & Rotate',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: colorScheme.onSurfaceVariant,
                    size: 14,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),

          // ── 2. Color Grading Filter Presets ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_fix_high_rounded,
                      size: 16, color: colorScheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Color Grading Presets',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              if (widget.activeFilterName != null)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onFilterChanged(null, null);
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.close_rounded,
                            size: 12, color: colorScheme.primary),
                        const SizedBox(width: 4),
                        Text(
                          'Clear Filter',
                          style: TextStyle(
                            fontSize: 10,
                            color: colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          // Horizontal Filter Selector with Real Live Thumbnails
          SizedBox(
            height: 94,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _filters.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                if (index == 0) {
                  final isNoneSelected = widget.activeFilterName == null;
                  return GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      widget.onFilterChanged(null, null);
                    },
                    child: Container(
                      width: 64,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: isNoneSelected
                            ? colorScheme.primary.withValues(alpha: 0.12)
                            : colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isNoneSelected
                              ? colorScheme.primary
                              : colorScheme.outline.withValues(alpha: 0.15),
                          width: isNoneSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              _buildFilterThumbnail(null),
                              if (isNoneSelected)
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: colorScheme.primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(Icons.check,
                                        size: 10,
                                        color: colorScheme.onPrimary),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'Normal',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isNoneSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isNoneSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final filterMap = _filters[index - 1];
                final name = filterMap['name'] as String;
                final filter = filterMap['filter'] as ColorFilter?;
                final isSelected = widget.activeFilterName == name;

                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    widget.onFilterChanged(name, filter);
                  },
                  child: Container(
                    width: 64,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colorScheme.primary.withValues(alpha: 0.12)
                          : colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.outline.withValues(alpha: 0.15),
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            _buildFilterThumbnail(filter),
                            if (isSelected)
                              Positioned(
                                top: 2,
                                right: 2,
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(Icons.check,
                                      size: 10,
                                      color: colorScheme.onPrimary),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),

          // ── 3. Light & Color Tuning Sliders ──
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.15),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.tune_rounded,
                            size: 15, color: colorScheme.primary),
                        const SizedBox(width: 6),
                        Text(
                          'Color & Tone Adjustments',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    if (hasActiveToneAdjustments)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onBrightnessChanged(0.0);
                          widget.onContrastChanged(0.0);
                          widget.onSaturationChanged(0.0);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.refresh_rounded,
                                  size: 12, color: colorScheme.primary),
                              const SizedBox(width: 4),
                              Text(
                                'Reset',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                // Brightness
                Row(
                  children: [
                    const Icon(Icons.brightness_6_rounded,
                        size: 16, color: Colors.amber),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      child: Text(
                        'Brightness',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 14),
                          trackHeight: 3,
                        ),
                        child: Slider(
                          value: widget.brightness,
                          min: -1.0,
                          max: 1.0,
                          activeColor: Colors.amber,
                          inactiveColor:
                              colorScheme.outline.withValues(alpha: 0.2),
                          onChanged: widget.onBrightnessChanged,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        _formatPercent(widget.brightness),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: widget.brightness != 0
                              ? Colors.amber
                              : colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),

                // Contrast
                Row(
                  children: [
                    Icon(Icons.contrast_rounded,
                        size: 16, color: colorScheme.primary),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      child: Text(
                        'Contrast',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 14),
                          trackHeight: 3,
                        ),
                        child: Slider(
                          value: widget.contrast,
                          min: -1.0,
                          max: 1.0,
                          activeColor: colorScheme.primary,
                          inactiveColor:
                              colorScheme.outline.withValues(alpha: 0.2),
                          onChanged: widget.onContrastChanged,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        _formatPercent(widget.contrast),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: widget.contrast != 0
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),

                // Saturation
                Row(
                  children: [
                    Icon(Icons.color_lens_rounded,
                        size: 16, color: colorScheme.secondary),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 72,
                      child: Text(
                        'Saturation',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6),
                          overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 14),
                          trackHeight: 3,
                        ),
                        child: Slider(
                          value: widget.saturation,
                          min: -1.0,
                          max: 1.0,
                          activeColor: colorScheme.secondary,
                          inactiveColor:
                              colorScheme.outline.withValues(alpha: 0.2),
                          onChanged: widget.onSaturationChanged,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 42,
                      child: Text(
                        _formatPercent(widget.saturation),
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: widget.saturation != 0
                              ? colorScheme.secondary
                              : colorScheme.onSurfaceVariant
                                  .withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
