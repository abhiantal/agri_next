// ============================================================
// FILE: lib/features/studybook/widgets/academic_canvas_tool_dock.dart
// PURPOSE: Sleek floating vertical tool dock for Academic Note Editor
//          Draggable, fully theme-adaptive (Light & Dark mode)
// ============================================================

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../models/study_subject_model.dart';
import '../screens/academic_note_editor_screen.dart'
    show CanvasTool, PaperTemplate, PaperTone;

class AcademicCanvasToolDock extends StatelessWidget {
  final CanvasTool activeTool;
  final Color penColor;
  final Color highlighterColor;
  final Color textColor;
  final double penWidth;
  final double highlighterWidth;
  final String fontFamily;
  final double fontSize;
  final PaperTemplate paperTemplate;
  final PaperTone paperTone;
  final bool isSaving;
  final bool isRecording;
  final String? audioMemoPath;
  final bool canUndo;
  final bool canRedo;
  final List<Color> palette;
  final List<Color> highlighterPalette;
  final StudySubjectModel? linkedSubject;
  final String chapterTitle;
  final String? selectedSubjectId;

  // Callbacks
  final ValueChanged<CanvasTool> onToolSelected;
  final ValueChanged<Color> onColorSelected;
  final VoidCallback onCustomColorPicker;
  final ValueChanged<double> onPenWidthChanged;
  final ValueChanged<double> onHighlighterWidthChanged;
  final void Function(String fontFamily, double fontSize) onTextStyleChanged;
  final void Function(PaperTemplate template, PaperTone tone)
  onPaperConfigChanged;
  final VoidCallback onSave;
  final VoidCallback onLinkCurriculum;
  final VoidCallback onRecordAudioMemo;
  final VoidCallback onInsertImage;
  final VoidCallback onOpenSketchCanvas;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onClearCanvas;

  const AcademicCanvasToolDock({
    super.key,
    required this.activeTool,
    required this.penColor,
    required this.highlighterColor,
    required this.textColor,
    required this.penWidth,
    required this.highlighterWidth,
    required this.fontFamily,
    required this.fontSize,
    required this.paperTemplate,
    required this.paperTone,
    required this.isSaving,
    required this.isRecording,
    required this.audioMemoPath,
    required this.canUndo,
    required this.canRedo,
    required this.palette,
    required this.highlighterPalette,
    required this.linkedSubject,
    required this.chapterTitle,
    required this.selectedSubjectId,
    required this.onToolSelected,
    required this.onColorSelected,
    required this.onCustomColorPicker,
    required this.onPenWidthChanged,
    required this.onHighlighterWidthChanged,
    required this.onTextStyleChanged,
    required this.onPaperConfigChanged,
    required this.onSave,
    required this.onLinkCurriculum,
    required this.onRecordAudioMemo,
    required this.onInsertImage,
    required this.onOpenSketchCanvas,
    required this.onUndo,
    required this.onRedo,
    required this.onClearCanvas,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          width: 52,
          decoration: BoxDecoration(
            color: (isDark ? Colors.black : colorScheme.surface).withValues(
              alpha: isDark ? 0.35 : 0.45,
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: (isDark ? Colors.white : colorScheme.outline).withValues(
                alpha: isDark ? 0.18 : 0.22,
              ),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. DRAG HANDLE INDICATOR
                Container(
                  width: 20,
                  height: 4,
                  margin: const EdgeInsets.only(top: 2, bottom: 6),
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),

                // 2. SAVE NOTE
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: isSaving
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.primary,
                          ),
                        )
                      : Icon(
                          Icons.check_circle_rounded,
                          color: colorScheme.primary,
                          size: 22,
                        ),
                  tooltip: 'Save Note',
                  onPressed: isSaving ? null : onSave,
                ),

                // 3. LINK CURRICULUM
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: Icon(
                    selectedSubjectId != null
                        ? Icons.school_rounded
                        : Icons.link_rounded,
                    color: colorScheme.secondary,
                    size: 20,
                  ),
                  tooltip: linkedSubject != null
                      ? '${linkedSubject!.name}${chapterTitle.isNotEmpty ? ' ➔ $chapterTitle' : ''}'
                      : 'Link Subject / Chapter',
                  onPressed: onLinkCurriculum,
                ),

                // 4. AUDIO MEMO
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  icon: isRecording
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colorScheme.error,
                          ),
                        )
                      : Icon(
                          audioMemoPath != null
                              ? Icons.mic_rounded
                              : Icons.mic_none_rounded,
                          color: audioMemoPath != null
                              ? colorScheme.error
                              : colorScheme.onSurfaceVariant,
                          size: 20,
                        ),
                  tooltip: 'Record Audio Memo',
                  onPressed: onRecordAudioMemo,
                ),

                const SizedBox(height: 4),
                Container(
                  width: 24,
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 4),

                // 5. DRAWING TOOLS
                // PEN
                _buildDockToolButton(
                  context: context,
                  tool: CanvasTool.pen,
                  icon: Icons.edit_rounded,
                  label: 'Pen',
                  activeColor: colorScheme.tertiaryFixedDim,
                ),

                // HIGHLIGHTER / MARKER
                _buildDockToolButton(
                  context: context,
                  tool: CanvasTool.highlighter,
                  icon: Icons.brush_rounded,
                  label: 'Marker',
                  activeColor: Colors.amber,
                ),

                // ERASER
                _buildDockToolButton(
                  context: context,
                  tool: CanvasTool.eraser,
                  icon: Icons.auto_fix_high_rounded,
                  label: 'Eraser',
                  activeColor: colorScheme.error,
                ),

                // TEXT TOOL
                _buildDockToolButton(
                  context: context,
                  tool: CanvasTool.text,
                  icon: Icons.text_fields_rounded,
                  label: 'Text',
                  activeColor: colorScheme.secondary,
                ),

                // SCROLL / PAN & ZOOM TOOL
                _buildDockToolButton(
                  context: context,
                  tool: CanvasTool.hand,
                  icon: Icons.pan_tool_rounded,
                  label: 'Pan & Zoom Canvas',
                  activeColor: colorScheme.tertiary,
                ),

                // MEDIA / IMAGE TOOL (Drag, Move & Resize Image)
                _buildDockToolButton(
                  context: context,
                  tool: CanvasTool.image,
                  icon: Icons.image_rounded,
                  label: 'Media / Image (Drag & Resize)',
                  activeColor: colorScheme.primary,
                  onTap: () {
                    if (activeTool != CanvasTool.image) {
                      onToolSelected(CanvasTool.image);
                    } else {
                      onInsertImage();
                    }
                  },
                ),

                // CANVAS SKETCH TOOL (NoteSketchScreen integration)
                Tooltip(
                  message: 'Sketch Blueprint Canvas',
                  child: InkWell(
                    onTap: onOpenSketchCanvas,
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 38,
                      height: 38,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      child: Center(
                        child: Icon(
                          Icons.gesture_rounded,
                          size: 20,
                          color: colorScheme.secondary,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 4),
                Container(
                  width: 24,
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 4),

                // 6. COLOR PALETTE CIRCLES
                ...(activeTool == CanvasTool.highlighter
                        ? highlighterPalette
                        : palette)
                    .take(6)
                    .map((c) => _buildColorCircle(context, c)),

                // CUSTOM COLOR PICKER BUTTON
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    Icons.colorize_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  tooltip: 'Custom Color Palette',
                  onPressed: onCustomColorPicker,
                ),

                // 7. STROKE WIDTH SELECTOR / VERTICAL SLIDER (when Pen, Marker or Text active)
                if (activeTool == CanvasTool.pen ||
                    activeTool == CanvasTool.highlighter ||
                    activeTool == CanvasTool.text) ...[
                  const SizedBox(height: 4),
                  Tooltip(
                    message: activeTool == CanvasTool.text
                        ? 'Text Size: ${fontSize.toInt()}sp'
                        : 'Adjust Thickness',
                    child: SizedBox(
                      height: 80,
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 10,
                            ),
                            activeTrackColor: colorScheme.primary,
                            inactiveTrackColor: colorScheme.outlineVariant
                                .withValues(alpha: 0.3),
                            thumbColor: colorScheme.primary,
                          ),
                          child: Slider(
                            value: activeTool == CanvasTool.text
                                ? fontSize.clamp(10.0, 50.0)
                                : (activeTool == CanvasTool.highlighter
                                          ? highlighterWidth
                                          : penWidth)
                                      .clamp(1.0, 30.0),
                            min: activeTool == CanvasTool.text ? 10.0 : 1.0,
                            max: activeTool == CanvasTool.text ? 50.0 : 30.0,
                            onChanged: (val) {
                              if (activeTool == CanvasTool.text) {
                                onTextStyleChanged(fontFamily, val);
                              } else if (activeTool == CanvasTool.highlighter) {
                                onHighlighterWidthChanged(val);
                              } else {
                                onPenWidthChanged(val);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],

                // 8. TEXT STYLING SELECTOR (when Text active)
                if (activeTool == CanvasTool.text) ...[
                  PopupMenuButton<String>(
                    tooltip: 'Font Family & Size',
                    initialValue: fontFamily,
                    onSelected: (val) {
                      if (val == 'size_up') {
                        onTextStyleChanged(
                          fontFamily,
                          math.min(32.0, fontSize + 2.0),
                        );
                      } else if (val == 'size_down') {
                        onTextStyleChanged(
                          fontFamily,
                          math.max(12.0, fontSize - 2.0),
                        );
                      } else {
                        onTextStyleChanged(val, fontSize);
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        enabled: false,
                        child: Text(
                          'Size: ${fontSize.toInt()}sp',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'size_up',
                        child: Text('A+ Increase Size'),
                      ),
                      const PopupMenuItem(
                        value: 'size_down',
                        child: Text('A- Decrease Size'),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'Default',
                        child: Text('Sans Serif'),
                      ),
                      const PopupMenuItem(value: 'serif', child: Text('Serif')),
                      const PopupMenuItem(
                        value: 'monospace',
                        child: Text('Monospace'),
                      ),
                      const PopupMenuItem(
                        value: 'cursive',
                        child: Text('Handwriting'),
                      ),
                    ],
                    child: Container(
                      width: 36,
                      height: 36,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colorScheme.outline.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          Icons.text_format_rounded,
                          size: 18,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],

                // 9. PAPER TEMPLATES & TONE SELECTOR
                _buildPaperTemplateMenu(context, colorScheme),

                const SizedBox(height: 4),
                Container(
                  width: 24,
                  height: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 4),

                // 10. UNDO
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    Icons.undo_rounded,
                    size: 19,
                    color: canUndo
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.25),
                  ),
                  tooltip: 'Undo',
                  onPressed: canUndo ? onUndo : null,
                ),

                // 11. REDO
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    Icons.redo_rounded,
                    size: 19,
                    color: canRedo
                        ? colorScheme.onSurface
                        : colorScheme.onSurface.withValues(alpha: 0.25),
                  ),
                  tooltip: 'Redo',
                  onPressed: canRedo ? onRedo : null,
                ),

                // 12. CLEAR ALL CANVAS STROKES (RED TRASH ACCENT)
                Container(
                  margin: const EdgeInsets.only(top: 4, bottom: 2),
                  decoration: BoxDecoration(
                    color: colorScheme.error.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.error.withValues(alpha: 0.35),
                      width: 0.8,
                    ),
                  ),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: colorScheme.error,
                    ),
                    tooltip: 'Clear Canvas Strokes',
                    onPressed: onClearCanvas,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDockToolButton({
    required BuildContext context,
    required CanvasTool tool,
    required IconData icon,
    required String label,
    required Color activeColor,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSelected = activeTool == tool;

    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap ?? () => onToolSelected(tool),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 38,
          height: 38,
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: isSelected
                ? activeColor.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: isSelected
                ? Border.all(color: activeColor, width: 1.6)
                : null,
          ),
          child: Center(
            child: Icon(
              icon,
              size: 20,
              color: isSelected ? activeColor : colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildColorCircle(BuildContext context, Color color) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = (activeTool == CanvasTool.highlighter)
        ? highlighterColor == color
        : (activeTool == CanvasTool.text)
        ? textColor == color
        : (penColor == color || textColor == color);

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onColorSelected(color);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        margin: const EdgeInsets.symmetric(vertical: 3),
        width: 26,
        height: 26,
        padding: EdgeInsets.all(isSelected ? 2.0 : 0.0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: isSelected
              ? Border.all(
                  color: isDark ? Colors.white : colorScheme.primary,
                  width: 2.0,
                )
              : null,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.15)
                  : Colors.black.withValues(alpha: 0.12),
              width: 0.8,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
        ),
      ),
    );
  }

  Widget _buildPaperTemplateMenu(
    BuildContext context,
    ColorScheme colorScheme,
  ) {
    return PopupMenuButton<String>(
      tooltip: 'Paper Templates & Tone',
      onSelected: (val) {
        PaperTemplate newTemplate = paperTemplate;
        PaperTone newTone = paperTone;

        if (val == 'ruled') newTemplate = PaperTemplate.ruled;
        if (val == 'grid') newTemplate = PaperTemplate.grid;
        if (val == 'dots') newTemplate = PaperTemplate.dots;
        if (val == 'cornell') newTemplate = PaperTemplate.cornell;
        if (val == 'blank') newTemplate = PaperTemplate.blank;

        if (val == 'ivory') newTone = PaperTone.ivory;
        if (val == 'white') newTone = PaperTone.white;
        if (val == 'yellow') newTone = PaperTone.yellow;
        if (val == 'dark') newTone = PaperTone.dark;

        if (newTemplate != paperTemplate) {
          if (!EntitlementGuard.canAccessCanvasTemplate(
            context: context,
            templateName: newTemplate.name,
          )) {
            return;
          }
        }

        onPaperConfigChanged(newTemplate, newTone);
      },
      itemBuilder: (ctx) => [
        const PopupMenuItem(
          enabled: false,
          child: Text(
            'PAPER STYLES:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
        const PopupMenuItem(
          value: 'ruled',
          child: Text('📝 College Ruled Lines'),
        ),
        const PopupMenuItem(value: 'grid', child: Text('📐 Engineering Grid')),
        const PopupMenuItem(value: 'dots', child: Text('⁞⁞ Dot Grid')),
        const PopupMenuItem(
          value: 'cornell',
          child: Text('🎓 Cornell Template'),
        ),
        const PopupMenuItem(value: 'blank', child: Text('⬜ Clean Blank')),
        const PopupMenuDivider(),
        const PopupMenuItem(
          enabled: false,
          child: Text(
            'PAPER TONE:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
        const PopupMenuItem(value: 'ivory', child: Text('📜 Classic Ivory')),
        const PopupMenuItem(value: 'white', child: Text('⚪ Pure White')),
        const PopupMenuItem(
          value: 'yellow',
          child: Text('📒 Legal Pad Yellow'),
        ),
        const PopupMenuItem(value: 'dark', child: Text('🌑 Dark Slate')),
      ],
      child: Tooltip(
        message: 'Paper Templates & Tone',
        child: Container(
          width: 38,
          height: 38,
          margin: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.2),
              width: 1.2,
            ),
          ),
          child: Center(
            child: Icon(
              Icons.layers_outlined,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
