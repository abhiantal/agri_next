import 'package:flutter/material.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Modal bottom sheet providing options for a saved post (Move, Edit note, Remove).
class SavedPostOptionsBottomSheet extends StatelessWidget {
  final VoidCallback onMoveToCollection;
  final VoidCallback onEditNote;
  final VoidCallback onRemove;

  const SavedPostOptionsBottomSheet({
    super.key,
    required this.onMoveToCollection,
    required this.onEditNote,
    required this.onRemove,
  });

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onMoveToCollection,
    required VoidCallback onEditNote,
    required VoidCallback onRemove,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => SavedPostOptionsBottomSheet(
        onMoveToCollection: onMoveToCollection,
        onEditNote: onEditNote,
        onRemove: onRemove,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Material(
        color: theme.colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Standard Header
              StandardBottomSheetHeader(
                title: 'Saved Item Options',
                subtitle: 'Manage your saved bookmark',
                icon: Icons.bookmark_rounded,
                showDragHandle: true,
                showDivider: true,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.drive_file_move_rounded,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      title: Text(
                        'Move to collection',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        onMoveToCollection();
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.note_alt_rounded,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      title: Text(
                        'Add / Edit note',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        onEditNote();
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.delete_outline_rounded,
                        color: theme.colorScheme.error,
                      ),
                      title: Text(
                        'Remove from saved',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onTap: () {
                        Navigator.pop(context);
                        onRemove();
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
