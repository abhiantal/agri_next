import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import 'package:agri_next/core/services/media_service_extensions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart' hide AppSnackbar, FuturisticLoadingIndicator, ResponsiveContext, logE, logI, logW, logD;
import '../providers/save_provider.dart';
import '../models/saves_model.dart';
import 'note_editor.dart';
import '../screens/collection_picker_screen.dart';
import 'package:agri_next/widgets/logger.dart';

class SavedPostGrid extends StatefulWidget {
  final String userId;
  final String? initialCollection;
  final bool isOwnProfile;

  const SavedPostGrid({
    super.key,
    required this.userId,
    this.initialCollection,
    this.isOwnProfile = true,
  });

  @override
  State<SavedPostGrid> createState() => _SavedPostGridState();
}

class _SavedPostGridState extends State<SavedPostGrid>
    with AutomaticKeepAliveClientMixin {
  final ScrollController _scrollController = ScrollController();
  final Map<String, String?> _avatarCache = {};
  bool _isLoading = false;
  String? _currentCollection;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _currentCollection = widget.initialCollection;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadSavedPosts();
    });
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 500) {
      _loadMorePosts();
    }
  }

  Future<void> _loadSavedPosts({bool refresh = false}) async {
    if (_isLoading) return;

    setState(() => _isLoading = true);

    await context.read<SaveProvider>().loadSavedPosts(
      collectionName: _currentCollection,
      refresh: refresh,
    );

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _loadMorePosts() async {
    final provider = context.read<SaveProvider>();
    if (provider.savedPosts.hasMore && !_isLoading) {
      await provider.loadMoreSavedPosts();
    }
  }

  Future<void> _loadAvatar(String userId, String? url) async {
    if (url == null || _avatarCache.containsKey(userId)) return;

    final validUrl = await mediaService.getValidSignedUrl(url);
    if (mounted) {
      setState(() {
        _avatarCache[userId] = validUrl;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final provider = context.watch<SaveProvider>();
    final savedPosts = provider.savedPosts;

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        // Collection header
        if (_currentCollection != null && provider.isInitialized)
          SliverToBoxAdapter(
            child: _buildCollectionHeader(context, theme, provider),
          ),

        // Search bar removed as per user request        // Posts grid
        if (_isLoading && savedPosts.posts.isEmpty)
          SliverFillRemaining(child: _buildLoadingState(theme))
        else if (savedPosts.posts.isEmpty)
          SliverFillRemaining(child: _buildEmptyState(context, theme, provider))
        else
          _buildGrid(context, savedPosts.posts, theme),
      ],
    );
  }

  Widget _buildCollectionHeader(
    BuildContext context,
    ThemeData theme,
    SaveProvider provider,
  ) {
    final collection = provider.collections.findByName(_currentCollection!);
    final isDefault = collection?.isDefault ?? false;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.colorScheme.primaryContainer.withValues(alpha: 0.7),
            theme.colorScheme.secondaryContainer.withValues(alpha: 0.4),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.1),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  theme.colorScheme.primary,
                  theme.colorScheme.primary.withValues(alpha: 0.7),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: theme.colorScheme.primary.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              isDefault
                  ? Icons.collections_bookmark_rounded
                  : Icons.folder_special_rounded,
              color: theme.colorScheme.onPrimary,
              size: 34,
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _currentCollection!,
                  style: theme.textScheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.push_pin_rounded,
                        size: 14,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        collection?.postCountText ?? '0 posts',
                        style: theme.textScheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (collection?.lastUpdatedAgo != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Updated ${collection!.lastUpdatedAgo!}',
                    style: theme.textScheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (provider.isInitialized && collection?.isEditable == true)
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.shadow.withValues(alpha: 0.05),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_horiz,
                  color: theme.colorScheme.onSurface,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                position: PopupMenuPosition.under,
                onSelected: (value) => _handleCollectionAction(
                  context,
                  value,
                  _currentCollection!,
                ),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'rename',
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_rounded,
                          size: 20,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Rename Collection',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: Colors.redAccent,
                        ),
                        SizedBox(width: 12),
                        Text(
                          'Delete Collection',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGrid(
    BuildContext context,
    List<SavedPost> posts,
    ThemeData theme,
  ) {
    return SliverPadding(
      padding: const EdgeInsets.all(2),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 2,
          mainAxisSpacing: 2,
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final post = posts[index];
          _loadAvatar(post.postUserId, post.postProfileUrl);

          IconData? customTaskIcon;
          final pType = post.postType?.toLowerCase() ?? '';
          final cType = post.contentType?.toLowerCase() ?? '';
          if (pType == 'poll' || cType == 'poll') {
            customTaskIcon = Icons.poll;
          } else if (pType == 'article' || cType == 'text' || cType == 'article') {
            customTaskIcon = Icons.article;
          } else if (pType == 'advertisement' || cType == 'advertisement') {
            customTaskIcon = Icons.campaign;
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              logI(
                'SavedPostGrid: Tapped saved post index=$index, postId=${post.postId}, userId=${widget.userId}, totalPosts=${posts.length}',
              );
              context.pushNamed(
                'userPostFeed',
                extra: {
                  'userId': widget.userId,
                  'initialIndex': index,
                  'initialPostId': post.postId,
                  'preloadedPosts': posts.map((p) => p.toPostModel()).toList(),
                  'title': _currentCollection ?? 'Saved Posts',
                  'tabType': 'saved',
                },
              );
            },
            onLongPress: () {
              if (widget.isOwnProfile) {
                _showPostOptions(context, post);
              }
            },
            child: IgnorePointer(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Thumbnail
                  if (post.thumbnailUrl != null)
                    EnhancedMediaDisplay(
                      mediaFiles: [
                        EnhancedMediaFile.fromUrl(
                          id: post.postId,
                          url: post.thumbnailUrl!,
                        ),
                      ],
                      config: const MediaDisplayConfig(
                        layoutMode: MediaLayoutMode.single,
                        mediaBucket: AppMediaBuckets.bucketMedia,
                        showDate: false,
                        showFileName: false,
                        showFileSize: false,
                        allowDelete: false,
                        allowFullScreen: false,
                        enableAnimations: false,
                        borderRadius: 0,
                        maxHeight: double.infinity,
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            theme.colorScheme.primaryContainer,
                            theme.colorScheme.surface,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      padding: const EdgeInsets.all(8.0),
                      child: Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              customTaskIcon ?? Icons.text_snippet,
                              color: theme.colorScheme.onPrimaryContainer
                                  .withValues(alpha: 0.5),
                              size: 32,
                            ),
                            if (post.contentPreview.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                post.contentPreview,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                  if (post.thumbnailUrl != null && customTaskIcon != null)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Icon(
                        customTaskIcon,
                        color: Colors.white,
                        size: 20,
                        shadows: const [
                          Shadow(color: Colors.black54, blurRadius: 4),
                        ],
                      ),
                    ),

                  // Video indicator
                  if (post.postType == 'video' || post.postType == 'reel')
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.play_arrow,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),

                  // Multiple images indicator
                  if (post.media != null && post.media!.length > 1)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.collections,
                              color: Colors.white,
                              size: 12,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${post.media!.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Note indicator
                  if (post.hasNote)
                    Positioned(
                      bottom: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.9,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.note,
                          color: Colors.white,
                          size: 14,
                        ),
                      ),
                    ),

                  // Collection badge (when viewing all)
                  if (_currentCollection == null &&
                      !post.isInDefaultCollection &&
                      widget.isOwnProfile)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          post.collectionName,
                          style: theme.textScheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSecondaryContainer,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }, childCount: posts.length),
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FuturisticLoadingIndicator(
            strokeWidth: 2,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          Text(
            'Loading saved posts...',
            style: theme.textScheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    ThemeData theme,
    SaveProvider provider,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _currentCollection == null
                    ? Icons.bookmark_border
                    : Icons.folder_open,
                size: 64,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.5,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _currentCollection == null
                  ? 'No saved posts yet'
                  : 'No posts in this collection',
              style: theme.textScheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _currentCollection == null
                  ? 'Posts you save will appear here'
                  : 'Add posts to this collection to see them here',
              style: theme.textScheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            if (_currentCollection != null && widget.isOwnProfile)
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  // Navigate to explore feed
                },
                icon: const Icon(Icons.explore),
                label: const Text('Discover Posts'),
              ),
          ],
        ),
      ),
    );
  }

  void _showPostOptions(BuildContext context, SavedPost post) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.drive_file_move),
              title: const Text('Move to collection'),
              onTap: () {
                Navigator.pop(context);
                _movePostToCollection(post);
              },
            ),
            ListTile(
              leading: const Icon(Icons.note_add),
              title: const Text('Add/Edit note'),
              onTap: () {
                Navigator.pop(context);
                _editNote(post);
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text(
                'Remove from saved',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.pop(context);
                _confirmRemove(post);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _movePostToCollection(SavedPost post) async {
    final newCollection = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => CollectionPicker(
        postId: post.postId,
        initialCollection: post.collectionName,
      ),
    );

    if (newCollection != null && newCollection != post.collectionName) {
      if (!mounted) return;
      await context.read<SaveProvider>().moveToCollection(
        saveId: post.saveId,
        newCollectionName: newCollection,
      );
    }
  }

  Future<void> _editNote(SavedPost post) async {
    final newNote = await showDialog<String>(
      context: context,
      builder: (context) =>
          NoteEditor(initialNote: post.note, postTitle: post.contentPreview),
    );

    if (newNote != null) {
      if (!mounted) return;
      await context.read<SaveProvider>().updateNote(
        saveId: post.saveId,
        note: newNote.isEmpty ? null : newNote,
      );
    }
  }

  Future<void> _confirmRemove(SavedPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove from saved'),
        content: const Text('Are you sure you want to remove this post?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (!mounted) return;
      await context.read<SaveProvider>().unsavePost(post.postId);
    }
  }

  Future<void> _handleCollectionAction(
    BuildContext ctx,
    String action,
    String collectionName,
  ) async {
    HapticFeedback.selectionClick();

    switch (action) {
      case 'rename':
        final newName = await _showRenameDialog(ctx, collectionName);
        if (newName != null) {
          if (!mounted || !ctx.mounted) return;
          await ctx.read<SaveProvider>().renameCollection(
            oldName: collectionName,
            newName: newName,
          );
          setState(() => _currentCollection = newName);
        }
        break;

      case 'delete':
        final confirmed = await _showDeleteCollectionDialog(ctx);
        if (confirmed) {
          if (!mounted || !ctx.mounted) return;
          await ctx.read<SaveProvider>().deleteCollection(
            collectionName: collectionName,
            deleteSaves: false,
          );
          setState(() => _currentCollection = null);
          if (ctx.mounted) Navigator.pop(ctx);
        }
        break;
    }
  }

  Future<String?> _showRenameDialog(
    BuildContext context,
    String currentName,
  ) async {
    final controller = TextEditingController(text: currentName);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename collection'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Enter new name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<bool> _showDeleteCollectionDialog(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete collection'),
            content: const Text(
              'Posts in this collection will be moved to "All Saved". Continue?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }
}

extension _ThemeTextScheme on ThemeData {
  TextTheme get textScheme => textTheme;
}

final mediaService = UniversalMediaService();
