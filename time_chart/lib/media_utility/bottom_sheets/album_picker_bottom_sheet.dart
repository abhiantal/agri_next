import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Standalone bottom sheet for selecting media albums/folders.
class AlbumPickerBottomSheet extends StatelessWidget {
  final List<AssetPathEntity> albums;
  final AssetPathEntity? currentAlbum;
  final ValueChanged<AssetPathEntity> onAlbumSelected;

  const AlbumPickerBottomSheet({
    super.key,
    required this.albums,
    this.currentAlbum,
    required this.onAlbumSelected,
  });

  static Future<void> show({
    required BuildContext context,
    required List<AssetPathEntity> albums,
    AssetPathEntity? currentAlbum,
    required ValueChanged<AssetPathEntity> onAlbumSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => AlbumPickerBottomSheet(
        albums: albums,
        currentAlbum: currentAlbum,
        onAlbumSelected: onAlbumSelected,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Container(
        color: theme.colorScheme.surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StandardBottomSheetHeader(
              title: 'Albums',
              subtitle: '${albums.length} photo & video folders found',
              icon: Icons.photo_library_rounded,
              showDragHandle: true,
              onClose: () => Navigator.pop(context),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: albums.length,
                itemBuilder: (context, index) {
                  final album = albums[index];
                  final isSelected = currentAlbum?.id == album.id;

                  return ListTile(
                    leading: Icon(
                      Icons.folder_rounded,
                      color: isSelected
                          ? theme.colorScheme.primary
                          : Colors.grey,
                    ),
                    title: Text(
                      album.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.white : Colors.black,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                    trailing: FutureBuilder<int>(
                      future: album.assetCountAsync,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Text(
                            '0',
                            style: TextStyle(color: Colors.grey[500]),
                          );
                        }
                        return Text(
                          '${snapshot.data ?? 0}',
                          style: TextStyle(color: Colors.grey[500]),
                        );
                      },
                    ),
                    selected: isSelected,
                    selectedTileColor: theme.colorScheme.primary.withValues(
                      alpha: 0.1,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    onTap: () {
                      onAlbumSelected(album);
                      Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
