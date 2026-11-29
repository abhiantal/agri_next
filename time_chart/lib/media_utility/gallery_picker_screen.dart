// ============================================================
// FILE: lib/media_utility/gallery_picker_screen.dart
// Gallery Picker with Rotation Fix - UPDATED
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:image/image.dart' as img;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/logger.dart';
import 'bottom_sheets/album_picker_bottom_sheet.dart';
import 'media_asset_model.dart';

class GalleryPickerScreen extends StatefulWidget {
  final bool allowMultiple;
  final int maxSelection;
  final List<AssetType> allowedTypes;
  final int? maxFileSizeMB;

  const GalleryPickerScreen({
    super.key,
    this.allowMultiple = false,
    this.maxSelection = 10,
    this.allowedTypes = const [AssetType.image, AssetType.video],
    this.maxFileSizeMB,
  });

  @override
  State<GalleryPickerScreen> createState() => _GalleryPickerScreenState();
}

class _GalleryPickerScreenState extends State<GalleryPickerScreen> {
  List<AssetPathEntity> _albums = [];
  AssetPathEntity? _currentAlbum;
  final List<AssetEntity> _mediaList = [];
  final List<AssetEntity> _selectedMedia = [];

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _isProcessing = false;
  int _currentPage = 0;
  int _tempFileSeq = 0;
  final int _pageSize = 50;

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _requestPermission();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        !_isLoading &&
        !_isLoadingMore &&
        _hasMore &&
        _scrollController.position.extentAfter < 500) {
      _loadMedia(loadMore: true);
    }
  }

  Future<void> _requestPermission() async {
    final PermissionState ps = await PhotoManager.requestPermissionExtend();
    if (ps.isAuth) {
      await _loadAlbums();
    } else {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Permission Required'),
            content: const Text(
              'Please grant storage permission to access photos and videos.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  PhotoManager.openSetting();
                },
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
      }
    }
  }

  RequestType _getRequestType() {
    final hasImage = widget.allowedTypes.contains(AssetType.image);
    final hasVideo = widget.allowedTypes.contains(AssetType.video);
    final hasAudio = widget.allowedTypes.contains(AssetType.audio);

    if (hasImage && hasVideo) return RequestType.common;
    if (hasImage) return RequestType.image;
    if (hasVideo) return RequestType.video;
    if (hasAudio) return RequestType.audio;
    return RequestType.common;
  }

  Future<void> _loadAlbums() async {
    try {
      final List<AssetPathEntity> albums = await PhotoManager.getAssetPathList(
        type: _getRequestType(),
        filterOption: FilterOptionGroup(
          imageOption: const FilterOption(
            sizeConstraint: SizeConstraint(ignoreSize: true),
          ),
          videoOption: const FilterOption(
            sizeConstraint: SizeConstraint(ignoreSize: true),
          ),
        ),
      );

      if (!mounted) return;
      if (albums.isNotEmpty) {
        setState(() {
          _albums = albums;
          _currentAlbum = albums.first;
        });
        await _loadMedia();
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      logE('Error loading albums: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMedia({bool loadMore = false}) async {
    if (_currentAlbum == null) return;
    if (loadMore) {
      if (_isLoadingMore || !_hasMore) return;
      _isLoadingMore = true;
    } else {
      _currentPage = 0;
      _hasMore = true;
      _mediaList.clear();
    }

    try {
      if (loadMore) {
        _currentPage++;
      }
      final List<AssetEntity> media = await _currentAlbum!.getAssetListPaged(
        page: _currentPage,
        size: _pageSize,
      );

      final filtered = media
          .where((asset) => widget.allowedTypes.contains(asset.type))
          .toList();

      if (mounted) {
        setState(() {
          _mediaList.addAll(filtered);
          _hasMore = media.length >= _pageSize;
          _isLoading = false;
        });
      }
    } catch (e) {
      logE('Error loading media: $e');
      if (loadMore && _currentPage > 0) _currentPage--;
      if (mounted) setState(() => _isLoading = false);
    } finally {
      _isLoadingMore = false;
    }
  }

  void _toggleSelection(AssetEntity asset) {
    HapticFeedback.selectionClick();

    if (!widget.allowedTypes.contains(asset.type)) {
      AppSnackbar.warning('This media type is not allowed for the selected post format.');
      return;
    }

    if (!widget.allowMultiple) {
      _selectedMedia.clear();
      _selectedMedia.add(asset);
      _handleDone();
      return;
    }

    setState(() {
      if (_selectedMedia.contains(asset)) {
        _selectedMedia.remove(asset);
      } else {
        if (_selectedMedia.length < widget.maxSelection) {
          _selectedMedia.add(asset);
        } else {
          AppSnackbar.warning('Maximum ${widget.maxSelection} items allowed');
        }
      }
    });
  }

  Future<void> _handleDone() async {
    if (_isProcessing) return;

    if (_selectedMedia.isEmpty) {
      AppSnackbar.warning('Please select at least one item');
      return;
    }

    setState(() => _isProcessing = true);
    bool popped = false;

    try {
      final assets = <MediaAssetModel>[];
      int rejectedCount = 0;
      for (final asset in _selectedMedia) {
        final file = await asset.file ?? await asset.originFile;
        if (file != null) {
          if (widget.maxFileSizeMB != null) {
            final maxBytes = widget.maxFileSizeMB! * 1024 * 1024;
            if (file.lengthSync() > maxBytes) {
              rejectedCount++;
              continue;
            }
          }
          final isImage = asset.type == AssetType.image;
          File finalFile;
          if (isImage) {
            finalFile = await _fixImageRotation(file);
          } else {
            // For video files, ensure the file path preserves or has a valid video extension
            // because photo_manager cache files on Android can be extensionless
            final ext = p.extension(file.path).toLowerCase();
            if (ext.isEmpty || !['.mp4', '.mov', '.avi', '.mkv', '.webm', '.3gp'].contains(ext)) {
              final tempDir = await getTemporaryDirectory();
              final videoExt = (asset.title != null && asset.title!.contains('.'))
                  ? p.extension(asset.title!).toLowerCase()
                  : '.mp4';
              final validExt = videoExt.isNotEmpty ? videoExt : '.mp4';
              final seq = ++_tempFileSeq;
              final targetPath =
                  '${tempDir.path}/video_${DateTime.now().microsecondsSinceEpoch}_$seq$validExt';
              finalFile = await file.copy(targetPath);
            } else {
              finalFile = file;
            }
          }

          assets.add(
            MediaAssetModel(
              id: asset.id,
              file: finalFile,
              type: isImage ? MediaType.image : MediaType.video,
              videoDuration: isImage ? null : Duration(seconds: asset.duration),
            ),
          );
        }
      }

      if (rejectedCount > 0 && mounted) {
        AppSnackbar.warning(
          'File(s) Exceeded Size Limit',
          description:
              '$rejectedCount file(s) exceeded the ${widget.maxFileSizeMB} MB limit and were skipped.',
        );
      }

      if (mounted) {
        popped = true;
        Navigator.pop(context, assets);
      }
    } catch (e) {
      logE('Error processing files: $e');
      if (mounted) {
        AppSnackbar.error('Failed to process files');
      }
    } finally {
      if (mounted && !popped) setState(() => _isProcessing = false);
    }
  }

  Future<File> _fixImageRotation(File file) async {
    try {
      final isPng = file.path.toLowerCase().endsWith('.png');
      final tempDir = await getTemporaryDirectory();
      final seq = ++_tempFileSeq;
      final outputPath =
          '${tempDir.path}/fixed_${DateTime.now().microsecondsSinceEpoch}_$seq.${isPng ? 'png' : 'jpg'}';
      
      final format = isPng ? CompressFormat.png : CompressFormat.jpeg;

      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        outputPath,
        quality: 90,
        format: format,
        // autoCorrectionAngle is true by default in flutter_image_compress, 
        // which fixes the EXIF rotation natively and very fast.
      );

      if (result != null && File(result.path).existsSync() && File(result.path).lengthSync() > 0) {
        return File(result.path);
      }

      // Fallback for formats where flutter_image_compress returns null (e.g. HEIC on certain Android devices)
      final lower = file.path.toLowerCase();
      if (!lower.endsWith('.jpg') && !lower.endsWith('.jpeg') && !lower.endsWith('.png')) {
        try {
          final bytes = await file.readAsBytes();
          final decoded = img.decodeImage(bytes);
          if (decoded != null) {
            final fallbackPath =
                '${tempDir.path}/transcoded_${DateTime.now().microsecondsSinceEpoch}_$seq.jpg';
            final fallbackFile = File(fallbackPath);
            await fallbackFile.writeAsBytes(img.encodeJpg(decoded, quality: 90));
            return fallbackFile;
          }
        } catch (convErr) {
          logW('Fallback image transcode failed: $convErr');
        }
      }

      return file;
    } catch (e) {
      logE('Error fixing rotation: $e');
      return file;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_rounded,
            color: isDark ? Colors.white : Colors.black,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: _buildAlbumSelector(isDark),
        actions: [
          if (_selectedMedia.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: _isProcessing ? null : _handleDone,
                child: _isProcessing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: FuturisticLoadingIndicator(strokeWidth: 2),
                      )
                    : Text(
                        'Next (${_selectedMedia.length})',
                        style: TextStyle(
                          fontSize: 15,
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: FuturisticLoadingIndicator(
                color: theme.colorScheme.primary,
              ),
            )
          : _buildGrid(isDark),
    );
  }

  Widget _buildAlbumSelector(bool isDark) {
    return GestureDetector(
      onTap: _showAlbumPicker,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _currentAlbum?.name ?? 'Recents',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: isDark ? Colors.white : Colors.black,
                size: 20,
              ),
            ],
          ),
          if (widget.maxFileSizeMB != null)
            Text(
              'Max: ${widget.maxFileSizeMB} MB per file',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
        ],
      ),
    );
  }

  void _showAlbumPicker() {
    AlbumPickerBottomSheet.show(
      context: context,
      albums: _albums,
      currentAlbum: _currentAlbum,
      onAlbumSelected: (album) {
        setState(() => _currentAlbum = album);
        _loadMedia();
      },
    );
  }

  Widget _buildGrid(bool isDark) {
    if (_mediaList.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.photo_library_outlined,
              size: 64,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'No media found',
              style: TextStyle(color: Colors.grey[500], fontSize: 16),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: _mediaList.length,
      itemBuilder: (context, index) {
        final asset = _mediaList[index];
        final isSelected = _selectedMedia.contains(asset);
        final selectionIndex = _selectedMedia.indexOf(asset) + 1;

        return _MediaGridItem(
          asset: asset,
          isSelected: isSelected,
          selectionIndex: widget.allowMultiple && isSelected
              ? selectionIndex
              : 0,
          onTap: () => _toggleSelection(asset),
        );
      },
    );
  }
}

class _MediaGridItem extends StatelessWidget {
  final AssetEntity asset;
  final bool isSelected;
  final int selectionIndex;
  final VoidCallback onTap;

  const _MediaGridItem({
    required this.asset,
    required this.isSelected,
    required this.selectionIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AssetEntityImage(
            asset,
            isOriginal: false,
            thumbnailSize: const ThumbnailSize.square(200),
            thumbnailFormat: ThumbnailFormat.jpeg,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              color: Colors.grey[900],
              child: const Icon(Icons.broken_image_rounded, color: Colors.grey),
            ),
          ),
          if (asset.type == AssetType.video)
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 14,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      _formatDuration(asset.duration),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            decoration: BoxDecoration(
              border: isSelected
                  ? Border.all(color: theme.colorScheme.primary, width: 3)
                  : null,
              color: isSelected
                  ? Colors.black.withValues(alpha: 0.2)
                  : null,
            ),
          ),
          if (isSelected && selectionIndex > 0)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    '$selectionIndex',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          if (!isSelected)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  color: Colors.black.withValues(alpha: 0.3),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatDuration(int seconds) {
    final duration = Duration(seconds: seconds);
    final minutes = duration.inMinutes;
    final secs = duration.inSeconds % 60;
    return '$minutes:${secs.toString().padLeft(2, '0')}';
  }
}
