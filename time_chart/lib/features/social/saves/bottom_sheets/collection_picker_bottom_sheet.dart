import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../providers/save_provider.dart';
import '../models/saves_model.dart';

/// Modal bottom sheet for choosing or creating a save collection.
class CollectionPickerBottomSheet extends StatefulWidget {
  final String postId;
  final String? initialCollection;

  const CollectionPickerBottomSheet({
    super.key,
    required this.postId,
    this.initialCollection,
  });

  /// Static helper to display the Collection Picker bottom sheet and return the selected collection name.
  static Future<String?> show({
    required BuildContext context,
    required String postId,
    String? initialCollection,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => CollectionPickerBottomSheet(
        postId: postId,
        initialCollection: initialCollection,
      ),
    );
  }

  @override
  State<CollectionPickerBottomSheet> createState() =>
      _CollectionPickerBottomSheetState();
}

/// Backward compatibility alias.
typedef CollectionPicker = CollectionPickerBottomSheet;

class _CollectionPickerBottomSheetState
    extends State<CollectionPickerBottomSheet> {
  String _selectedCollection = kDefaultCollectionName;
  bool _isCreatingNew = false;
  bool _isCreatingLoading = false;
  final TextEditingController _newCollectionController =
      TextEditingController();
  List<SaveCollection> _collections = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _selectedCollection = widget.initialCollection ?? kDefaultCollectionName;
    _loadCollections();
  }

  @override
  void dispose() {
    _newCollectionController.dispose();
    super.dispose();
  }

  Future<void> _loadCollections() async {
    final provider = context.read<SaveProvider>();
    await provider.initialize();

    if (mounted) {
      setState(() {
        _collections = provider.collections.collections;
        _isLoading = false;
      });
    }
  }

  Future<void> _createAndSave() async {
    if (_isCreatingLoading) return;
    final name = _newCollectionController.text.trim();
    if (name.isEmpty) {
      AppSnackbar.error('Please enter a collection name');
      return;
    }

    if (name.length < 2) {
      AppSnackbar.error('Collection name must be at least 2 characters');
      return;
    }

    setState(() => _isCreatingLoading = true);
    try {
      final provider = context.read<SaveProvider>();
      final success = await provider.createCollection(
        name: name,
        firstPostId: widget.postId,
      );

      if (!mounted) return;
      if (success) {
        if (Navigator.canPop(context)) {
          Navigator.pop(context, name);
        }
      } else {
        AppSnackbar.error('Failed to create collection');
      }
    } finally {
      if (mounted) setState(() => _isCreatingLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Save to Collection',
                    subtitle: 'Choose where to save this post',
                    icon: Icons.bookmark_outline_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  Expanded(
                    child: CustomScrollView(
                      controller: scrollController,
                      slivers: [
                        _isLoading
                            ? SliverFillRemaining(
                                hasScrollBody: false,
                                child: _buildLoadingState(),
                              )
                            : _buildContent(theme),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: colorScheme.outlineVariant),
                  // Bottom buttons
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              setState(() => _isCreatingNew = !_isCreatingNew);
                            },
                            child: Text(
                              _isCreatingNew ? 'Cancel' : 'New Collection',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _isCreatingNew
                                ? _createAndSave
                                : () => Navigator.pop(
                                    context,
                                    _selectedCollection,
                                  ),
                            child: Text(_isCreatingNew ? 'Create' : 'Save'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent(ThemeData theme) {
    final colorScheme = theme.colorScheme;

    if (_isCreatingNew) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withAlpha(
                    (255 * 0.3).toInt(),
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.create_new_folder_rounded,
                      size: 48,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _newCollectionController,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: 'e.g., Inspirations, Travel, Workout',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                      onSubmitted: (_) => _createAndSave(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate((context, index) {
          final collection = _collections[index];
          final isSelected = collection.name == _selectedCollection;

          return ListTile(
            leading: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: collection.isDefault
                    ? colorScheme.primaryContainer
                    : colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                collection.isDefault
                    ? Icons.collections_bookmark_rounded
                    : Icons.folder_rounded,
                color: collection.isDefault
                    ? colorScheme.primary
                    : colorScheme.secondary,
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    collection.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: isSelected ? FontWeight.w600 : null,
                    ),
                  ),
                ),
                if (isSelected)
                  Icon(
                    Icons.check_circle_rounded,
                    color: colorScheme.primary,
                    size: 20,
                  ),
              ],
            ),
            subtitle: Text(
              collection.postCountText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            selected: isSelected,
            selectedTileColor: colorScheme.primary.withAlpha(
              (255 * 0.1).toInt(),
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedCollection = collection.name;
              });
            },
          );
        }, childCount: _collections.length),
      ),
    );
  }

  Widget _buildLoadingState() {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Center(child: FuturisticLoadingIndicator()),
    );
  }
}
