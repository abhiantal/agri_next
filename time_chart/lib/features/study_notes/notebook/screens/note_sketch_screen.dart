// ============================================================
// FILE: lib/features/notes/screens/note_sketch_screen.dart
// Dedicated note sketching and blueprint drawing canvas
// ============================================================

import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../media_utility/media_asset_model.dart';
import '../../../../widgets/app_snackbar.dart';
import '../bottom_sheet/sketch_custom_color_picker_bottom_sheet.dart';

class NoteSketchScreen extends StatefulWidget {
  final Color noteAccentColor;

  const NoteSketchScreen({super.key, required this.noteAccentColor});

  static Future<File?> open(
    BuildContext context, {
    Color? noteAccentColor,
  }) async {
    return Navigator.push<File>(
      context,
      MaterialPageRoute(
        builder: (context) => NoteSketchScreen(
          noteAccentColor: noteAccentColor ?? const Color(0xFF00E5FF),
        ),
      ),
    );
  }

  @override
  State<NoteSketchScreen> createState() => _NoteSketchScreenState();
}

class _NoteSketchScreenState extends State<NoteSketchScreen> {
  final GlobalKey _canvasKey = GlobalKey();

  final List<DrawStroke> _strokes = [];
  final List<DrawStroke> _redoStrokes = [];
  final List<Offset> _currentPoints = [];

  late Color _currentColor;
  double _strokeWidth = 3.5;
  bool _isHighlighter = false;
  bool _isEraser = false;
  bool _showGrid = true;
  bool _isExporting = false;

  late final List<Color> _palette = [
    Colors.white,
    const Color(0xFF00E5FF), // Electric Cyan
    const Color(0xFF10B981), // Emerald
    const Color(0xFFFBBF24), // Amber
    const Color(0xFFF97316), // Orange
    const Color(0xFFEF4444), // Crimson
    const Color(0xFFA855F7), // Purple
    const Color(0xFFEC4899), // Pink
  ];

  Color get _uiAccentColor {
    final c = widget.noteAccentColor;
    if (c.computeLuminance() < 0.35) {
      return const Color(0xFF00E5FF);
    }
    return c;
  }

  @override
  void initState() {
    super.initState();
    final accent = widget.noteAccentColor;
    _currentColor = accent.computeLuminance() < 0.25
        ? const Color(0xFF00E5FF)
        : accent;
    if (_currentColor != Colors.white && !_palette.contains(_currentColor)) {
      _palette.insert(1, _currentColor);
    }
  }

  Future<void> _openCustomColorPicker() async {
    HapticFeedback.selectionClick();
    final Color? picked = await SketchCustomColorPickerBottomSheet.show(
      context,
      initialColor: _currentColor,
    );

    if (picked != null && mounted) {
      setState(() {
        _currentColor = picked;
        if (!_palette.contains(picked)) {
          _palette.insert(0, picked);
        }
      });
      HapticFeedback.mediumImpact();
    }
  }

  void _onPanStart(DragStartDetails details) {
    HapticFeedback.selectionClick();
    final RenderBox? renderBox =
        _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final localPosition = renderBox.globalToLocal(details.globalPosition);

    if (_isEraser) {
      _eraseAt(localPosition);
      return;
    }

    setState(() {
      _currentPoints.clear();
      _currentPoints.add(localPosition);
      _redoStrokes.clear();
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final RenderBox? renderBox =
        _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final localPosition = renderBox.globalToLocal(details.globalPosition);

    if (_isEraser) {
      _eraseAt(localPosition);
      return;
    }

    setState(() {
      _currentPoints.add(localPosition);
    });
  }

  void _onPanEnd(DragEndDetails details) {
    if (_isEraser) return;

    if (_currentPoints.isNotEmpty) {
      final color = _isHighlighter
          ? _currentColor.withValues(alpha: 0.35)
          : _currentColor;
      final width = _isHighlighter ? _strokeWidth * 2.8 : _strokeWidth;

      setState(() {
        _strokes.add(
          DrawStroke(
            points: List.from(_currentPoints),
            color: color,
            strokeWidth: width,
          ),
        );
        _currentPoints.clear();
      });
    }
  }

  void _eraseAt(Offset touchPoint) {
    const eraseRadius = 24.0;
    bool modified = false;

    setState(() {
      _strokes.removeWhere((stroke) {
        for (final pt in stroke.points) {
          if ((pt - touchPoint).distance <= eraseRadius) {
            modified = true;
            return true;
          }
        }
        return false;
      });
    });

    if (modified) {
      HapticFeedback.lightImpact();
    }
  }

  void _undo() {
    if (_strokes.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _redoStrokes.add(_strokes.removeLast());
    });
  }

  void _redo() {
    if (_redoStrokes.isEmpty) return;
    HapticFeedback.lightImpact();
    setState(() {
      _strokes.add(_redoStrokes.removeLast());
    });
  }

  void _clearCanvas() {
    if (_strokes.isEmpty) return;
    HapticFeedback.mediumImpact();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Clear Canvas?',
          style: TextStyle(color: colorScheme.onSurface),
        ),
        content: Text(
          'All your drawings and strokes will be removed.',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {
                _strokes.clear();
                _redoStrokes.clear();
                _currentPoints.clear();
              });
            },
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportAndSave() async {
    if (_strokes.isEmpty && _currentPoints.isEmpty) {
      snackbarService.showWarning(
        'Empty Canvas',
        description: 'Draw a sketch or diagram before saving.',
      );
      return;
    }

    setState(() => _isExporting = true);
    HapticFeedback.mediumImpact();

    try {
      await Future.delayed(const Duration(milliseconds: 50));
      final boundary =
          _canvasKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;

      if (boundary == null) {
        throw Exception('Canvas render boundary not ready');
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (byteData == null) {
        throw Exception('Failed to encode sketch image');
      }

      final Uint8List pngBytes = byteData.buffer.asUint8List();
      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final file = File('${tempDir.path}/sketch_$timestamp.png');
      await file.writeAsBytes(pngBytes);

      if (mounted) {
        Navigator.pop(context, file);
      }
    } catch (e) {
      if (mounted) {
        snackbarService.showError('Failed to save sketch');
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final effectiveAccent = isDark ? _uiAccentColor : colorScheme.primary;

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          foregroundColor: colorScheme.onSurface,
          elevation: 0,
          centerTitle: false,
          leading: IconButton(
            icon: Icon(
              Icons.close_rounded,
              color: colorScheme.onSurface,
              size: 22,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            'Sketch & Blueprint',
            style: TextStyle(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
          actions: [
            // Toggle Dot Grid
            IconButton(
              icon: Icon(
                _showGrid ? Icons.grid_4x4_rounded : Icons.grid_off_rounded,
                color: _showGrid
                    ? effectiveAccent
                    : colorScheme.onSurfaceVariant,
                size: 20,
              ),
              tooltip: _showGrid ? 'Hide Grid' : 'Show Grid',
              onPressed: () {
                HapticFeedback.selectionClick();
                setState(() => _showGrid = !_showGrid);
              },
            ),
            // Undo
            IconButton(
              icon: Icon(
                Icons.undo_rounded,
                color: _strokes.isNotEmpty
                    ? colorScheme.onSurface
                    : colorScheme.onSurface.withValues(alpha: 0.25),
                size: 20,
              ),
              tooltip: 'Undo',
              onPressed: _strokes.isNotEmpty ? _undo : null,
            ),
            // Redo
            IconButton(
              icon: Icon(
                Icons.redo_rounded,
                color: _redoStrokes.isNotEmpty
                    ? colorScheme.onSurface
                    : colorScheme.onSurface.withValues(alpha: 0.25),
                size: 20,
              ),
              tooltip: 'Redo',
              onPressed: _redoStrokes.isNotEmpty ? _redo : null,
            ),
            // Clear
            IconButton(
              icon: Icon(
                Icons.delete_sweep_rounded,
                color: colorScheme.onSurfaceVariant,
                size: 20,
              ),
              tooltip: 'Clear Canvas',
              onPressed: _clearCanvas,
            ),
            const SizedBox(width: 4),
            // Save Button
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: effectiveAccent,
                  foregroundColor: effectiveAccent.computeLuminance() > 0.5
                      ? Colors.black
                      : Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 2,
                ),
                onPressed: _isExporting ? null : _exportAndSave,
                icon: _isExporting
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: effectiveAccent.computeLuminance() > 0.5
                              ? Colors.black
                              : Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: const Text(
                  'Save',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            // Main Interactive Drawing Area
            Expanded(
              child: RepaintBoundary(
                key: _canvasKey,
                child: ClipRect(
                  child: Container(
                    color: theme.scaffoldBackgroundColor,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Grid Pattern
                        if (_showGrid)
                          CustomPaint(
                            painter: _GridPatternPainter(isDark: isDark),
                          ),

                        // Gesture Detector & Drawing Painter
                        GestureDetector(
                          onPanStart: _onPanStart,
                          onPanUpdate: _onPanUpdate,
                          onPanEnd: _onPanEnd,
                          child: CustomPaint(
                            painter: _SketchPainter(
                              strokes: _strokes,
                              currentPoints: _currentPoints,
                              currentColor: _isHighlighter
                                  ? _currentColor.withValues(alpha: 0.35)
                                  : _currentColor,
                              currentWidth: _isHighlighter
                                  ? _strokeWidth * 2.8
                                  : _strokeWidth,
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Bottom Floating Palette & Tool Controller
            _buildDrawingToolbar(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawingToolbar(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final effectiveAccent = isDark ? _uiAccentColor : colorScheme.primary;
    final dividerColor = isDark
        ? Colors.white24
        : colorScheme.outlineVariant.withValues(alpha: 0.7);
    final inactiveColor = isDark
        ? Colors.white60
        : colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      decoration: BoxDecoration(
        color: isDark ? colorScheme.surface : theme.cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.12),
            width: 1,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row 1: Tool Modes & Stroke Widths
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Pen Mode
                _buildToolButton(
                  icon: Icons.edit_rounded,
                  label: 'Pen',
                  isSelected: !_isHighlighter && !_isEraser,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _isHighlighter = false;
                      _isEraser = false;
                    });
                  },
                ),
                const SizedBox(width: 8),

                // Highlighter Mode
                _buildToolButton(
                  icon: Icons.border_color_rounded,
                  label: 'Highlighter',
                  isSelected: _isHighlighter,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _isHighlighter = true;
                      _isEraser = false;
                    });
                  },
                ),
                const SizedBox(width: 8),

                // Eraser Mode
                _buildToolButton(
                  icon: Icons.auto_fix_high_rounded,
                  label: 'Eraser',
                  isSelected: _isEraser,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _isEraser = true;
                      _isHighlighter = false;
                    });
                  },
                ),

                if (!_isEraser) ...[
                  const SizedBox(width: 14),
                  Container(height: 20, width: 1, color: dividerColor),
                  const SizedBox(width: 10),
                  // Stroke Width Pickers
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [2.0, 4.0, 7.0, 12.0].map((width) {
                      final isSel = (_strokeWidth - width).abs() < 0.5;
                      return GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _strokeWidth = width);
                        },
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isSel
                                ? effectiveAccent.withValues(alpha: 0.25)
                                : Colors.transparent,
                            border: Border.all(
                              color: isSel ? effectiveAccent : dividerColor,
                              width: 1.5,
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: width.clamp(3.0, 14.0),
                              height: width.clamp(3.0, 14.0),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isSel ? effectiveAccent : inactiveColor,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),

          if (!_isEraser) ...[
            const SizedBox(height: 12),
            // Row 2: Color Palette with Rainbow Custom Color Picker
            SizedBox(
              height: 38,
              child: Row(
                children: [
                  // Rainbow Custom Palette Button
                  GestureDetector(
                    onTap: _openCustomColorPicker,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const SweepGradient(
                          colors: [
                            Color(0xFFFF0000),
                            Color(0xFFFF7F00),
                            Color(0xFFFFFF00),
                            Color(0xFF00FF00),
                            Color(0xFF00E5FF),
                            Color(0xFF0000FF),
                            Color(0xFF8B00FF),
                            Color(0xFFFF007F),
                            Color(0xFFFF0000),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2.5),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? const Color(0xFF1E2230)
                                : Colors.white,
                          ),
                          child: Icon(
                            Icons.palette_rounded,
                            size: 18,
                            color: isDark
                                ? Colors.white
                                : colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(height: 24, width: 1, color: dividerColor),
                  const SizedBox(width: 10),
                  // Scrollable Palette Swatches
                  Expanded(
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _palette.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, i) {
                        final color = _palette[i];
                        final isSelected = _currentColor == color;
                        final isLight = color.computeLuminance() > 0.5;
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _currentColor = color);
                          },
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color,
                              border: Border.all(
                                color: isSelected
                                    ? (isDark
                                          ? Colors.white
                                          : colorScheme.primary)
                                    : dividerColor,
                                width: isSelected ? 2.5 : 1.0,
                              ),
                              boxShadow: isSelected
                                  ? [
                                      BoxShadow(
                                        color: color.withValues(alpha: 0.65),
                                        blurRadius: 10,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: isSelected
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: isLight
                                        ? Colors.black
                                        : Colors.white,
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildToolButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? _uiAccentColor : colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: 0.25)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.7,
                      )),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? accent
                : (isDark
                      ? Colors.white.withValues(alpha: 0.18)
                      : colorScheme.outlineVariant),
            width: isSelected ? 1.6 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.3),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? accent
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.85)
                        : colorScheme.onSurface),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? accent
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.9)
                          : colorScheme.onSurface),
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------
// DOTTED GRID PAINTER
// ----------------------------------------------------
class _GridPatternPainter extends CustomPainter {
  final bool isDark;

  const _GridPatternPainter({this.isDark = true});

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = isDark
          ? Colors.white.withValues(alpha: 0.12)
          : Colors.black.withValues(alpha: 0.1)
      ..style = PaintingStyle.fill;

    const spacing = 28.0;
    for (double x = spacing; x < size.width; x += spacing) {
      for (double y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.2, dotPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPatternPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

// ----------------------------------------------------
// SKETCH PAINTER
// ----------------------------------------------------
class _SketchPainter extends CustomPainter {
  final List<DrawStroke> strokes;
  final List<Offset> currentPoints;
  final Color currentColor;
  final double currentWidth;

  _SketchPainter({
    required this.strokes,
    required this.currentPoints,
    required this.currentColor,
    required this.currentWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      _drawPath(canvas, stroke.points, stroke.color, stroke.strokeWidth);
    }
    if (currentPoints.isNotEmpty) {
      _drawPath(canvas, currentPoints, currentColor, currentWidth);
    }
  }

  void _drawPath(
    Canvas canvas,
    List<Offset> points,
    Color color,
    double width,
  ) {
    if (points.isEmpty) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;

    if (points.length == 1) {
      canvas.drawCircle(
        points.first,
        width / 2,
        paint..style = PaintingStyle.fill,
      );
      return;
    }

    final path = Path();
    path.moveTo(points.first.dx, points.first.dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p1 = points[i];
      final p2 = points[i + 1];
      final mid = Offset((p1.dx + p2.dx) / 2, (p1.dy + p2.dy) / 2);
      path.quadraticBezierTo(p1.dx, p1.dy, mid.dx, mid.dy);
    }

    path.lineTo(points.last.dx, points.last.dy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SketchPainter oldDelegate) => true;
}
