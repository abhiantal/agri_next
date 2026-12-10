// ============================================================
// FILE: lib/media_utility/media_studio/screens/media_studio_screen.dart
// PURPOSE: Full-Featured Media Editing Studio (Video, Photo, Voice, Music)
// ============================================================

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:uuid/uuid.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:video_trimmer/video_trimmer.dart';

import '../../media_asset_model.dart';
import '../../media_display.dart';
import '../../media_picker.dart';
import '../../universal_media_service.dart';
import '../../color_filters.dart';
import '../../image_rotation_fixer.dart';
import '../models/studio_media_model.dart';
import '../widgets/studio_video_lab.dart';
import '../widgets/studio_audio_lab.dart';
import '../widgets/studio_visual_fx_lab.dart';
import '../../../../widgets/app_snackbar.dart';

class MediaStudioScreen extends StatefulWidget {
  final List<MediaAssetModel> initialAssets;
  final StudioAudioTrack? initialAudioTrack;
  final File? initialVoiceoverFile;

  const MediaStudioScreen({
    super.key,
    required this.initialAssets,
    this.initialAudioTrack,
    this.initialVoiceoverFile,
  });

  /// Static helper to launch the studio from any screen with either
  /// `List<EnhancedMediaFile>` or `List<MediaAssetModel>`.
  static Future<MediaStudioResult?> open(
    BuildContext context, {
    List<EnhancedMediaFile>? enhancedFiles,
    List<MediaAssetModel>? assetModels,
    StudioAudioTrack? initialAudioTrack,
    File? initialVoiceoverFile,
  }) async {
    List<MediaAssetModel> assets = [];

    if (assetModels != null && assetModels.isNotEmpty) {
      assets = List.from(assetModels);
    } else if (enhancedFiles != null && enhancedFiles.isNotEmpty) {
      for (final f in enhancedFiles) {
        if (f.isLocal || f.url.startsWith('/') || f.url.startsWith('file://')) {
          final filePath = f.url.startsWith('file://')
              ? Uri.parse(f.url).toFilePath()
              : f.url;
          final file = File(filePath);
          if (file.existsSync()) {
            final isVideo =
                f.type == MediaFileType.video ||
                [
                  '.mp4',
                  '.mov',
                  '.avi',
                  '.mkv',
                ].any((ext) => filePath.toLowerCase().endsWith(ext));
            assets.add(
              MediaAssetModel(
                id: f.id.isNotEmpty ? f.id : const Uuid().v4(),
                file: file,
                type: isVideo ? MediaType.video : MediaType.image,
              ),
            );
          }
        }
      }
    }

    return Navigator.push<MediaStudioResult>(
      context,
      MaterialPageRoute(
        builder: (_) => MediaStudioScreen(
          initialAssets: assets,
          initialAudioTrack: initialAudioTrack,
          initialVoiceoverFile: initialVoiceoverFile,
        ),
      ),
    );
  }

  @override
  State<MediaStudioScreen> createState() => _MediaStudioScreenState();
}

class _MediaStudioScreenState extends State<MediaStudioScreen>
    with SingleTickerProviderStateMixin {
  late List<MediaAssetModel> _assets;
  int _activeIndex = 0;

  // Video State
  VideoPlayerController? _videoController;
  bool _isVideoInitialized = false;
  double _playbackSpeed = 1.0;
  RangeValues _trimRange = const RangeValues(0.0, 1.0);
  double _totalVideoDuration = 0.0;
  double? _targetAspectRatio;
  bool _isVideoMuted = false;
  double _videoVolume = 1.0;

  // Audio & Voiceover State
  StudioAudioTrack? _attachedAudio;
  File? _voiceoverFile;
  double _voiceoverVolume = 1.0;
  double _musicVolume = 0.8;

  // Visual FX State
  String? _activeFilterName;
  ColorFilter? _activeColorFilter;
  double _brightness = 0.0;
  double _contrast = 0.0;
  double _saturation = 0.0;

  // Tab controller (Video, Audio, Visual FX)
  late TabController _tabController;

  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _assets = List.from(widget.initialAssets);
    _attachedAudio = widget.initialAudioTrack;
    _voiceoverFile = widget.initialVoiceoverFile;

    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });

    if (_assets.isNotEmpty) {
      _loadAssetVisuals(0);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initActiveAsset();
    });
  }

  void _persistCurrentAssetVisuals() {
    if (_activeIndex >= 0 && _activeIndex < _assets.length) {
      final current = _assets[_activeIndex];
      current.filterName = _activeFilterName;
      current.appliedFilter = _activeColorFilter;
      current.brightness = _brightness;
      current.contrast = _contrast;
      current.saturation = _saturation;
      if (current.type == MediaType.video && _totalVideoDuration > 0) {
        current.videoTrimStart = Duration(
          milliseconds: (_trimRange.start * 1000).toInt(),
        );
        current.videoTrimEnd = Duration(
          milliseconds: (_trimRange.end * 1000).toInt(),
        );
      }
    }
  }

  void _loadAssetVisuals(int index) {
    if (index >= 0 && index < _assets.length) {
      final asset = _assets[index];
      _activeFilterName = asset.filterName;
      _activeColorFilter = asset.appliedFilter;
      _brightness = asset.brightness;
      _contrast = asset.contrast;
      _saturation = asset.saturation;
    }
  }

  @override
  void dispose() {
    _videoController?.removeListener(_videoPositionListener);
    _videoController?.dispose();
    _tabController.dispose();
    super.dispose();
  }

  void _videoPositionListener() {
    if (!mounted ||
        _videoController == null ||
        !_videoController!.value.isInitialized) {
      return;
    }
    final posSeconds = _videoController!.value.position.inMilliseconds / 1000.0;
    if (_videoController!.value.isPlaying && posSeconds >= _trimRange.end) {
      _videoController!.seekTo(
        Duration(milliseconds: (_trimRange.start * 1000).toInt()),
      );
    }
  }

  Future<void> _initActiveAsset() async {
    if (_assets.isEmpty) return;
    final active = _assets[_activeIndex];

    if (active.type == MediaType.video) {
      _videoController?.removeListener(_videoPositionListener);
      await _videoController?.dispose();
      final controller = VideoPlayerController.file(
        active.editedFile ?? active.file,
      );
      try {
        await controller.initialize();
        final durSeconds = controller.value.duration.inMilliseconds / 1000.0;

        if (mounted) {
          final startSec = active.videoTrimStart != null
              ? active.videoTrimStart!.inMilliseconds / 1000.0
              : 0.0;
          final endSec = active.videoTrimEnd != null
              ? active.videoTrimEnd!.inMilliseconds / 1000.0
              : durSeconds;

          setState(() {
            _videoController = controller;
            _isVideoInitialized = true;
            _totalVideoDuration = durSeconds;
            _trimRange = RangeValues(
              startSec,
              endSec > 0 ? endSec : (durSeconds > 0 ? durSeconds : 1.0),
            );
          });
          controller.addListener(_videoPositionListener);
          controller.play();
        } else {
          await controller.dispose();
        }
      } catch (e) {
        await controller.dispose();
      }
    } else {
      _videoController?.removeListener(_videoPositionListener);
      await _videoController?.dispose();
      if (mounted) {
        setState(() {
          _videoController = null;
          _isVideoInitialized = false;
        });
      }
    }
  }

  Future<void> _addMoreMedia() async {
    HapticFeedback.mediumImpact();
    final pickedFiles = await EnhancedMediaPicker.pickMultipleMedia(
      context,
      config: const MediaPickerConfig(
        bucket: MediaBucket.socialMedia,
        allowCamera: true,
        allowGallery: true,
        allowImage: true,
        allowVideo: true,
        allowAudio: false,
        allowDocument: false,
        autoCompress: true,
        imageQuality: 85,
      ),
      maxFiles: 10 - _assets.length,
    );

    if (pickedFiles.isNotEmpty && mounted) {
      final prevCount = _assets.length;
      setState(() {
        for (final x in pickedFiles) {
          final isVideo = [
            '.mp4',
            '.mov',
            '.avi',
            '.mkv',
          ].any((ext) => x.path.toLowerCase().endsWith(ext));
          _assets.add(
            MediaAssetModel(
              id: const Uuid().v4(),
              file: File(x.path),
              type: isVideo ? MediaType.video : MediaType.image,
            ),
          );
        }
      });

      if (prevCount == 0 && _assets.isNotEmpty) {
        _activeIndex = 0;
        _loadAssetVisuals(0);
        _initActiveAsset();
      }
    }
  }

  void _removeAsset(int index) {
    HapticFeedback.mediumImpact();
    if (_assets.length <= 1) {
      AppSnackbar.warning(
        'Cannot Remove',
        description: 'Studio requires at least one media asset.',
      );
      return;
    }

    setState(() {
      _assets.removeAt(index);
      if (_activeIndex >= _assets.length) {
        _activeIndex = _assets.length - 1;
      }
      _loadAssetVisuals(_activeIndex);
    });
    _initActiveAsset();
  }

  void _selectActiveAsset(int index) {
    if (_activeIndex == index) return;
    HapticFeedback.selectionClick();
    _persistCurrentAssetVisuals();
    setState(() {
      _activeIndex = index;
      _loadAssetVisuals(index);
    });
    _initActiveAsset();
  }

  Future<File> _bakeImage(
    MediaAssetModel asset, {
    double? targetAspectRatio,
  }) async {
    final rawSourceFile = asset.editedFile ?? asset.file;
    final List<double>? matrix = ColorFilters.composeMatrix(
      filterName: asset.filterName,
      brightness: asset.brightness,
      contrast: asset.contrast,
      saturation: asset.saturation,
    );

    final outFile = await ImageRotationFixer.bakeFilteredImageFile(
      rawSourceFile,
      matrix: matrix,
      fallbackFilter: asset.appliedFilter,
      filterName: asset.filterName,
      targetAspectRatio: targetAspectRatio,
      maxDimension: 1440,
      quality: 86,
      filePrefix: 'studio_baked',
    );
    if (outFile != null) {
      asset.filterName = null;
      asset.appliedFilter = null;
      asset.brightness = 0.0;
      asset.contrast = 0.0;
      asset.saturation = 0.0;
      return outFile;
    }
    return rawSourceFile;
  }

  Future<File?> _trimVideoFile(
    File videoFile,
    double startSec,
    double endSec,
  ) async {
    try {
      final completer = Completer<File?>();
      final trimmer = Trimmer();
      await trimmer.loadVideo(videoFile: videoFile);
      await trimmer.saveTrimmedVideo(
        startValue: startSec * 1000,
        endValue: endSec * 1000,
        onSave: (String? outputPath) {
          if (outputPath != null && File(outputPath).existsSync()) {
            completer.complete(File(outputPath));
          } else {
            completer.complete(null);
          }
        },
      );
      return await completer.future.timeout(
        const Duration(seconds: 25),
        onTimeout: () => null,
      );
    } catch (e) {
      return null;
    }
  }

  Future<void> _exportAndApply() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      // 1. Persist currently displayed visuals into the active asset model
      _persistCurrentAssetVisuals();

      // 2. Process image assets in parallel for lightning-fast export
      final imageBakeFutures = <Future<void>>[];
      for (int i = 0; i < _assets.length; i++) {
        final a = _assets[i];

        if (a.type == MediaType.image) {
          final hasFiltersOrTones =
              !ColorFilters.isIdentityOrNoFilter(a.filterName) ||
              a.appliedFilter != null ||
              a.brightness != 0 ||
              a.contrast != 0 ||
              a.saturation != 0;
          final hasCrop = _targetAspectRatio != null;

          if (hasFiltersOrTones || hasCrop) {
            imageBakeFutures.add(
              _bakeImage(a, targetAspectRatio: _targetAspectRatio).then((
                baked,
              ) {
                a.editedFile = baked;
              }),
            );
          }
        } else if (a.type == MediaType.video) {
          final isTrimmed =
              _totalVideoDuration > 0 &&
              (_trimRange.start > 0.05 ||
                  _trimRange.end < _totalVideoDuration - 0.05);

          if (isTrimmed && i == _activeIndex) {
            final trimmed = await _trimVideoFile(
              a.editedFile ?? a.file,
              _trimRange.start,
              _trimRange.end,
            );
            if (trimmed != null) {
              a.editedFile = trimmed;
              a.videoTrimStart = Duration(
                milliseconds: (_trimRange.start * 1000).toInt(),
              );
              a.videoTrimEnd = Duration(
                milliseconds: (_trimRange.end * 1000).toInt(),
              );
            }
          }
        }
      }
      if (imageBakeFutures.isNotEmpty) {
        await Future.wait(imageBakeFutures);
      }

      // 3. Convert assets to EnhancedMediaFiles
      final enhancedFiles = _assets.map((a) {
        final finalFile = a.editedFile ?? a.file;
        return EnhancedMediaFile.fromFile(
          file: finalFile,
          type: a.type == MediaType.video
              ? MediaFileType.video
              : MediaFileType.image,
        );
      }).toList();

      final result = MediaStudioResult(
        assets: _assets,
        mediaFiles: enhancedFiles,
        audioTrack: _attachedAudio,
        voiceoverFile: _voiceoverFile,
      );

      if (mounted) {
        AppSnackbar.success(
          'Media Refined in Studio!',
          description: '${_assets.length} Assets ready for post/repost',
        );
        Navigator.pop(context, result);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          'Export Failed',
          description: 'Could not process media: $e',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor:
              theme.appBarTheme.backgroundColor ??
              (isDark
                  ? theme.colorScheme.surface
                  : theme.scaffoldBackgroundColor),
          foregroundColor: colorScheme.onSurface,
          surfaceTintColor: colorScheme.primary,
          elevation: 0,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1.0),
            child: Container(
              color: colorScheme.outline.withValues(alpha: 0.1),
              height: 1.0,
            ),
          ),
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: colorScheme.onSurface),
            tooltip: 'Back',
            onPressed: () {
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
          ),
          titleSpacing: 0,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colorScheme.primary, const Color(0xFF00F2FE)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  size: 15,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Media Studio',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    _assets.isNotEmpty &&
                            _assets[_activeIndex].type == MediaType.video
                        ? 'Frame-by-Frame Video Suite'
                        : 'Visual Creative Studio',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [colorScheme.primary, const Color(0xFF00F2FE)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _isExporting ? null : _exportAndApply,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_isExporting)
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          else ...[
                            const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                          ],
                          Text(
                            _isExporting ? 'Applying...' : 'Apply',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: Colors.white,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: Stack(
          children: [
            Column(
              children: [
                // ── 1. Main Stage / Preview Viewport ──
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.outline.withValues(alpha: 0.2),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.35 : 0.08,
                          ),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      alignment: Alignment.center,
                      fit: StackFit.expand,
                      children: [
                        // Visual Stage Content
                        if (_assets.isNotEmpty) _buildStagePreview(),

                        // Audio Track / Voiceover Indicator Banner
                        if (_attachedAudio != null || _voiceoverFile != null)
                          Positioned(
                            top: 10,
                            left: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.75),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(
                                    0xFF00F2FE,
                                  ).withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 12,
                                    color: Color(0xFF00F2FE),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _attachedAudio != null
                                        ? _attachedAudio!.title
                                        : 'Voiceover Attached',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Top-Right Badges: Filter and Frame Aspect Ratio
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!ColorFilters.isIdentityOrNoFilter(
                                _activeFilterName,
                              ))
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF00F2FE,
                                    ).withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFF00F2FE),
                                      width: 1,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.auto_fix_high_rounded,
                                        size: 11,
                                        color: Color(0xFF00F2FE),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        _activeFilterName!,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF00F2FE),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: Colors.white24),
                                ),
                                child: Text(
                                  _targetAspectRatio == null
                                      ? 'FIT'
                                      : (_targetAspectRatio == 1.0
                                            ? '1:1'
                                            : (_targetAspectRatio == 4 / 5
                                                  ? '4:5'
                                                  : (_targetAspectRatio ==
                                                            9 / 16
                                                        ? '9:16'
                                                        : (_targetAspectRatio ==
                                                                  16 / 9
                                                              ? '16:9'
                                                              : 'FRAME')))),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Bottom-Right: Asset Count Badge
                        if (_assets.length > 1)
                          Positioned(
                            bottom: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Text(
                                '${_activeIndex + 1} / ${_assets.length}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // ── 2. Filmstrip Asset Selector ──
                Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _assets.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final asset = _assets[index];
                            final isSelected = index == _activeIndex;

                            return GestureDetector(
                              onTap: () => _selectActiveAsset(index),
                              child: Stack(
                                children: [
                                  Container(
                                    width: 54,
                                    height: 54,
                                    decoration: BoxDecoration(
                                      color: colorScheme.surfaceContainer,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isSelected
                                            ? colorScheme.primary
                                            : colorScheme.outline.withValues(
                                                alpha: 0.15,
                                              ),
                                        width: isSelected ? 2.5 : 1,
                                      ),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: asset.type == MediaType.video
                                        ? Container(
                                            color: colorScheme
                                                .surfaceContainerHighest,
                                            child: Icon(
                                              Icons.videocam_rounded,
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              size: 22,
                                            ),
                                          )
                                        : (asset.appliedFilter != null
                                              ? ColorFiltered(
                                                  colorFilter:
                                                      asset.appliedFilter!,
                                                  child: Image.file(
                                                    asset.editedFile ??
                                                        asset.file,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, _, _) => Icon(
                                                      Icons
                                                          .broken_image_rounded,
                                                      color: colorScheme
                                                          .onSurfaceVariant,
                                                      size: 20,
                                                    ),
                                                  ),
                                                )
                                              : Image.file(
                                                  asset.editedFile ??
                                                      asset.file,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, _, _) => Icon(
                                                    Icons.broken_image_rounded,
                                                    color: colorScheme
                                                        .onSurfaceVariant,
                                                    size: 20,
                                                  ),
                                                )),
                                  ),
                                  if (_assets.length > 1)
                                    Positioned(
                                      top: 2,
                                      right: 2,
                                      child: GestureDetector(
                                        onTap: () => _removeAsset(index),
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: colorScheme.surface
                                                .withValues(alpha: 0.9),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.close,
                                            size: 10,
                                            color: colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Add Media Button
                      GestureDetector(
                        onTap: _addMoreMedia,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainer,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: colorScheme.primary.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Icon(
                            Icons.add_photo_alternate_rounded,
                            color: colorScheme.primary,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── 3. Tab Bar (Video Lab, Audio Lab, Visual FX) ──
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  height: 46,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colorScheme.outline.withValues(alpha: 0.12),
                    ),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: colorScheme.primary,
                      boxShadow: [
                        BoxShadow(
                          color: colorScheme.primary.withValues(
                            alpha: isDark ? 0.35 : 0.18,
                          ),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    labelColor: colorScheme.onPrimary,
                    unselectedLabelColor: colorScheme.onSurfaceVariant,
                    labelStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      letterSpacing: 0.15,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                    ),
                    tabs: const [
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.movie_creation_rounded, size: 16),
                            SizedBox(width: 6),
                            Text('Video'),
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.graphic_eq_rounded, size: 16),
                            SizedBox(width: 6),
                            Text('Audio'),
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.auto_fix_high_rounded, size: 16),
                            SizedBox(width: 6),
                            Text('Visual FX'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── 4. Tab Content Decks ──
                Expanded(
                  flex: 6,
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      // Tab 1: Video Lab
                      StudioVideoLab(
                        controller: _videoController,
                        videoFile:
                            _assets.isNotEmpty &&
                                _assets[_activeIndex].type == MediaType.video
                            ? (_assets[_activeIndex].editedFile ??
                                  _assets[_activeIndex].file)
                            : null,
                        playbackSpeed: _playbackSpeed,
                        onSpeedChanged: (s) {
                          setState(() => _playbackSpeed = s);
                          _videoController?.setPlaybackSpeed(s);
                        },
                        trimRange: _trimRange,
                        totalDurationSeconds: _totalVideoDuration,
                        onTrimChanged: (range) {
                          setState(() => _trimRange = range);
                        },
                        selectedAspectRatio: _targetAspectRatio,
                        onAspectRatioChanged: (r) {
                          setState(() => _targetAspectRatio = r);
                        },
                        isMuted: _isVideoMuted,
                        onMuteToggled: (muted) {
                          setState(() => _isVideoMuted = muted);
                          _videoController?.setVolume(
                            muted ? 0.0 : _videoVolume,
                          );
                        },
                        videoVolume: _videoVolume,
                        onVolumeChanged: (v) {
                          setState(() => _videoVolume = v);
                          if (!_isVideoMuted) _videoController?.setVolume(v);
                        },
                        onCaptureFrame: (still) {
                          HapticFeedback.heavyImpact();
                          setState(() {
                            _assets.insert(
                              _activeIndex + 1,
                              MediaAssetModel(
                                  id: const Uuid().v4(),
                                  file: still,
                                  type: MediaType.image,
                                  filterName: _activeFilterName,
                                  appliedFilter: _activeColorFilter,
                                )
                                ..brightness = _brightness
                                ..contrast = _contrast
                                ..saturation = _saturation,
                            );
                          });
                        },
                        onSeekToMs: (_) => setState(() {}),
                      ),

                      // Tab 2: Voice & Audio Studio
                      StudioAudioLab(
                        attachedAudio: _attachedAudio,
                        onAudioChanged: (audio) {
                          setState(() => _attachedAudio = audio);
                        },
                        voiceoverFile: _voiceoverFile,
                        onVoiceoverChanged: (vf) {
                          setState(() => _voiceoverFile = vf);
                        },
                        voiceoverVolume: _voiceoverVolume,
                        onVoiceoverVolumeChanged: (v) {
                          setState(() => _voiceoverVolume = v);
                        },
                        musicVolume: _musicVolume,
                        onMusicVolumeChanged: (v) {
                          setState(() => _musicVolume = v);
                        },
                      ),

                      // Tab 3: Visual FX & Deep Editor Launcher
                      StudioVisualFxLab(
                        assets: _assets,
                        activeIndex: _activeIndex,
                        activeFilterName: _activeFilterName,
                        onFilterChanged: (name, filter) {
                          setState(() {
                            _activeFilterName = name;
                            _activeColorFilter = filter;
                            if (_activeIndex < _assets.length) {
                              _assets[_activeIndex].filterName = name;
                              _assets[_activeIndex].appliedFilter = filter;
                            }
                          });
                        },
                        brightness: _brightness,
                        onBrightnessChanged: (b) {
                          setState(() {
                            _brightness = b;
                            if (_activeIndex < _assets.length) {
                              _assets[_activeIndex].brightness = b;
                            }
                          });
                        },
                        contrast: _contrast,
                        onContrastChanged: (c) {
                          setState(() {
                            _contrast = c;
                            if (_activeIndex < _assets.length) {
                              _assets[_activeIndex].contrast = c;
                            }
                          });
                        },
                        saturation: _saturation,
                        onSaturationChanged: (s) {
                          setState(() {
                            _saturation = s;
                            if (_activeIndex < _assets.length) {
                              _assets[_activeIndex].saturation = s;
                            }
                          });
                        },
                        onAssetsUpdated: (updatedList) {
                          setState(() {
                            _assets = updatedList;
                            _loadAssetVisuals(_activeIndex);
                          });
                          _initActiveAsset();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_isExporting)
              Container(
                color: Colors.black.withValues(alpha: 0.7),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: Color(0xFF00F2FE)),
                      const SizedBox(height: 16),
                      Text(
                        'Baking & Refining Media...',
                        style: GoogleFonts.inter(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _applyStageColorFilter(Widget child) {
    final composed = ColorFilters.composeMatrix(
      filterName: _activeFilterName,
      brightness: _brightness,
      contrast: _contrast,
      saturation: _saturation,
    );
    if (composed != null) {
      return ColorFiltered(
        colorFilter: ColorFilter.matrix(composed),
        child: child,
      );
    }
    if (_activeColorFilter != null) {
      return ColorFiltered(colorFilter: _activeColorFilter!, child: child);
    }
    return child;
  }

  Widget _buildStagePreview() {
    final active = _assets[_activeIndex];

    if (active.type == MediaType.video &&
        _isVideoInitialized &&
        _videoController != null) {
      final Widget videoSurface = _applyStageColorFilter(
        AspectRatio(
          aspectRatio:
              _targetAspectRatio ?? _videoController!.value.aspectRatio,
          child: VideoPlayer(_videoController!),
        ),
      );

      return GestureDetector(
        onTap: () {
          setState(() {
            _videoController!.value.isPlaying
                ? _videoController!.pause()
                : _videoController!.play();
          });
        },
        onHorizontalDragUpdate: (details) {
          if (!_videoController!.value.isInitialized) return;
          final totalMs = _videoController!.value.duration.inMilliseconds;
          if (totalMs <= 0) return;
          final currentMs = _videoController!.value.position.inMilliseconds;
          final targetMs = (currentMs + (details.primaryDelta ?? 0) * 25)
              .toInt()
              .clamp(0, totalMs);
          _videoController!.seekTo(Duration(milliseconds: targetMs));
        },
        child: Stack(
          alignment: Alignment.center,
          children: [
            videoSurface,
            if (!_videoController!.value.isPlaying)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24, width: 1.5),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 38,
                ),
              ),

            // Live Timecode & Frame HUD Overlay Badge on Stage (isolated rebuilds)
            Positioned(
              bottom: 12,
              left: 12,
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: _videoController!,
                builder: (context, val, _) {
                  final currentPosSec = val.position.inMilliseconds / 1000.0;
                  final currentFrame = (currentPosSec * 30).floor();
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.75),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFF00F2FE).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: val.isPlaying
                                ? const Color(0xFF00F2FE)
                                : Colors.orangeAccent,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${(currentPosSec ~/ 60).toString().padLeft(2, "0")}:${(currentPosSec.toInt() % 60).toString().padLeft(2, "0")}.${((currentPosSec * 100).toInt() % 100).toString().padLeft(2, "0")}',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'FR $currentFrame',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF00F2FE),
                          ),
                        ),
                        if (_playbackSpeed != 1.0) ...[
                          const SizedBox(width: 4),
                          Text(
                            '(${_playbackSpeed}x)',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.amberAccent,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }

    final Widget visualWidget = _applyStageColorFilter(
      Image.file(
        active.editedFile ?? active.file,
        fit: BoxFit.contain,
        cacheWidth: 1920,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const Center(
          child: Icon(
            Icons.broken_image_rounded,
            color: Colors.white54,
            size: 48,
          ),
        ),
      ),
    );

    if (_targetAspectRatio != null) {
      return Center(
        child: AspectRatio(
          aspectRatio: _targetAspectRatio!,
          child: visualWidget,
        ),
      );
    }

    return Center(child: visualWidget);
  }
}
