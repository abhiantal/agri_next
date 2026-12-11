// ============================================================
// FILE: lib/features/studybook/screens/academic_note_editor_screen.dart
// PURPOSE: World-Class Digital Notebook & Academic Canvas (Inspired by Notability & GoodNotes)
//          Direct handwriting, stylus sketching, highlighters, ruled/grid paper templates,
//          placed scalable images, audio memos, and curriculum integration.
// MODULE: StudyBook Academic Learning System (Table: study_notes)
// ============================================================

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/features/study_notes/notebook/models/note_model.dart';
import 'package:time_chart/features/study_notes/notebook/repositories/note_repository.dart';
import 'package:time_chart/features/study_notes/notebook/bottom_sheet/sketch_custom_color_picker_bottom_sheet.dart';
import 'package:time_chart/features/study_notes/notebook/screens/note_sketch_screen.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/enhanced_audio_recorder.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/logger.dart';

import '../providers/study_library_provider.dart';
import '../models/study_subject_model.dart';
import '../bottom_sheets/link_curriculum_note_bottom_sheet.dart';
import '../widgets/academic_canvas_tool_dock.dart';
import '../services/study_note_pdf_service.dart';
export '../widgets/academic_canvas_tool_dock.dart' show AcademicCanvasToolDock;

/// Paper Templates (Notability & GoodNotes style)
enum PaperTemplate {
  ruled, // College ruled lines with left margin
  grid, // Math/Engineering graph grid
  dots, // Bullet journal dot grid
  cornell, // Cornell Cue, Note & Summary layout
  blank, // Plain blank paper
}

/// Paper Color Tone
enum PaperTone {
  ivory, // Warm comfortable paper
  white, // Crisp white
  yellow, // Classic legal pad
  dark, // Dark mode canvas
}

/// Active Tool on Canvas
enum CanvasTool {
  pen,
  highlighter,
  eraser,
  text,
  image,
  hand, // scroll & pan page
}

/// Individual Stroke on Canvas
class CanvasStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;
  final bool isHighlighter;

  CanvasStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
    this.isHighlighter = false,
  });

  Map<String, dynamic> toJson() => {
    'points': points.map((p) => [p.dx, p.dy]).toList(),
    'color': color.toARGB32(),
    'width': strokeWidth,
    'highlighter': isHighlighter,
  };

  factory CanvasStroke.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['points'] as List? ?? [];
    final points = <Offset>[];
    for (final pt in rawPoints) {
      if (pt is List && pt.length >= 2) {
        points.add(
          Offset((pt[0] as num).toDouble(), (pt[1] as num).toDouble()),
        );
      }
    }
    return CanvasStroke(
      points: points,
      color: Color((json['color'] as num?)?.toInt() ?? 0xFF000000),
      strokeWidth: (json['width'] as num?)?.toDouble() ?? 3.5,
      isHighlighter: json['highlighter'] == true,
    );
  }
}

/// Placed Scalable Image on Canvas
class CanvasPlacedImage {
  final String id;
  final String path;
  final String? storagePath;
  Offset position;
  double width;
  double height;

  CanvasPlacedImage({
    required this.id,
    required this.path,
    this.storagePath,
    required this.position,
    this.width = 240,
    this.height = 180,
  });

  CanvasPlacedImage copyWith({String? storagePath}) {
    return CanvasPlacedImage(
      id: id,
      path: path,
      storagePath: storagePath ?? this.storagePath,
      position: position,
      width: width,
      height: height,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    if (storagePath != null && storagePath!.isNotEmpty)
      'storage_path': storagePath,
    'x': position.dx,
    'y': position.dy,
    'width': width,
    'height': height,
  };

  factory CanvasPlacedImage.fromJson(Map<String, dynamic> json) {
    return CanvasPlacedImage(
      id: json['id']?.toString() ?? const Uuid().v4(),
      path: json['path']?.toString() ?? '',
      storagePath: json['storage_path']?.toString(),
      position: Offset(
        (json['x'] as num?)?.toDouble() ?? 40.0,
        (json['y'] as num?)?.toDouble() ?? 60.0,
      ),
      width: (json['width'] as num?)?.toDouble() ?? 240.0,
      height: (json['height'] as num?)?.toDouble() ?? 180.0,
    );
  }
}

class AcademicNoteEditorScreen extends StatefulWidget {
  final NoteModel? note;
  final String? initialSubjectId;
  final String? initialChapterTitle;
  final String? initialTopicTitle;
  final bool isReadOnly;

  const AcademicNoteEditorScreen({
    super.key,
    this.note,
    this.initialSubjectId,
    this.initialChapterTitle,
    this.initialTopicTitle,
    this.isReadOnly = false,
  });

  @override
  State<AcademicNoteEditorScreen> createState() =>
      _AcademicNoteEditorScreenState();
}

class _AcademicNoteEditorScreenState extends State<AcademicNoteEditorScreen> {
  final GlobalKey _canvasKey = GlobalKey();

  // Note Metadata Controllers
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late TextEditingController _cornellCueController;
  late TextEditingController _cornellSummaryController;

  // Curriculum Placement
  String? _selectedSubjectId;
  late String _chapterTitle;
  late String _topicTitle;

  // Canvas Mode & Templates
  PaperTemplate _paperTemplate = PaperTemplate.ruled;
  PaperTone _paperTone = PaperTone.ivory;
  CanvasTool _activeTool = CanvasTool.pen;

  // Pen & Highlighter Settings
  Color _penColor = const Color(0xFF1E293B);
  Color _highlighterColor = const Color(0xFFFFEB3B);
  double _penWidth = 3.5;
  double _highlighterWidth = 14.0;

  // Text Styling
  Color _textColor = const Color(0xFF1E293B);
  double _fontSize = 16.0;
  String _fontFamily = 'Default';
  double _canvasHeight = 1400.0;

  // Canvas Strokes & Images
  final List<CanvasStroke> _strokes = [];
  final List<CanvasStroke> _redoStrokes = [];
  final List<Offset> _currentPoints = [];
  final List<CanvasPlacedImage> _placedImages = [];
  final List<String> _mediaUrls = [];
  String? _audioMemoPath;

  bool _isSaving = false;
  bool _isCapturingForExport = false;
  bool _isRecording = false;

  // Floating Draggable Tool Dock Offset
  Offset? _dockPosition;

  // Preset Palette for quick picking
  final List<Color> _palette = [
    const Color(0xFF0F172A), // Charcoal
    const Color(0xFF2563EB), // Royal Blue
    const Color(0xFFDC2626), // Crimson
    const Color(0xFF059669), // Emerald
    const Color(0xFFD97706), // Amber
    const Color(0xFF7C3AED), // Purple
  ];

  final List<Color> _highlighterPalette = [
    const Color(0xFFFFEB3B), // Yellow
    const Color(0xFFA7F3D0), // Pastel Green
    const Color(0xFFBAE6FD), // Sky Blue
    const Color(0xFFFBCFE8), // Pink
    const Color(0xFFFDE68A), // Peach
  ];

  // Text Focus Node
  final FocusNode _contentFocusNode = FocusNode();

  // Pan & Zoom Transformation Controller
  final TransformationController _transformationController =
      TransformationController();
  double _currentZoom = 1.0;

  @override
  void initState() {
    super.initState();
    final n = widget.note;
    _titleController = TextEditingController(
      text: n?.title.isNotEmpty == true ? n!.title : '',
    );
    _contentController = TextEditingController(text: n?.content ?? '');

    final meta = n?.academicMeta ?? {};
    _cornellCueController = TextEditingController(
      text: meta['cornell_cues_text']?.toString() ?? '',
    );
    _cornellSummaryController = TextEditingController(
      text: meta['cornell_summary']?.toString() ?? '',
    );

    _selectedSubjectId = n?.subjectId ?? widget.initialSubjectId;
    _chapterTitle = n?.chapterTitle ?? widget.initialChapterTitle ?? '';
    _topicTitle = n?.topicTitle ?? widget.initialTopicTitle ?? '';

    if (widget.isReadOnly) {
      _activeTool = CanvasTool.hand;
    }

    _transformationController.addListener(_onTransformChanged);

    if (n != null) {
      _mediaUrls.addAll(n.mediaUrls);
      _audioMemoPath = n.audioUrl;

      // Restore Paper Template
      final templateStr = meta['paper_template']?.toString();
      if (templateStr != null) {
        _paperTemplate = PaperTemplate.values.firstWhere(
          (t) => t.name == templateStr,
          orElse: () => PaperTemplate.ruled,
        );
      }
      final toneStr = meta['paper_tone']?.toString();
      if (toneStr != null) {
        _paperTone = PaperTone.values.firstWhere(
          (t) => t.name == toneStr,
          orElse: () => PaperTone.ivory,
        );
      }

      _canvasHeight = (meta['canvas_height'] as num?)?.toDouble() ?? 1400.0;

      // Restore Colors & Typography Settings
      if (meta['text_color'] != null) {
        _textColor = Color((meta['text_color'] as num).toInt());
      }
      if (meta['pen_color'] != null) {
        _penColor = Color((meta['pen_color'] as num).toInt());
      }
      if (meta['highlighter_color'] != null) {
        _highlighterColor = Color((meta['highlighter_color'] as num).toInt());
      }
      if (meta['font_size'] != null) {
        _fontSize = (meta['font_size'] as num).toDouble();
      }
      if (meta['font_family'] != null) {
        _fontFamily = meta['font_family'].toString();
      }

      // Restore Strokes
      final rawStrokes = meta['canvas_strokes'];
      if (rawStrokes is List) {
        for (final item in rawStrokes) {
          if (item is Map) {
            _strokes.add(
              CanvasStroke.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }

      // Restore Placed Images
      final rawImages = meta['placed_images'];
      if (rawImages is List) {
        for (final item in rawImages) {
          if (item is Map) {
            _placedImages.add(
              CanvasPlacedImage.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _transformationController.removeListener(_onTransformChanged);
    _transformationController.dispose();
    _contentFocusNode.dispose();
    _titleController.dispose();
    _contentController.dispose();
    _cornellCueController.dispose();
    _cornellSummaryController.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final scale = _transformationController.value.getMaxScaleOnAxis();
    if ((scale - _currentZoom).abs() > 0.04) {
      setState(() => _currentZoom = scale);
    }
  }

  void _zoomIn() {
    final current = _transformationController.value.getMaxScaleOnAxis();
    final next = (current + 0.25).clamp(0.4, 4.0);
    _setZoomScale(next);
  }

  void _zoomOut() {
    final current = _transformationController.value.getMaxScaleOnAxis();
    final next = (current - 0.25).clamp(0.4, 4.0);
    _setZoomScale(next);
  }

  void _resetZoom() {
    HapticFeedback.selectionClick();
    setState(() {
      _currentZoom = 1.0;
      _transformationController.value = Matrix4.identity();
    });
  }

  void _setZoomScale(double targetScale) {
    HapticFeedback.selectionClick();
    setState(() {
      _currentZoom = targetScale;
      _transformationController.value = Matrix4.diagonal3Values(
        targetScale,
        targetScale,
        1.0,
      );
    });
  }

  // ============================================================
  // PALETTE & CUSTOM COLOR PICKER
  // ============================================================
  Future<void> _openCustomColorPicker() async {
    HapticFeedback.selectionClick();
    final Color initial = _activeTool == CanvasTool.highlighter
        ? _highlighterColor
        : _penColor;

    final Color? picked = await SketchCustomColorPickerBottomSheet.show(
      context,
      initialColor: initial,
    );

    if (picked != null && mounted) {
      setState(() {
        if (_activeTool == CanvasTool.highlighter) {
          _highlighterColor = picked;
          if (!_highlighterPalette.contains(picked)) {
            _highlighterPalette.insert(0, picked);
          }
        } else if (_activeTool == CanvasTool.text) {
          _textColor = picked;
        } else {
          _penColor = picked;
          if (!_palette.contains(picked)) {
            _palette.insert(0, picked);
          }
        }
      });
      HapticFeedback.mediumImpact();
    }
  }

  // ============================================================
  // UNDO & REDO
  // ============================================================
  void _undo() {
    if (_strokes.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _redoStrokes.add(_strokes.removeLast());
    });
  }

  void _redo() {
    if (_redoStrokes.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      _strokes.add(_redoStrokes.removeLast());
    });
  }

  // ============================================================
  // INSERT MEDIA / IMAGES ON CANVAS
  // ============================================================
  Future<void> _insertImageOnCanvas() async {
    HapticFeedback.selectionClick();
    try {
      final pickedFiles = await EnhancedMediaPicker.pickMultipleMedia(
        context,
        config: const MediaPickerConfig(
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: false,
        ),
      );

      if (pickedFiles.isNotEmpty && mounted) {
        final List<CanvasPlacedImage> newImages = [];
        for (int i = 0; i < pickedFiles.length; i++) {
          final f = pickedFiles[i];

          double initialWidth = 260.0;
          double initialHeight = 200.0;
          try {
            final bytes = await f.readAsBytes();
            final decoded = await decodeImageFromList(bytes);
            if (decoded.width > 0 && decoded.height > 0) {
              final aspect = decoded.width / decoded.height;
              if (aspect < 1.0) {
                // Portrait mobile screenshots
                initialWidth = 240.0;
                initialHeight = (initialWidth / aspect).clamp(180.0, 520.0);
              } else {
                // Landscape / Square images
                initialWidth = 280.0;
                initialHeight = (initialWidth / aspect).clamp(140.0, 360.0);
              }
            }
          } catch (_) {}

          newImages.add(
            CanvasPlacedImage(
              id: const Uuid().v4(),
              path: f.path,
              position: Offset(40.0 + (i * 30), 120.0 + (i * 30)),
              width: initialWidth,
              height: initialHeight,
            ),
          );
        }

        if (!mounted) return;
        setState(() {
          _placedImages.addAll(newImages);
          _activeTool = CanvasTool.image;
        });
        AppSnackbar.success(
          '${pickedFiles.length} visual item(s) placed on canvas',
        );
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.error('Could not add image. Please try again.');
    }
  }

  // ============================================================
  // SKETCH BLUEPRINT CANVAS (NoteSketchScreen integration)
  // ============================================================
  Future<void> _openSketchCanvas() async {
    HapticFeedback.selectionClick();
    try {
      final file = await NoteSketchScreen.open(
        context,
        noteAccentColor: _penColor,
      );
      if (file != null && mounted) {
        setState(() {
          _placedImages.add(
            CanvasPlacedImage(
              id: const Uuid().v4(),
              path: file.path,
              position: Offset(
                40.0 + (_placedImages.length * 20),
                120.0 + (_placedImages.length * 20),
              ),
              width: 280,
              height: 220,
            ),
          );
          _activeTool = CanvasTool.image;
        });
        AppSnackbar.success('Blueprint sketch added to canvas');
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.error('Could not open sketch canvas. Please try again.');
    }
  }

  void _clearCanvasPrompt() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Canvas?'),
        content: const Text('All your drawings and strokes will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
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

  // ============================================================
  // AUDIO MEMO (Notability Mic Header)
  // ============================================================
  Future<void> _recordAudioMemo() async {
    HapticFeedback.mediumImpact();
    try {
      setState(() => _isRecording = true);
      final recordedFile = await EnhancedAudioRecorder.show(context);
      if (recordedFile != null && mounted) {
        setState(() {
          _audioMemoPath = recordedFile.path;
          _mediaUrls.add(recordedFile.path);
        });
        AppSnackbar.success('🎙️ Lecture audio memo attached to canvas');
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.error(
        'Could not record audio memo. Please check permissions.',
      );
    } finally {
      if (mounted) setState(() => _isRecording = false);
    }
  }

  // ============================================================
  // SAVE NOTABILITY CANVAS TO REPOSITORY & PNG EXPORT
  // ============================================================
  Future<NoteModel?> _saveCanvas({bool popOnSuccess = true}) async {
    if (_isSaving) return null;
    final rawTitle = _titleController.text.trim();
    final title = rawTitle.isEmpty ? 'Untitled Note' : rawTitle;
    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final canvasWidth = MediaQuery.of(context).size.width;

    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _isCapturingForExport = true;
    });
    HapticFeedback.mediumImpact();

    try {
      final noteId = widget.note?.id ?? const Uuid().v4();

      // 1. Export clean High-Resolution PNG of Canvas (with selection handles/cursor hidden)
      await WidgetsBinding.instance.endOfFrame;
      await Future.delayed(const Duration(milliseconds: 50));
      final boundary =
          _canvasKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;

      String? uploadedCanvasPath;
      String? localCanvasPath;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
        final ByteData? byteData = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (byteData != null) {
          final tempDir = await getTemporaryDirectory();
          final timestamp = DateTime.now().millisecondsSinceEpoch;
          final canvasFile = File('${tempDir.path}/canvas_$timestamp.png');
          await canvasFile.writeAsBytes(byteData.buffer.asUint8List());
          localCanvasPath = canvasFile.path;

          // Upload to Supabase notes-media storage: {userId}/{noteId}/notes-media/{hash}.png
          try {
            uploadedCanvasPath = await UniversalMediaService().uploadSingle(
              file: canvasFile,
              bucket: MediaBucket.notesMedia,
              customPath: noteId,
            );

            if (uploadedCanvasPath != null) {
              UniversalMediaService().primeLocalCache(
                uploadedCanvasPath,
                canvasFile.path,
              );
            }
          } catch (e) {
            logW('⚠️ Failed to upload canvas PNG to notes-media: $e');
          }
        }
      }

      // 2. Upload audio memo if recorded locally
      String? canonicalAudioPath = _audioMemoPath;
      if (_audioMemoPath != null) {
        final audioFile = File(_audioMemoPath!);
        if (audioFile.existsSync()) {
          try {
            final remoteAudio = await UniversalMediaService().uploadSingle(
              file: audioFile,
              bucket: MediaBucket.notesMedia,
              customPath: noteId,
            );
            if (remoteAudio != null) {
              UniversalMediaService().primeLocalCache(
                remoteAudio,
                audioFile.path,
              );
              canonicalAudioPath = remoteAudio;
            }
          } catch (e) {
            logW('⚠️ Failed to upload audio memo: $e');
          }
        }
      }

      // 2b. Upload clean un-selected placed images to notes-media so A4 PDF generation
      //     and cross-device sync always have pristine source visuals without canvas handles
      for (int i = 0; i < _placedImages.length; i++) {
        final placed = _placedImages[i];
        if ((placed.storagePath == null || placed.storagePath!.isEmpty) &&
            placed.path.isNotEmpty) {
          final imgFile = File(placed.path);
          if (imgFile.existsSync()) {
            try {
              final remotePlaced = await UniversalMediaService().uploadSingle(
                file: imgFile,
                bucket: MediaBucket.notesMedia,
                customPath: noteId,
              );
              if (remotePlaced != null && remotePlaced.isNotEmpty) {
                UniversalMediaService().primeLocalCache(
                  remotePlaced,
                  imgFile.path,
                );
                _placedImages[i] = placed.copyWith(storagePath: remotePlaced);
              }
            } catch (e) {
              logW('⚠️ Failed to upload placed canvas image: $e');
            }
          }
        }
      }

      // 3. Assemble unified media list containing solely the latest clean canvas & audio
      final List<String> finalMediaUrls = [];
      final resolvedCanvasRef =
          (uploadedCanvasPath != null && uploadedCanvasPath.isNotEmpty)
          ? uploadedCanvasPath
          : localCanvasPath;
      if (resolvedCanvasRef != null && resolvedCanvasRef.isNotEmpty) {
        finalMediaUrls.add(resolvedCanvasRef);
      }
      if (canonicalAudioPath != null && canonicalAudioPath.isNotEmpty) {
        finalMediaUrls.add(canonicalAudioPath);
      }

      // 4. Prepare Meta and Serialization
      final now = DateTime.now();
      final academicMeta = <String, dynamic>{
        ...?widget.note?.academicMeta,
        'app_theme': isDarkTheme ? 'dark' : 'light',
        'paper_template': _paperTemplate.name,
        'paper_tone': _paperTone.name,
        'pen_color': _penColor.toARGB32(),
        'highlighter_color': _highlighterColor.toARGB32(),
        'text_color': _textColor.toARGB32(),
        'font_size': _fontSize,
        'font_family': _fontFamily,
        'cornell_cues_text': _cornellCueController.text.trim(),
        'cornell_summary': _cornellSummaryController.text.trim(),
        'canvas_width': canvasWidth,
        'canvas_height': _canvasHeight,
        'canvas_strokes': _strokes.map((s) => s.toJson()).toList(),
        'placed_images': _placedImages.map((img) => img.toJson()).toList(),
      };

      final repo = NoteRepository();
      final model = NoteModel(
        id: noteId,
        title: title,
        content: _contentController.text.trim(),
        subjectId: _selectedSubjectId,
        chapterTitle: _chapterTitle,
        topicTitle: _topicTitle,
        noteType: 'canvas',
        documentUrl: widget.note?.documentUrl,
        audioUrl: canonicalAudioPath,
        academicMeta: academicMeta,
        mediaUrls: finalMediaUrls.isNotEmpty
            ? finalMediaUrls
            : (widget.note?.mediaUrls ?? []),
        createdAt: widget.note?.createdAt ?? now,
        updatedAt: now,
      );

      if (widget.note != null) {
        await repo.updateNote(model);
      } else {
        await repo.createNote(model);
      }

      // Refresh local themed PDF cache synchronously before navigating back so
      // immediate viewer/attachment previews reflect this exact save cleanly.
      await StudyNotePdfService.ensureLocalPdf(
        note: model,
        isDarkTheme: isDarkTheme,
        forceRegenerate: true,
      );

      if (mounted) {
        AppSnackbar.success('✨ Canvas saved successfully');
        if (popOnSuccess) {
          Navigator.pop(context);
        }
      }
      return model;
    } catch (e) {
      if (mounted) {
        AppSnackbar.error('Failed to save canvas. Please try again.');
      }
      return null;
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _isCapturingForExport = false;
        });
      }
    }
  }

  Future<void> _exportAsPdf() async {
    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final model = await _saveCanvas(popOnSuccess: false);
    if (model != null && mounted) {
      await StudyNotePdfService.previewOrPrintPdf(
        context,
        model,
        isDarkTheme: isDarkTheme,
      );
    }
  }

  // ============================================================
  // ERASER HIT DETECTION
  // ============================================================
  void _eraseAtPoint(Offset point) {
    bool removedAny = false;
    _strokes.removeWhere((stroke) {
      for (final p in stroke.points) {
        if ((p - point).distanceSquared < 600) {
          removedAny = true;
          return true;
        }
      }
      return false;
    });

    if (removedAny) {
      HapticFeedback.selectionClick();
      setState(() {});
    }
  }

  // ============================================================
  // PAPER COLORS
  // ============================================================
  Color _getPaperBgColor(bool isDark) {
    switch (_paperTone) {
      case PaperTone.ivory:
        return const Color(0xFFFBF8F1);
      case PaperTone.white:
        return const Color(0xFFFFFFFF);
      case PaperTone.yellow:
        return const Color(0xFFFEFCE8);
      case PaperTone.dark:
        return const Color(0xFF131823);
    }
  }

  // ============================================================
  // BUILD UI
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final libraryProvider = context.watch<StudyLibraryProvider>();
    final subjects = libraryProvider.subjects;

    StudySubjectModel? linkedSubject;
    if (_selectedSubjectId != null && subjects.isNotEmpty) {
      try {
        linkedSubject = subjects.firstWhere((s) => s.id == _selectedSubjectId);
      } catch (_) {}
    }

    final screenSize = MediaQuery.sizeOf(context);
    final topPadding = MediaQuery.of(context).padding.top;
    final maxDockX = math.max(6.0, screenSize.width - 56.0);
    final maxDockY = math.max(topPadding + 6.0, screenSize.height - 200.0);
    final defaultX = (screenSize.width - 58.0).clamp(6.0, maxDockX);
    final defaultY = (topPadding + 48.0).clamp(topPadding + 6.0, maxDockY);
    final rawDock = _dockPosition ?? Offset(defaultX, defaultY);
    final dockPos = Offset(
      rawDock.dx.clamp(6.0, maxDockX),
      rawDock.dy.clamp(topPadding + 6.0, maxDockY),
    );

    return Scaffold(
      backgroundColor: _getPaperBgColor(isDark),
      body: Stack(
        children: [
          // 1. CANVAS VIEWPORT (FULL-BLEED SEAMLESS DIGITAL PAPER WITH PAN & ZOOM)
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _transformationController,
              panEnabled: widget.isReadOnly || _activeTool == CanvasTool.hand,
              scaleEnabled: widget.isReadOnly || _activeTool == CanvasTool.hand,
              minScale: 0.4,
              maxScale: 4.0,
              boundaryMargin: const EdgeInsets.symmetric(
                horizontal: 160,
                vertical: 400,
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.zero,
                physics:
                    (_activeTool == CanvasTool.pen ||
                        _activeTool == CanvasTool.highlighter ||
                        _activeTool == CanvasTool.eraser ||
                        _activeTool == CanvasTool.hand)
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    RepaintBoundary(
                      key: _canvasKey,
                      child: Container(
                        width: screenSize.width,
                        height: _canvasHeight,
                        color: _getPaperBgColor(isDark),
                        child: Stack(
                          children: [
                            // 1. Digital Paper Background (Ruled, Grid, Dots, Cornell)
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _PaperBackgroundPainter(
                                  template: _paperTemplate,
                                  tone: _paperTone,
                                  isDark: isDark,
                                ),
                              ),
                            ),

                            // 2. Cornell Zone Labels (if Cornell Template)
                            if (_paperTemplate == PaperTemplate.cornell)
                              _buildCornellZoneFields(isDark),

                            // 3. Main Lined Text Editor (aligned with ruling)
                            _buildNotebookTextLayer(isDark),

                            // 4. Placed Scalable Images
                            ..._placedImages.map(
                              (img) => _buildPlacedImageWidget(img, isDark),
                            ),

                            // 5. Stylus & Handwriting Drawing Layer
                            Positioned.fill(
                              child: IgnorePointer(
                                ignoring:
                                    widget.isReadOnly ||
                                    _activeTool == CanvasTool.text ||
                                    _activeTool == CanvasTool.image ||
                                    _activeTool == CanvasTool.hand,
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onPanStart: (details) {
                                    if (_activeTool == CanvasTool.text ||
                                        _activeTool == CanvasTool.image ||
                                        _activeTool == CanvasTool.hand) {
                                      return;
                                    }

                                    final local = details.localPosition;

                                    if (_activeTool == CanvasTool.eraser) {
                                      _eraseAtPoint(local);
                                      return;
                                    }

                                    setState(() {
                                      _currentPoints.clear();
                                      _currentPoints.add(local);
                                    });
                                  },
                                  onPanUpdate: (details) {
                                    if (_activeTool == CanvasTool.text ||
                                        _activeTool == CanvasTool.image ||
                                        _activeTool == CanvasTool.hand) {
                                      return;
                                    }

                                    final local = details.localPosition;

                                    if (_activeTool == CanvasTool.eraser) {
                                      _eraseAtPoint(local);
                                      return;
                                    }

                                    setState(() {
                                      _currentPoints.add(local);
                                    });
                                  },
                                  onPanEnd: (details) {
                                    if (_activeTool == CanvasTool.text ||
                                        _activeTool == CanvasTool.image ||
                                        _activeTool == CanvasTool.hand) {
                                      return;
                                    }

                                    if (_activeTool == CanvasTool.eraser) {
                                      return;
                                    }

                                    if (_currentPoints.isNotEmpty) {
                                      final isHigh =
                                          _activeTool == CanvasTool.highlighter;
                                      setState(() {
                                        _strokes.add(
                                          CanvasStroke(
                                            points: List.from(_currentPoints),
                                            color: isHigh
                                                ? _highlighterColor.withValues(
                                                    alpha: 0.45,
                                                  )
                                                : _penColor,
                                            strokeWidth: isHigh
                                                ? _highlighterWidth
                                                : _penWidth,
                                            isHighlighter: isHigh,
                                          ),
                                        );
                                        _currentPoints.clear();
                                        _redoStrokes.clear();
                                      });
                                    }
                                  },
                                  child: CustomPaint(
                                    painter: _CanvasStrokesPainter(
                                      strokes: _strokes,
                                      currentPoints: _currentPoints,
                                      activeColor:
                                          _activeTool == CanvasTool.highlighter
                                          ? _highlighterColor.withValues(
                                              alpha: 0.45,
                                            )
                                          : _penColor,
                                      activeWidth:
                                          _activeTool == CanvasTool.highlighter
                                          ? _highlighterWidth
                                          : _penWidth,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (!widget.isReadOnly)
                      TextButton.icon(
                        icon: const Icon(
                          Icons.add_circle_outline_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'Extend Page (+600px)',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: colorScheme.surfaceContainerLow,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: colorScheme.outline.withValues(
                                alpha: 0.15,
                              ),
                            ),
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          setState(() => _canvasHeight += 600.0);
                          AppSnackbar.info(title: 'Canvas extended (+600px)');
                        },
                      ),
                    const SizedBox(height: 80),
                  ],
                ),
              ),
            ),
          ),

          // ZOOM TOOLBAR (Shown when Pan/Zoom Tool is Active)
          if (_activeTool == CanvasTool.hand)
            Positioned(
              bottom: 24,
              left: 0,
              right: 0,
              child: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.black : colorScheme.surface)
                            .withValues(alpha: isDark ? 0.35 : 0.45),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: (isDark ? Colors.white : colorScheme.outline)
                              .withValues(alpha: isDark ? 0.18 : 0.22),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.25 : 0.08,
                            ),
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                              size: 20,
                            ),
                            tooltip: 'Zoom Out',
                            color: colorScheme.onSurface,
                            onPressed: _zoomOut,
                          ),
                          GestureDetector(
                            onTap: _resetZoom,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.primary.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '${(_currentZoom * 100).toInt()}%',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.add_circle_outline_rounded,
                              size: 20,
                            ),
                            tooltip: 'Zoom In',
                            color: colorScheme.onSurface,
                            onPressed: _zoomIn,
                          ),
                          const SizedBox(width: 4),
                          TextButton.icon(
                            icon: const Icon(
                              Icons.restart_alt_rounded,
                              size: 16,
                            ),
                            label: const Text(
                              'Reset',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              foregroundColor: colorScheme.secondary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                            ),
                            onPressed: _resetZoom,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // 2. FLOATING MINIMAL TOP-LEFT TITLE & BACK PILL
          Positioned(
            top: topPadding + 8,
            left: 12,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.black : colorScheme.surface)
                        .withValues(alpha: isDark ? 0.35 : 0.45),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: (isDark ? Colors.white : colorScheme.outline)
                          .withValues(alpha: isDark ? 0.18 : 0.22),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: isDark ? 0.20 : 0.06,
                        ),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 16,
                          color: colorScheme.onSurface,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        tooltip: 'Back',
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: TextField(
                          controller: _titleController,
                          readOnly: widget.isReadOnly,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            filled: false,
                            fillColor: Colors.transparent,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                            hintText: 'Note Title...',
                            hintStyle: TextStyle(
                              color: colorScheme.onSurface.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.isReadOnly) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'View Only',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 4),
                      IconButton(
                        icon: const Icon(
                          Icons.picture_as_pdf_rounded,
                          size: 16,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        color: Colors.amber.shade800,
                        tooltip: 'Export / Download PDF',
                        onPressed: _exportAsPdf,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 3. FLOATING ADJUSTABLE / DRAGGABLE SIDE COLUMN TOOL DOCK (HIDDEN IN VIEW-ONLY MODE)
          if (!widget.isReadOnly)
            Positioned(
              left: dockPos.dx,
              top: dockPos.dy,
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    final newX = (dockPos.dx + details.delta.dx).clamp(
                      6.0,
                      maxDockX,
                    );
                    final newY = (dockPos.dy + details.delta.dy).clamp(
                      topPadding + 6.0,
                      maxDockY,
                    );
                    _dockPosition = Offset(newX, newY);
                  });
                },
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: math.max(
                      80.0,
                      screenSize.height - dockPos.dy - 16,
                    ),
                  ),
                  child: AcademicCanvasToolDock(
                    activeTool: _activeTool,
                    penColor: _penColor,
                    highlighterColor: _highlighterColor,
                    textColor: _textColor,
                    penWidth: _penWidth,
                    highlighterWidth: _highlighterWidth,
                    fontFamily: _fontFamily,
                    fontSize: _fontSize,
                    paperTemplate: _paperTemplate,
                    paperTone: _paperTone,
                    isSaving: _isSaving,
                    isRecording: _isRecording,
                    audioMemoPath: _audioMemoPath,
                    canUndo: _strokes.isNotEmpty,
                    canRedo: _redoStrokes.isNotEmpty,
                    palette: _palette,
                    highlighterPalette: _highlighterPalette,
                    linkedSubject: linkedSubject,
                    chapterTitle: _chapterTitle,
                    selectedSubjectId: _selectedSubjectId,
                    onToolSelected: (tool) {
                      setState(() {
                        _activeTool = tool;
                      });
                      if (tool == CanvasTool.text) {
                        _contentFocusNode.requestFocus();
                      } else {
                        _contentFocusNode.unfocus();
                      }
                    },
                    onColorSelected: (color) {
                      setState(() {
                        _penColor = color;
                        _textColor = color;
                        if (_activeTool == CanvasTool.highlighter) {
                          _highlighterColor = color;
                        }
                      });
                    },
                    onCustomColorPicker: _openCustomColorPicker,
                    onPenWidthChanged: (w) => setState(() => _penWidth = w),
                    onHighlighterWidthChanged: (w) =>
                        setState(() => _highlighterWidth = w),
                    onTextStyleChanged: (font, size) {
                      setState(() {
                        _fontFamily = font;
                        _fontSize = size;
                      });
                    },
                    onPaperConfigChanged: (tpl, tone) {
                      setState(() {
                        _paperTemplate = tpl;
                        _paperTone = tone;
                      });
                    },
                    onSave: _saveCanvas,
                    onLinkCurriculum: _openCurriculumPicker,
                    onRecordAudioMemo: _recordAudioMemo,
                    onInsertImage: _insertImageOnCanvas,
                    onOpenSketchCanvas: _openSketchCanvas,
                    onUndo: _undo,
                    onRedo: _redo,
                    onClearCanvas: _clearCanvasPrompt,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ============================================================
  // NOTEBOOK TEXT LAYER (ALIGNED WITH PAPER RULING)
  // ============================================================
  Widget _buildNotebookTextLayer(bool isDark) {
    final double leftPadding = _paperTemplate == PaperTemplate.cornell
        ? 230.0
        : (_paperTemplate == PaperTemplate.ruled ? 64.0 : 28.0);

    return Positioned(
      left: leftPadding,
      right: 28,
      top: 24,
      bottom: _paperTemplate == PaperTemplate.cornell ? 180.0 : 40.0,
      child: IgnorePointer(
        ignoring: widget.isReadOnly || _activeTool != CanvasTool.text,
        child: TextField(
          controller: _contentController,
          readOnly: widget.isReadOnly,
          focusNode: _contentFocusNode,
          maxLines: null,
          expands: true,
          style: TextStyle(
            fontSize: _fontSize,
            height: 1.88, // Aligns lines precisely with 32px ruled lines
            color:
                (_paperTone == PaperTone.dark &&
                    _textColor == const Color(0xFF1E293B))
                ? Colors.white70
                : _textColor,
            fontFamily: _fontFamily == 'Default' ? null : _fontFamily,
          ),
          decoration: InputDecoration(
            filled: false,
            fillColor: Colors.transparent,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            errorBorder: InputBorder.none,
            hintText:
                (_activeTool == CanvasTool.text &&
                    !_isCapturingForExport &&
                    !widget.isReadOnly)
                ? 'Tap anywhere to type directly on paper lines...'
                : '',
            hintStyle: TextStyle(
              color: (_paperTone == PaperTone.dark
                  ? Colors.white24
                  : Colors.black26),
              fontSize: _fontSize,
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // CORNELL TEMPLATE FIELDS (CUES & SUMMARY)
  // ============================================================
  Widget _buildCornellZoneFields(bool isDark) {
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: widget.isReadOnly || _activeTool != CanvasTool.text,
        child: Stack(
          children: [
            // Left Cues Column
            Positioned(
              left: 16,
              width: 190,
              top: 24,
              bottom: 180,
              child: TextField(
                controller: _cornellCueController,
                readOnly: widget.isReadOnly,
                maxLines: null,
                expands: true,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  height: 1.88,
                  color: isDark ? Colors.amberAccent : const Color(0xFFB45309),
                ),
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  hintText: (_isCapturingForExport || widget.isReadOnly)
                      ? ''
                      : 'Cues, Questions & Active Recall...',
                  hintStyle: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            ),
            // Bottom Summary Zone
            Positioned(
              left: 24,
              right: 24,
              bottom: 16,
              height: 140,
              child: TextField(
                controller: _cornellSummaryController,
                readOnly: widget.isReadOnly,
                maxLines: null,
                expands: true,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : const Color(0xFF1E293B),
                ),
                decoration: const InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  hintText: 'Executive Lecture Summary (Key 2-3 Takeaways)...',
                  hintStyle: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // PLACED IMAGES (DRAGGABLE & RESIZABLE ON CANVAS)
  // ============================================================
  Widget _buildPlacedImageWidget(CanvasPlacedImage img, bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSelected =
        !_isCapturingForExport &&
        !widget.isReadOnly &&
        _activeTool == CanvasTool.image;

    return Positioned(
      left: img.position.dx,
      top: img.position.dy,
      child: GestureDetector(
        onTap: () {
          if (widget.isReadOnly) return;
          if (_activeTool != CanvasTool.image) {
            setState(() => _activeTool = CanvasTool.image);
          }
        },
        onPanUpdate: (details) {
          if (widget.isReadOnly) return;
          if (_activeTool == CanvasTool.image ||
              _activeTool == CanvasTool.hand) {
            setState(() {
              img.position += details.delta;
            });
          }
        },
        child: Container(
          width: img.width,
          height: img.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? colorScheme.primary : Colors.transparent,
              width: isSelected ? 2.0 : 0.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isSelected ? 0.28 : 0.12),
                blurRadius: isSelected ? 12 : 6,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // 1. Placed Image File
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Builder(
                    builder: (context) {
                      final localFile = File(img.path);
                      if (localFile.existsSync()) {
                        return Image.file(
                          localFile,
                          width: img.width,
                          height: img.height,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                                color: colorScheme.surfaceContainerHighest,
                                child: Icon(
                                  Icons.broken_image_rounded,
                                  color: colorScheme.error,
                                ),
                              ),
                        );
                      }
                      return FutureBuilder<String?>(
                        future: UniversalMediaService().resolveUrl(
                          img.path,
                          MediaBucket.notesMedia,
                        ),
                        builder: (context, snapshot) {
                          final resolvedUrl = snapshot.data;
                          if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
                            if (resolvedUrl.startsWith('http://') ||
                                resolvedUrl.startsWith('https://')) {
                              return Image.network(
                                resolvedUrl,
                                width: img.width,
                                height: img.height,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) =>
                                    Container(
                                      color:
                                          colorScheme.surfaceContainerHighest,
                                      child: Icon(
                                        Icons.broken_image_rounded,
                                        color: colorScheme.error,
                                      ),
                                    ),
                              );
                            } else {
                              final cached = File(resolvedUrl);
                              if (cached.existsSync()) {
                                return Image.file(
                                  cached,
                                  width: img.width,
                                  height: img.height,
                                  fit: BoxFit.contain,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Container(
                                        color:
                                            colorScheme.surfaceContainerHighest,
                                        child: Icon(
                                          Icons.broken_image_rounded,
                                          color: colorScheme.error,
                                        ),
                                      ),
                                );
                              }
                            }
                          }
                          return Container(
                            color: colorScheme.surfaceContainerHighest,
                            child: const Center(
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ),

              // 2. Drag Position Handle Badge (Top-Left)
              if (isSelected)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 4,
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.open_with_rounded,
                          size: 12,
                          color: Colors.white,
                        ),
                        SizedBox(width: 3),
                        Text(
                          'Drag',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // 3. Delete Button (Top-Right)
              if (isSelected)
                Positioned(
                  right: 4,
                  top: 4,
                  child: GestureDetector(
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      setState(() {
                        _placedImages.remove(img);
                      });
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: colorScheme.error,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.3),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.close_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),

              // 4. Resize Corner Handle (Bottom-Right)
              if (isSelected)
                Positioned(
                  right: -8,
                  bottom: -8,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (details) {
                      setState(() {
                        final currentAspect = (img.width > 0 && img.height > 0)
                            ? (img.width / img.height)
                            : 1.0;
                        final newWidth = math.max(
                          80.0,
                          img.width + details.delta.dx,
                        );
                        img.width = newWidth;
                        img.height = math.max(60.0, newWidth / currentAspect);
                      });
                    },
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: colorScheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.primary.withValues(alpha: 0.5),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.crop_free_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // CURRICULUM SELECTION BOTTOM SHEET
  // ============================================================
  Future<void> _openCurriculumPicker() async {
    HapticFeedback.selectionClick();
    final result = await LinkCurriculumNoteBottomSheet.show(
      context,
      initialSubjectId: _selectedSubjectId,
      initialChapterTitle: _chapterTitle,
      initialTopicTitle: _topicTitle,
    );

    if (!mounted || result == null) return;
    setState(() {
      if (result.isCleared) {
        _selectedSubjectId = null;
        _chapterTitle = '';
        _topicTitle = '';
      } else {
        _selectedSubjectId = result.subjectId;
        _chapterTitle = result.chapterTitle ?? '';
        _topicTitle = result.topicTitle ?? '';
      }
    });
  }
}

// ============================================================
// PAINTER 1: DIGITAL NOTEBOOK PAPER BACKGROUND
// ============================================================
class _PaperBackgroundPainter extends CustomPainter {
  final PaperTemplate template;
  final PaperTone tone;
  final bool isDark;

  _PaperBackgroundPainter({
    required this.template,
    required this.tone,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (template == PaperTemplate.blank) return;

    final bool isPaperDark = tone == PaperTone.dark;

    final linePaint = Paint()
      ..color = (isPaperDark
          ? const Color(0xFF283348)
          : const Color(0xFFCBD5E1).withValues(alpha: 0.75))
      ..strokeWidth = 0.8
      ..isAntiAlias = true;

    final marginPaint = Paint()
      ..color = (isPaperDark
          ? const Color(0xFFEF4444).withValues(alpha: 0.35)
          : const Color(0xFFF87171).withValues(alpha: 0.6))
      ..strokeWidth = 1.2
      ..isAntiAlias = true;

    const double lineHeight = 32.0;

    // RULED / LINED PAPER
    if (template == PaperTemplate.ruled) {
      // Horizontal Blue/Grey Ruling Lines
      for (double y = lineHeight; y < size.height; y += lineHeight) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
      }
      // Vertical Red Margin Line
      canvas.drawLine(
        const Offset(48, 0),
        Offset(48, size.height),
        marginPaint,
      );
    }

    // GRID PAPER
    if (template == PaperTemplate.grid) {
      const double gridSize = 24.0;
      for (double x = gridSize; x < size.width; x += gridSize) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
      }
      for (double y = gridSize; y < size.height; y += gridSize) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
      }
    }

    // DOT GRID PAPER
    if (template == PaperTemplate.dots) {
      const double dotSpacing = 24.0;
      final dotPaint = Paint()
        ..color = (isPaperDark ? Colors.white30 : const Color(0xFF94A3B8))
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round;

      for (double x = dotSpacing; x < size.width; x += dotSpacing) {
        for (double y = dotSpacing; y < size.height; y += dotSpacing) {
          canvas.drawCircle(Offset(x, y), 0.9, dotPaint);
        }
      }
    }

    // CORNELL TEMPLATE
    if (template == PaperTemplate.cornell) {
      const double cueWidth = 210.0;
      final double summaryY = size.height - 170.0;

      // Vertical Cue Divider
      canvas.drawLine(
        const Offset(cueWidth, 0),
        Offset(cueWidth, summaryY),
        marginPaint,
      );

      // Horizontal Summary Divider
      canvas.drawLine(
        Offset(0, summaryY),
        Offset(size.width, summaryY),
        marginPaint,
      );

      // Ruling Lines in Note Zone
      for (double y = lineHeight; y < summaryY; y += lineHeight) {
        canvas.drawLine(Offset(cueWidth, y), Offset(size.width, y), linePaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PaperBackgroundPainter oldDelegate) {
    return oldDelegate.template != template ||
        oldDelegate.tone != tone ||
        oldDelegate.isDark != isDark;
  }
}

// ============================================================
// PAINTER 2: HANDWRITTEN STROKES & HIGHLIGHTER
// ============================================================
class _CanvasStrokesPainter extends CustomPainter {
  final List<CanvasStroke> strokes;
  final List<Offset> currentPoints;
  final Color activeColor;
  final double activeWidth;

  _CanvasStrokesPainter({
    required this.strokes,
    required this.currentPoints,
    required this.activeColor,
    required this.activeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      _drawSmoothStroke(
        canvas,
        stroke.points,
        stroke.color,
        stroke.strokeWidth,
        stroke.isHighlighter,
      );
    }

    if (currentPoints.isNotEmpty) {
      _drawSmoothStroke(
        canvas,
        currentPoints,
        activeColor,
        activeWidth,
        activeColor.a < 0.8,
      );
    }
  }

  void _drawSmoothStroke(
    Canvas canvas,
    List<Offset> points,
    Color color,
    double width,
    bool isHighlighter,
  ) {
    if (points.isEmpty) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = isHighlighter ? StrokeCap.square : StrokeCap.round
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
  bool shouldRepaint(covariant _CanvasStrokesPainter oldDelegate) => true;
}
