import 'package:flutter/material.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../media_display.dart';
import '../universal_media_service.dart';

/// Standalone bottom sheet for viewing retrieved media files in a grid.
class MediaFlowViewerBottomSheet extends StatelessWidget {
  final List<EnhancedMediaFile> mediaFiles;
  final MediaBucket bucket;
  final UniversalMediaService mediaService;

  const MediaFlowViewerBottomSheet({
    super.key,
    required this.mediaFiles,
    required this.bucket,
    required this.mediaService,
  });

  static Future<void> show({
    required BuildContext context,
    required List<EnhancedMediaFile> mediaFiles,
    required MediaBucket bucket,
    required UniversalMediaService mediaService,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => MediaFlowViewerBottomSheet(
        mediaFiles: mediaFiles,
        bucket: bucket,
        mediaService: mediaService,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.8,
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          children: [
            StandardBottomSheetHeader(
              title: 'Your Media',
              subtitle: '${mediaFiles.length} items in ${bucket.name}',
              icon: Icons.perm_media_rounded,
              showDragHandle: true,
              onClose: () => Navigator.pop(context),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: EnhancedMediaDisplay(
                  mediaFiles: mediaFiles,
                  config: const MediaDisplayConfig(
                    layoutMode: MediaLayoutMode.grid,
                    gridColumns: 3,
                    allowFullScreen: true,
                    allowDelete: true,
                  ),
                  onDelete: (mediaId) async {
                    final matches = mediaFiles.where((f) => f.id == mediaId);
                    if (matches.isNotEmpty) {
                      await mediaService.deleteSingle(
                        mediaUrl: matches.first.url,
                        bucket: bucket,
                      );
                    }
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
