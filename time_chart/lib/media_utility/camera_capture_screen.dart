// ============================================================
// FILE: lib/media_utility/camera_capture_screen.dart
// ✅ FIXED: Filter circles now use static gradients to prevent extreme GPU lag
// ✅ FIXED: Buttons with spring animations + haptic + glow effects
// ✅ All original features preserved
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:camera/camera.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:photo_manager/photo_manager.dart';
import 'package:permission_handler/permission_handler.dart';
import 'gallery_picker_screen.dart';
import 'image_rotation_fixer.dart';
import 'media_asset_model.dart';
import '../widgets/logger.dart';
import '../widgets/app_snackbar.dart';
import 'color_filters.dart';

class CameraCaptureResult {
  final List<XFile> files;
  final ColorFilter? filter;
  final String? filterName;

  CameraCaptureResult({required this.files, this.filter, this.filterName});
}

class CameraCaptureScreen extends StatefulWidget {
  final bool allowVideo;

  const CameraCaptureScreen({super.key, this.allowVideo = true});

  @override
  State<CameraCaptureScreen> createState() => _CameraCaptureScreenState();
}

class _CameraCaptureScreenState extends State<CameraCaptureScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  static bool _isIdentityMatrix(List<double>? m) =>
      ColorFilters.isIdentityMatrix(m);

  static List<CameraDescription>? _cachedCameras;

  // Compact isolate fallback used only when GPU Canvas or native JPEG compression is unavailable
  static Future<File> _processPhotoIsolate(Map<String, dynamic> params) async {
    try {
      final String path = params['path'];
      final bool isRearCamera = params['isRearCamera'];
      final List<double>? matrix = params['matrix'];
      final String? filterName = params['filterName'] as String?;
      final String tempDirPath = params['tempDirPath'];

      final fileToUse = File(path);
      final bool hasFilter =
          matrix != null && matrix.length == 20 && !_isIdentityMatrix(matrix);

      if (isRearCamera && !hasFilter) {
        return fileToUse;
      }

      final bytes = await fileToUse.readAsBytes();
      var image = img.decodeImage(bytes);
      if (image == null) return fileToUse;

      image = img.bakeOrientation(image);

      // Cap working resolution to 1440px so pure-Dart fallback stays fast
      const int maxDim = 1440;
      final longest = image.width > image.height ? image.width : image.height;
      if (longest > maxDim) {
        image = image.width >= image.height
            ? img.copyResize(
                image,
                width: maxDim,
                interpolation: img.Interpolation.linear,
              )
            : img.copyResize(
                image,
                height: maxDim,
                interpolation: img.Interpolation.linear,
              );
      }

      if (!isRearCamera) {
        image = img.flipHorizontal(image);
      }

      if (hasFilter) {
        final m0 = matrix[0], m1 = matrix[1], m2 = matrix[2], m4 = matrix[4];
        final m5 = matrix[5], m6 = matrix[6], m7 = matrix[7], m9 = matrix[9];
        final m10 = matrix[10],
            m11 = matrix[11],
            m12 = matrix[12],
            m14 = matrix[14];
        final spec = ColorFilters.getLiveOverlaySpec(filterName);
        final solid = spec?.color;
        final grad = spec?.gradientColors;
        final wDenom = (image.width - 1).clamp(1, image.width);
        final hDenom = (image.height - 1).clamp(1, image.height);
        final bx = ((spec?.begin?.x ?? -1.0) + 1.0) * 0.5;
        final by = ((spec?.begin?.y ?? -1.0) + 1.0) * 0.5;
        final ex = ((spec?.end?.x ?? 1.0) + 1.0) * 0.5;
        final ey = ((spec?.end?.y ?? 1.0) + 1.0) * 0.5;
        final dx = ex - bx;
        final dy = ey - by;
        final lenSq = dx * dx + dy * dy;

        for (final pixel in image) {
          double r = (pixel.r * m0 + pixel.g * m1 + pixel.b * m2 + m4).clamp(
            0.0,
            255.0,
          );
          double g = (pixel.r * m5 + pixel.g * m6 + pixel.b * m7 + m9).clamp(
            0.0,
            255.0,
          );
          double b = (pixel.r * m10 + pixel.g * m11 + pixel.b * m12 + m14)
              .clamp(0.0, 255.0);

          if (solid != null) {
            final a = solid.a;
            final invA = 1.0 - a;
            r = (solid.r * 255.0 * a + r * invA).clamp(0.0, 255.0);
            g = (solid.g * 255.0 * a + g * invA).clamp(0.0, 255.0);
            b = (solid.b * 255.0 * a + b * invA).clamp(0.0, 255.0);
          } else if (grad != null && grad.length >= 2 && lenSq > 0) {
            final nx = pixel.x / wDenom;
            final ny = pixel.y / hDenom;
            final t = (((nx - bx) * dx + (ny - by) * dy) / lenSq).clamp(
              0.0,
              1.0,
            );
            final oc = Color.lerp(grad.first, grad.last, t)!;
            final a = oc.a;
            final invA = 1.0 - a;
            r = (oc.r * 255.0 * a + r * invA).clamp(0.0, 255.0);
            g = (oc.g * 255.0 * a + g * invA).clamp(0.0, 255.0);
            b = (oc.b * 255.0 * a + b * invA).clamp(0.0, 255.0);
          }

          pixel.r = r.round();
          pixel.g = g.round();
          pixel.b = b.round();
        }
      }

      final outputBytes = img.encodeJpg(image, quality: 85);
      final outputPath =
          '$tempDirPath/captured_${DateTime.now().microsecondsSinceEpoch}.jpg';
      final outputFile = File(outputPath);
      await outputFile.writeAsBytes(outputBytes);
      return outputFile;
    } catch (e) {
      return File(params['path']);
    }
  }

  CameraController? _controller;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _hasPermissionError = false;
  String? _permissionErrorMessage;
  bool _isRecording = false;
  bool _isRecordingPending = false;
  bool _isRearCamera = true;
  bool _isCapturing = false;
  FlashMode _flashMode = FlashMode.off;
  double _currentZoom = 1.0;
  double _baseZoom = 1.0;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  final ValueNotifier<double> _zoomNotifier = ValueNotifier<double>(1.0);

  final List<XFile> _recordedClips = [];
  Duration _totalRecordingDuration = Duration.zero;
  Timer? _recordingTimer;

  // -- Animation controllers --
  late AnimationController _shutterAnimController;
  late AnimationController _recordPulseController;
  late AnimationController _captureButtonController;
  late AnimationController _switchButtonController;
  late AnimationController _galleryButtonController;
  late AnimationController _flashButtonController;
  late AnimationController _closeButtonController;
  late AnimationController _filterSwitchController;

  late Animation<double> _recordPulseAnimation;
  late Animation<double> _buttonScaleAnimation;
  late Animation<double> _switchScaleAnimation;
  late Animation<double> _galleryScaleAnimation;
  late Animation<double> _flashScaleAnimation;
  late Animation<double> _closeScaleAnimation;

  late List<Map<String, dynamic>> _filters;
  int _selectedFilterIndex = 0;

  Uint8List? _latestMediaThumbnailBytes;

  // ✅ Scroll controller to snap filter to center
  final ScrollController _filterScrollController = ScrollController();
  bool _isInitializingCamera = false;
  bool _isSwitchingCamera = false;
  bool _zoomUpdateInFlight = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _filters = ColorFilters.getAllFilters();
    _initAnimations();
    _initializeCamera();
  }

  Future<void> _loadLatestMediaThumbnail() async {
    try {
      final PermissionState ps = await PhotoManager.requestPermissionExtend();
      if (!ps.isAuth && !ps.hasAccess) return;

      final List<AssetPathEntity> albums = await PhotoManager.getAssetPathList(
        type: RequestType.image,
        onlyAll: true,
      );
      if (albums.isNotEmpty) {
        final List<AssetEntity> media = await albums.first.getAssetListPaged(
          page: 0,
          size: 1,
        );
        if (media.isNotEmpty) {
          final Uint8List? thumb = await media.first.thumbnailDataWithSize(
            const ThumbnailSize(140, 140),
            quality: 70,
          );
          if (thumb != null && mounted) {
            setState(() => _latestMediaThumbnailBytes = thumb);
          }
        }
      }
    } catch (e) {
      logW('Could not fetch latest media thumbnail: $e');
    }
  }

  void _initAnimations() {
    _shutterAnimController = AnimationController(
      duration: const Duration(milliseconds: 120),
      vsync: this,
    );

    // Only pulsate during actual recording, not idle
    _recordPulseController = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );

    _recordPulseAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _recordPulseController, curve: Curves.easeInOut),
    );

    // -- Shutter button spring --
    _captureButtonController = AnimationController(
      duration: const Duration(milliseconds: 120),
      vsync: this,
    );
    _buttonScaleAnimation = Tween<double>(begin: 1.0, end: 0.88).animate(
      CurvedAnimation(parent: _captureButtonController, curve: Curves.easeOut),
    );

    // -- Switch camera spring --
    _switchButtonController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _switchScaleAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _switchButtonController,
        curve: Curves.easeInBack,
      ),
    );

    // -- Gallery button spring --
    _galleryButtonController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _galleryScaleAnimation = Tween<double>(begin: 1.0, end: 0.88).animate(
      CurvedAnimation(parent: _galleryButtonController, curve: Curves.easeOut),
    );

    // -- Flash button spring --
    _flashButtonController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _flashScaleAnimation = Tween<double>(begin: 1.0, end: 0.80).animate(
      CurvedAnimation(parent: _flashButtonController, curve: Curves.easeOut),
    );

    // -- Close button spring --
    _closeButtonController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _closeScaleAnimation = Tween<double>(begin: 1.0, end: 0.80).animate(
      CurvedAnimation(parent: _closeButtonController, curve: Curves.easeOut),
    );

    // -- Filter strip slide in --
    _filterSwitchController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _filterSwitchController.forward();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _controller?.dispose();
      _controller = null;
    } else if (state == AppLifecycleState.resumed) {
      if (!_isInitializingCamera && mounted) {
        if (_controller == null || !_controller!.value.isInitialized) {
          _initializeCamera();
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _recordingTimer?.cancel();
    _filterToastTimer?.cancel();
    _shutterAnimController.dispose();
    _recordPulseController.dispose();
    _captureButtonController.dispose();
    _switchButtonController.dispose();
    _galleryButtonController.dispose();
    _flashButtonController.dispose();
    _closeButtonController.dispose();
    _filterSwitchController.dispose();
    _filterScrollController.dispose();
    _zoomNotifier.dispose();
    super.dispose();
  }

  Future<void> _initializeCamera() async {
    if (_isInitializingCamera) return;
    _isInitializingCamera = true;

    try {
      // 1. Check required permissions in parallel (single roundtrip)
      final statusList = await Future.wait<PermissionStatus>([
        Permission.camera.status,
        if (widget.allowVideo) Permission.microphone.status,
      ]);
      final permissionsToRequest = <Permission>[];
      if (!statusList[0].isGranted) {
        permissionsToRequest.add(Permission.camera);
      }
      if (widget.allowVideo && !statusList[1].isGranted) {
        permissionsToRequest.add(Permission.microphone);
      }

      PermissionStatus finalCameraStatus = statusList[0];
      if (permissionsToRequest.isNotEmpty) {
        final results = await permissionsToRequest.request();
        finalCameraStatus = results[Permission.camera] ?? finalCameraStatus;
      }

      if (!finalCameraStatus.isGranted) {
        if (mounted) {
          setState(() {
            _isCameraInitialized = false;
            _hasPermissionError = true;
            _permissionErrorMessage = finalCameraStatus.isPermanentlyDenied
                ? 'Camera access is permanently disabled. Please enable camera permission in App Settings.'
                : 'Camera permission is required to capture photos and videos.';
          });
        }
        return;
      }

      if (mounted) {
        setState(() {
          _hasPermissionError = false;
          _permissionErrorMessage = null;
        });
      }

      final cameras = _cachedCameras ??= await availableCameras();
      if (cameras.isEmpty) {
        snackbarService.showWarning('No cameras available');
        return;
      }

      _cameras = cameras;
      final camera = cameras.firstWhere(
        (cam) => cam.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      await _controller?.dispose();

      final newController = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: widget.allowVideo,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.jpeg
            : ImageFormatGroup.bgra8888,
      );

      _controller = newController;

      await newController.initialize();
      if (!mounted || _controller != newController) {
        await newController.dispose();
        return;
      }

      final zoomResults = await Future.wait<dynamic>([
        newController.lockCaptureOrientation(DeviceOrientation.portraitUp),
        newController.getMinZoomLevel(),
        newController.getMaxZoomLevel(),
      ]);
      _minZoom = zoomResults[1] as double;
      _maxZoom = zoomResults[2] as double;

      if (mounted) {
        setState(() {
          _isCameraInitialized = true;
          _hasPermissionError = false;
        });
        // Defer thumbnail fetch until camera is securely up and running
        _loadLatestMediaThumbnail();
      }
    } on CameraException catch (e) {
      logE('Camera initialization error: $e');
      if (mounted) {
        if (e.code == 'CameraAccessDenied' ||
            e.code == 'CameraAccessRestricted') {
          setState(() {
            _isCameraInitialized = false;
            _hasPermissionError = true;
            _permissionErrorMessage =
                'Camera permission was denied. Please allow camera access in App Settings.';
          });
        } else {
          snackbarService.showError(
            'Failed to initialize camera: ${e.description ?? e.code}',
          );
        }
      }
    } catch (e) {
      logE('Camera initialization error: $e');
      if (mounted) snackbarService.showError('Failed to initialize camera');
    } finally {
      _isInitializingCamera = false;
    }
  }

  Future<void> _switchCamera() async {
    if (_isSwitchingCamera || _cameras == null || _cameras!.length < 2) return;
    _isSwitchingCamera = true;

    HapticFeedback.lightImpact();

    final targetRear = !_isRearCamera;
    _isRearCamera = targetRear;

    // Spin animation on switch
    _switchButtonController.forward().then((_) {
      if (mounted) _switchButtonController.reverse();
    });

    try {
      setState(() => _isCameraInitialized = false);

      final newCamera = _cameras!.firstWhere(
        (cam) =>
            cam.lensDirection ==
            (targetRear ? CameraLensDirection.back : CameraLensDirection.front),
        orElse: () => _cameras!.first,
      );

      await _controller?.dispose();

      final newController = CameraController(
        newCamera,
        ResolutionPreset.high,
        enableAudio: widget.allowVideo,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.jpeg
            : ImageFormatGroup.bgra8888,
      );

      _controller = newController;

      await newController.initialize();
      if (!mounted || _controller != newController) {
        await newController.dispose();
        return;
      }

      final zoomResults = await Future.wait<dynamic>([
        newController.lockCaptureOrientation(DeviceOrientation.portraitUp),
        newController.getMinZoomLevel(),
        newController.getMaxZoomLevel(),
      ]);
      _minZoom = zoomResults[1] as double;
      _maxZoom = zoomResults[2] as double;
      _currentZoom = 1.0;

      if (mounted) setState(() => _isCameraInitialized = true);
    } catch (e) {
      logE('Camera switch error: $e');
      if (mounted) snackbarService.showError('Failed to switch camera');
    } finally {
      _isSwitchingCamera = false;
    }
  }

  Future<void> _toggleFlash() async {
    if (_controller == null) return;
    HapticFeedback.selectionClick();

    // Button tap animation
    _flashButtonController.forward().then((_) {
      if (mounted) _flashButtonController.reverse();
    });

    try {
      final nextMode = {
        FlashMode.off: FlashMode.always,
        FlashMode.always: FlashMode.torch,
        FlashMode.torch: FlashMode.auto,
        FlashMode.auto: FlashMode.off,
      }[_flashMode]!;

      await _controller!.setFlashMode(nextMode);
      if (mounted) setState(() => _flashMode = nextMode);
    } catch (e) {
      logE('Flash toggle error: $e');
    }
  }

  Future<void> _capturePhoto() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        _isCapturing) {
      return;
    }

    try {
      setState(() => _isCapturing = true);
      HapticFeedback.mediumImpact();
      _shutterAnimController.forward().then((_) {
        if (mounted) _shutterAnimController.reverse();
      });

      final XFile photo = await _controller!.takePicture();
      final processedFile = await _processPhoto(photo);

      if (mounted) {
        Navigator.pop(context, [XFile(processedFile.path)]);
      }
    } catch (e) {
      logE('Photo capture error: $e');
      if (mounted) snackbarService.showError('Failed to capture photo');
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  Future<File> _processPhoto(XFile photo) async {
    try {
      final rawFile = File(photo.path);
      final selectedFilter = _filters[_selectedFilterIndex];
      final matrix = selectedFilter['matrix'] as List<double>?;
      final filterName = selectedFilter['name'] as String?;
      final hasFilter =
          matrix != null && matrix.length == 20 && !_isIdentityMatrix(matrix);

      // 1. Rear camera without filter: zero-cost when already compact, otherwise single native resize/orient
      if (_isRearCamera && !hasFilter) {
        final results = await Future.wait<dynamic>([
          rawFile.length(),
          ImageRotationFixer.needsRotationFix(rawFile),
        ]);
        final rawSize = results[0] as int;
        final needsOrient = results[1] as bool;
        if (!needsOrient && rawSize <= 1800 * 1024) {
          return rawFile;
        }
        return await ImageRotationFixer.fixRotation(
          rawFile,
          maxDimension: 1440,
          quality: 86,
        );
      }

      // 2. Hardware GPU Canvas flip + ColorFilter matrix + overlay in one pass
      final bakedFile = await ImageRotationFixer.bakeFilteredImageFile(
        rawFile,
        matrix: hasFilter ? matrix : null,
        filterName: hasFilter ? filterName : null,
        mirrorHorizontally: !_isRearCamera,
        maxDimension: 1440,
        quality: 85,
        filePrefix: 'captured',
      );
      if (bakedFile != null) {
        return bakedFile;
      }

      // 3. Compact isolate fallback (max 1280px, includes overlay tint)
      final tempDir = await getTemporaryDirectory();
      return await compute(_processPhotoIsolate, <String, dynamic>{
        'path': rawFile.path,
        'isRearCamera': _isRearCamera,
        'matrix': matrix,
        'filterName': filterName,
        'tempDirPath': tempDir.path,
      });
    } catch (e) {
      logE('Error processing photo: $e');
      return File(photo.path);
    }
  }

  Future<void> _startRecording() async {
    if (!widget.allowVideo) {
      AppSnackbar.error('Video recording is not allowed here');
      return;
    }
    if (_controller == null || _isRecording || _isRecordingPending) return;

    try {
      setState(() => _isRecordingPending = true);
      HapticFeedback.heavyImpact();

      await _controller!.startVideoRecording();

      if (!mounted || !_isRecordingPending) {
        try {
          await _controller!.stopVideoRecording();
        } catch (_) {}
        return;
      }

      setState(() {
        _isRecording = true;
        _isRecordingPending = false;
      });
      final disableAnimations =
          context
              .getInheritedWidgetOfExactType<MediaQuery>()
              ?.data
              .disableAnimations ??
          WidgetsBinding
              .instance
              .platformDispatcher
              .accessibilityFeatures
              .disableAnimations;
      if (!disableAnimations) {
        _recordPulseController.repeat(reverse: true);
      }

      _recordingTimer = Timer.periodic(const Duration(milliseconds: 100), (
        timer,
      ) {
        if (mounted) {
          setState(
            () => _totalRecordingDuration += const Duration(milliseconds: 100),
          );
          if (_totalRecordingDuration.inSeconds >= 60) _stopRecording();
        }
      });
    } catch (e) {
      logE('Recording start error: $e');
      _recordPulseController.stop();
      _recordPulseController.reset();
      if (mounted) {
        snackbarService.showError('Failed to start recording');
        setState(() {
          _isRecording = false;
          _isRecordingPending = false;
        });
      }
    }
  }

  Future<void> _stopRecording() async {
    if (_controller == null) return;
    if (_isRecordingPending && !_isRecording) {
      _recordPulseController.stop();
      _recordPulseController.reset();
      if (mounted) setState(() => _isRecordingPending = false);
      return;
    }
    if (!_isRecording) return;

    try {
      HapticFeedback.mediumImpact();
      _recordingTimer?.cancel();
      _recordPulseController.stop();
      _recordPulseController.reset();
      final XFile video = await _controller!.stopVideoRecording();
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _isRecordingPending = false;
        _recordedClips.add(video);
      });
      Navigator.pop(context, _recordedClips);
    } catch (e) {
      logE('Recording stop error: $e');
      _recordPulseController.stop();
      _recordPulseController.reset();
      if (mounted) {
        snackbarService.showError('Failed to stop recording');
        setState(() {
          _isRecording = false;
          _isRecordingPending = false;
        });
      }
    }
  }

  // ============================================================
  // BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: GestureDetector(
          onScaleStart: (_) {
            _baseZoom = _currentZoom;
          },
          onScaleUpdate: (details) {
            if (_controller == null || _zoomUpdateInFlight) return;
            final newZoom = (_baseZoom * details.scale).clamp(
              _minZoom,
              _maxZoom,
            );
            if ((newZoom - _currentZoom).abs() > 0.05) {
              _currentZoom = newZoom;
              _zoomNotifier.value = newZoom;
              _zoomUpdateInFlight = true;
              _controller!.setZoomLevel(newZoom).whenComplete(() {
                _zoomUpdateInFlight = false;
              });
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildCameraPreview(),
              // Shutter flash overlay
              AnimatedBuilder(
                animation: _shutterAnimController,
                builder: (_, _) => IgnorePointer(
                  child: Opacity(
                    opacity: _shutterAnimController.value * 0.5,
                    child: Container(color: Colors.white),
                  ),
                ),
              ),
              _buildTopControls(),
              _buildFilterToast(),
              _buildBottomControls(),
              _buildZoomIndicator(),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // CAMERA PREVIEW — full screen with active filter
  // ============================================================
  Widget _buildCameraPreview() {
    if (_hasPermissionError) {
      return Container(
        color: const Color(0xFF0F1115),
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                  border: Border.all(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                    width: 1.5,
                  ),
                ),
                child: const Icon(
                  Icons.no_photography_rounded,
                  color: Color(0xFFEF4444),
                  size: 34,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Camera Access Required',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _permissionErrorMessage ??
                    'Please grant camera access in app settings to capture photos and videos.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      _initializeCamera();
                    },
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF3B82F6),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    onPressed: () async {
                      HapticFeedback.mediumImpact();
                      await openAppSettings();
                    },
                    icon: const Icon(Icons.settings_rounded, size: 18),
                    label: const Text('Open Settings'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (!_isCameraInitialized || _controller == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FuturisticLoadingIndicator(color: Colors.white),
              SizedBox(height: 16),
              Text(
                'Initializing camera...',
                style: TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }

    // ✅ Keep constant widget tree depth so CameraPreview never remounts/flickers across filters
    final currentFilter =
        _filters[_selectedFilterIndex]['filter'] as ColorFilter?;
    final filterName = _filters[_selectedFilterIndex]['name'] as String;

    final Widget preview = Stack(
      fit: StackFit.expand,
      children: [
        ColorFiltered(
          colorFilter:
              currentFilter ??
              ColorFilter.matrix(ColorFilters.identityMatrix()),
          child: CameraPreview(
            _controller!,
            key: ValueKey('camera_preview_${_controller!.hashCode}'),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: ColorFilters.buildLiveFilterOverlay(filterName),
          ),
        ),
      ],
    );

    return GestureDetector(
      onDoubleTap: _switchCamera,
      onHorizontalDragEnd: (details) {
        if (details.primaryVelocity == null) return;
        if (details.primaryVelocity! < -200) {
          // Swipe Left -> next filter
          if (_selectedFilterIndex < _filters.length - 1) {
            _selectFilter(_selectedFilterIndex + 1);
          }
        } else if (details.primaryVelocity! > 200) {
          // Swipe Right -> previous filter
          if (_selectedFilterIndex > 0) {
            _selectFilter(_selectedFilterIndex - 1);
          }
        }
      },
      child: preview,
    );
  }

  String? _activeFilterToastName;
  Timer? _filterToastTimer;

  void _selectFilter(int index) {
    HapticFeedback.selectionClick();
    final filterName = _filters[index]['name'] as String;
    setState(() {
      _selectedFilterIndex = index;
      _activeFilterToastName = filterName;
    });

    _filterToastTimer?.cancel();
    _filterToastTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _activeFilterToastName = null);
    });

    const itemWidth = 82.0;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final offset = (index * itemWidth) - (screenWidth / 2) + (itemWidth / 2);
    if (_filterScrollController.hasClients) {
      _filterScrollController.animateTo(
        offset.clamp(0.0, _filterScrollController.position.maxScrollExtent),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildFilterToast() {
    if (_activeFilterToastName == null) return const SizedBox.shrink();
    final emoji = ColorFilters.getFilterEmoji(_activeFilterToastName);
    final accent = ColorFilters.getFilterAccentColor(_activeFilterToastName);
    return Positioned(
      top: MediaQuery.of(context).padding.top + 65,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: accent.withValues(alpha: 0.65),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.28),
                blurRadius: 12,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 16)),
              const SizedBox(width: 7),
              Text(
                _activeFilterToastName!,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // TOP CONTROLS — close + flash + switch
  // ============================================================
  Widget _buildTopControls() {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 10,
      left: 16,
      right: 16,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // -- Close --
          _AnimatedControlButton(
            icon: Icons.close_rounded,
            controller: _closeButtonController,
            scaleAnimation: _closeScaleAnimation,
            onTap: () {
              _closeButtonController.forward().then((_) {
                if (mounted) _closeButtonController.reverse();
              });
              HapticFeedback.lightImpact();
              Navigator.pop(context);
            },
          ),
          Row(
            children: [
              // -- Flash --
              _AnimatedControlButton(
                icon: _getFlashIcon(),
                controller: _flashButtonController,
                scaleAnimation: _flashScaleAnimation,
                onTap: _toggleFlash,
                glowColor: _flashMode != FlashMode.off ? Colors.amber : null,
                badgeColor: _flashMode != FlashMode.off ? Colors.amber : null,
              ),
              const SizedBox(width: 12),
              // -- Switch camera (spin animation) --
              AnimatedBuilder(
                animation: _switchScaleAnimation,
                builder: (_, child) => Transform.scale(
                  scale: 1.0 - _switchScaleAnimation.value,
                  child: child,
                ),
                child: _AnimatedControlButton(
                  icon: Icons.flip_camera_ios_rounded,
                  controller: _switchButtonController,
                  scaleAnimation: const AlwaysStoppedAnimation(1.0),
                  onTap: _switchCamera,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  IconData _getFlashIcon() => switch (_flashMode) {
    FlashMode.auto => Icons.flash_auto_rounded,
    FlashMode.always => Icons.flash_on_rounded,
    FlashMode.off => Icons.flash_off_rounded,
    FlashMode.torch => Icons.flashlight_on_rounded,
  };

  // ============================================================
  // BOTTOM CONTROLS
  // ============================================================
  Widget _buildBottomControls() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 20,
          top: 20,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.black.withValues(alpha: 0.75)],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isRecording) _buildRecordingIndicator(),
            if (!_isRecording) ...[
              _buildFilterSelector(),
              const SizedBox(height: 24),
            ],
            _buildMainControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordingIndicator() {
    return AnimatedBuilder(
      animation: _recordPulseAnimation,
      builder: (_, _) => Container(
        margin: const EdgeInsets.only(bottom: 20),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.red.withValues(
                alpha: 0.5 * (_recordPulseAnimation.value - 1.0) / 0.25 + 0.3,
              ),
              blurRadius: 16,
              spreadRadius: 4,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _formatDuration(_totalRecordingDuration),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 16,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // ✅ FILTER SELECTOR — Snapchat-style circular emoji lens carousel
  // ============================================================
  Widget _buildFilterSelector() {
    return SizedBox(
      height: 100,
      child: ListView.builder(
        controller: _filterScrollController,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _filters.length,
        itemBuilder: (context, index) {
          final isSelected = index == _selectedFilterIndex;
          final filter = _filters[index];
          final filterName = filter['name'] as String;
          final emoji = filter['emoji'] as String?;
          final accent = filter['accent'] as Color?;

          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: SnapchatFilterLensCard(
              filterName: filterName,
              emoji: emoji,
              accentColor: accent,
              isSelected: isSelected,
              size: 62,
              onTap: () => _selectFilter(index),
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // MAIN CONTROLS — gallery | shutter | switch
  // ============================================================
  Widget _buildMainControls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: MediaQuery.sizeOf(context).width - 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // -- Gallery button --
              _buildGalleryButton(),

              // -- Shutter button --
              _buildShutterButton(),

              // -- Switch camera button --
              _buildSwitchButton(),
            ],
          ),
        ),
      ),
    );
  }

  // -- Gallery button with spring tap --
  Widget _buildGalleryButton() {
    return GestureDetector(
      onTapDown: (_) => _galleryButtonController.forward(),
      onTapUp: (_) {
        _galleryButtonController.reverse();
        _openGallery();
      },
      onTapCancel: () => _galleryButtonController.reverse(),
      child: AnimatedBuilder(
        animation: _galleryScaleAnimation,
        builder: (_, child) =>
            Transform.scale(scale: _galleryScaleAnimation.value, child: child),
        child: Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.4),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: _latestMediaThumbnailBytes != null
                ? Image.memory(
                    _latestMediaThumbnailBytes!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  )
                : const Icon(
                    Icons.photo_library_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
          ),
        ),
      ),
    );
  }

  // -- Switch button with rotation --
  Widget _buildSwitchButton() {
    return GestureDetector(
      onTap: _switchCamera,
      child: AnimatedBuilder(
        animation: _switchButtonController,
        builder: (_, child) => Transform.rotate(
          angle: _switchButtonController.value * 3.14159,
          child: child,
        ),
        child: Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.3),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.cameraswitch_rounded,
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
    );
  }

  // -- Shutter button with spring + glow --
  Widget _buildShutterButton() {
    return GestureDetector(
      onTapDown: (_) {
        if (!_isRecording && !_isCapturing) {
          _captureButtonController.forward();
        }
      },
      onTapUp: (_) {
        _captureButtonController.reverse();
        if (!_isRecording && !_isCapturing) _capturePhoto();
      },
      onTapCancel: () => _captureButtonController.reverse(),
      onLongPressStart: (_) {
        if (!_isRecording && !_isCapturing) _startRecording();
      },
      onLongPressEnd: (_) {
        if (_isRecording) _stopRecording();
      },
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _buttonScaleAnimation,
          _recordPulseAnimation,
        ]),
        builder: (_, _) {
          final scale = _isRecording
              ? _recordPulseAnimation.value
              : _buttonScaleAnimation.value;

          return Transform.scale(
            scale: scale,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // ✅ Outer glow ring when recording
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: _isRecording ? 96 : 88,
                  height: _isRecording ? 96 : 88,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _isRecording ? Colors.red : Colors.white,
                      width: _isRecording ? 3 : 4,
                    ),
                    boxShadow: _isRecording
                        ? [
                            BoxShadow(
                              color: Colors.red.withValues(alpha: 0.5),
                              blurRadius: 16,
                              spreadRadius: 4,
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.white.withValues(alpha: 0.2),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ],
                  ),
                ),
                // Inner button
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  width: _isRecording ? 46 : 70,
                  height: _isRecording ? 46 : 70,
                  decoration: BoxDecoration(
                    color: _isRecording ? Colors.red : Colors.white,
                    // ✅ Morphs from circle to rounded square when recording
                    borderRadius: _isRecording
                        ? BorderRadius.circular(12)
                        : BorderRadius.circular(35),
                    boxShadow: [
                      BoxShadow(
                        color: (_isRecording ? Colors.red : Colors.white)
                            .withValues(alpha: 0.3),
                        blurRadius: 12,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: _isCapturing
                      ? const Center(
                          child: SizedBox(
                            width: 26,
                            height: 26,
                            child: FuturisticLoadingIndicator(
                              strokeWidth: 2.5,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.black45,
                              ),
                            ),
                          ),
                        )
                      : null,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildZoomIndicator() {
    return ValueListenableBuilder<double>(
      valueListenable: _zoomNotifier,
      builder: (context, zoom, _) {
        if (zoom <= 1.01) return const SizedBox.shrink();
        return Positioned(
          top: MediaQuery.sizeOf(context).height / 2 - 24,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white24),
              ),
              child: Text(
                '${zoom.toStringAsFixed(1)}×',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openGallery() async {
    final result = await Navigator.push<dynamic>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const GalleryPickerScreen(allowMultiple: true, maxSelection: 10),
      ),
    );

    if (result == 'camera_requested' || result == null || !mounted) return;

    List<XFile> xFiles = [];
    if (result is List<MediaAssetModel>) {
      xFiles = result.map((a) => XFile(a.file.path)).toList();
    } else if (result is List<XFile>) {
      xFiles = result;
    }

    if (xFiles.isNotEmpty) {
      Navigator.pop(
        context,
        CameraCaptureResult(
          files: xFiles,
          filter: _filters[_selectedFilterIndex]['filter'] as ColorFilter?,
          filterName: _filters[_selectedFilterIndex]['name'] as String?,
        ),
      );
    }
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    return '${twoDigits(duration.inMinutes.remainder(60))}:${twoDigits(duration.inSeconds.remainder(60))}';
  }
}

// ============================================================
// REUSABLE ANIMATED CONTROL BUTTON (top bar)
// ============================================================
class _AnimatedControlButton extends StatelessWidget {
  const _AnimatedControlButton({
    required this.icon,
    required this.controller,
    required this.scaleAnimation,
    required this.onTap,
    this.glowColor,
    this.badgeColor,
  });

  final IconData icon;
  final AnimationController controller;
  final Animation<double> scaleAnimation;
  final VoidCallback onTap;
  final Color? glowColor;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => controller.forward(),
      onTapUp: (_) {
        controller.reverse();
        onTap();
      },
      onTapCancel: () => controller.reverse(),
      child: AnimatedBuilder(
        animation: scaleAnimation,
        builder: (_, child) =>
            Transform.scale(scale: scaleAnimation.value, child: child),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            shape: BoxShape.circle,
            border: Border.all(
              color: glowColor != null
                  ? glowColor!.withValues(alpha: 0.6)
                  : Colors.white24,
              width: 1.5,
            ),
            boxShadow: glowColor != null
                ? [
                    BoxShadow(
                      color: glowColor!.withValues(alpha: 0.4),
                      blurRadius: 10,
                      spreadRadius: 2,
                    ),
                  ]
                : [],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 24),
              if (badgeColor != null)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: badgeColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
