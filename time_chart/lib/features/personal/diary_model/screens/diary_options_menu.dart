import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/diary_model/providers/diary_provider.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/error_handler.dart';
import '../../../../../widgets/logger.dart';
import '../../../../features/social/post/repositories/post_repository.dart';
import '../models/diary_entry_model.dart';
import '../../../../features/chats/bottom_sheets/chat_picker_bottom_sheet.dart';
import 'package:time_chart/widgets/feature_info_widgets.dart';
import '../../shared_widgets/media_gallery/item_media_gallery_sheet.dart';

String? _safeCurrentUserId() {
  try {
    return Supabase.instance.client.auth.currentUser?.id;
  } catch (_) {
    return null;
  }
}

/// Show popup menu for a diary entry (matches task menu style)
void showDiaryOptionsMenu(
  BuildContext context,
  DiaryEntryModel entry, {
  Offset? position,
  VoidCallback? onStateChanged,
}) async {
  final currentUserId = _safeCurrentUserId();
  if (currentUserId == null || entry.userId != currentUserId) {
    return; // Only owner can access diary options menu
  }

  final overlay =
      Overlay.maybeOf(context)?.context.findRenderObject() as RenderBox?;
  final pos = (overlay != null && position != null)
      ? RelativeRect.fromLTRB(
          position.dx,
          position.dy,
          overlay.size.width - position.dx,
          overlay.size.height - position.dy,
        )
      : (overlay != null
            ? RelativeRect.fromLTRB(
                overlay.size.width / 2 - 100,
                overlay.size.height / 2 - 150,
                overlay.size.width / 2 - 100,
                overlay.size.height / 2 - 150,
              )
            : const RelativeRect.fromLTRB(100, 100, 0, 0));

  final theme = Theme.of(context);

  bool isPosted = false;
  try {
    final postRepo = PostRepository();
    isPosted = await postRepo.isSourcePosted(
      postType: 'diary_entry',
      sourceId: entry.id,
    );
  } catch (e) {
    logW('Failed to check diary post status: $e');
  }

  // If context is gone after async gap
  if (!context.mounted) return;

  final value = await showMenu<String>(
    context: context,
    position: pos,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    elevation: 8,
    items: [
      PopupMenuItem<String>(
        enabled: false,
        height: 40,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.auto_stories_rounded,
                color: theme.colorScheme.primary,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                entry.title ??
                    DateFormat('MMM d, yyyy').format(entry.entryDate),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      const PopupMenuDivider(height: 8),

      // ACTIONS
      _buildMenuItem(
        value: 'favorite',
        icon: entry.isFavorite ? Icons.favorite : Icons.favorite_border,
        label: entry.isFavorite ? 'Remove from Favorites' : 'Add to Favorites',
        iconColor: Colors.pinkAccent,
      ),
      _buildMenuItem(
        value: 'pin',
        icon: entry.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
        label: entry.isPinned ? 'Unpin Entry' : 'Pin Entry',
        iconColor: Colors.orangeAccent,
      ),
      _buildMenuItem(
        value: 'private',
        icon: entry.isPrivate ? Icons.lock_rounded : Icons.lock_open_rounded,
        label: entry.isPrivate ? 'Make Public' : 'Make Private',
        iconColor: Colors.deepPurpleAccent,
      ),

      const PopupMenuDivider(height: 8),

      // POST OPTIONS - Using the FRESH FETCHED 'isPosted'
      if (!isPosted) ...[
        _buildMenuItem(
          value: 'post',
          icon: Icons.share,
          label: 'Post to Feed',
          iconColor: Colors.blue,
        ),
      ] else ...[
        _buildMenuItem(
          value: 'view_post',
          icon: Icons.public_rounded,
          label: 'View Post',
          iconColor: Colors.blue,
        ),
        _buildMenuItem(
          value: 'delete_post',
          icon: Icons.remove_circle_outline,
          label: 'Remove Post',
          iconColor: Colors.orange,
        ),
      ],
      const PopupMenuDivider(height: 8),

      // SHARE OPTIONS
      _buildMenuItem(
        value: 'share',
        icon: Icons.share,
        label: 'Share',
        iconColor: Colors.teal,
      ),
      if (entry.hasAttachments && (entry.attachments?.isNotEmpty ?? false))
        _buildMenuItem(
          value: 'gallery',
          icon: Icons.photo_library_outlined,
          label: 'Media & Notes Gallery',
          iconColor: Colors.purpleAccent,
        ),

      const PopupMenuDivider(height: 8),

      _buildMenuItem(
        value: 'edit',
        icon: Icons.edit_rounded,
        label: 'Edit Entry',
        iconColor: Colors.blueAccent,
      ),

      const PopupMenuDivider(height: 8),
      // DANGER ZONE
      _buildMenuItem(
        value: 'delete',
        icon: Icons.delete_outline_rounded,
        label: 'Delete Entry',
        iconColor: Colors.red,
        textColor: Colors.red,
      ),

      const PopupMenuDivider(height: 8),

      _buildMenuItem(
        value: 'how_it_works',
        icon: Icons.help_outline_rounded,
        label: 'How it Works',
        iconColor: theme.colorScheme.tertiary,
      ),
    ],
  );

  if (value == null || !context.mounted) return;

  // Perform Action
  switch (value) {
    case 'edit':
      await context.pushNamed('diaryEntryScreen', extra: {'entry': entry});
      if (context.mounted) {
        await context.read<DiaryProvider>().refresh();
        if (onStateChanged != null) onStateChanged();
      }
      break;
    case 'favorite':
      {
        final diaryProvider = context.read<DiaryProvider>();
        await diaryProvider.toggleFavorite(entry.id);
        if (context.mounted && onStateChanged != null) onStateChanged();
        break;
      }
    case 'pin':
      {
        final diaryProvider = context.read<DiaryProvider>();
        await diaryProvider.togglePinned(entry.id);
        if (context.mounted && onStateChanged != null) onStateChanged();
        break;
      }
    case 'private':
      {
        final diaryProvider = context.read<DiaryProvider>();
        await diaryProvider.togglePrivate(entry.id);
        if (context.mounted && onStateChanged != null) onStateChanged();
        break;
      }
    case 'delete':
      {
        final diaryProvider = context.read<DiaryProvider>();
        final confirmed = await ErrorHandler.showConfirmationDialog(
          context,
          title: 'Delete Entry',
          message:
              'Are you sure you want to delete this diary entry? This action cannot be undone and will delete all associated media, posts, and chat shares.',
        );
        if (confirmed == true && context.mounted) {
          ErrorHandler.showLoading('Deleting...');
          var success = false;
          try {
            success = await diaryProvider.deleteEntry(entry.id);
          } finally {
            ErrorHandler.hideLoading();
          }
          if (!context.mounted) return;
          if (success) {
            if (onStateChanged != null) onStateChanged();
            if (ModalRoute.of(context)?.settings.name != null ||
                Navigator.canPop(context)) {
              Navigator.popUntil(context, (route) => route.isFirst);
            }
          }
        }
        break;
      }
    case 'post':
      await _handlePost(context, entry);
      if (context.mounted && onStateChanged != null) onStateChanged();
      break;
    case 'view_post':
      await _handleViewPost(context, entry);
      break;
    case 'delete_post':
      await _handleDeletePost(context, entry);
      if (context.mounted && onStateChanged != null) onStateChanged();
      break;
    case 'share':
      _openShareScreen(context, entry);
      break;
    case 'gallery':
      await ItemMediaGallerySheet.show(context, diaryEntry: entry);
      break;
    case 'how_it_works':
      FeatureInfoCard.showEliteDialog(context, EliteFeatures.diary);
      break;
  }
}

// Helper for standard menu item
PopupMenuItem<String> _buildMenuItem({
  required String value,
  required IconData icon,
  required String label,
  required Color iconColor,
  Color? textColor,
  bool enabled = true,
}) {
  return PopupMenuItem<String>(
    value: value,
    enabled: enabled,
    height: 44,
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: enabled
                ? iconColor.withValues(alpha: 0.1)
                : Colors.grey.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: enabled ? iconColor : Colors.grey, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: enabled ? textColor : Colors.grey,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );
}

// ============================================================
// HANDLE POST (With AI Caption)
// ============================================================
Future<void> _handlePost(BuildContext context, DiaryEntryModel entry) async {
  final currentUserId = _safeCurrentUserId();
  if (currentUserId == null) {
    AppSnackbar.error('Login required to post');
    return;
  }

  await context.pushNamed(
    'postBGDW',
    extra: {
      'currentUserId': currentUserId,
      'item': entry,
      'postType': 'diary_entry',
    },
  );
}

// ============================================================
// VIEW POST
// ============================================================
Future<void> _handleViewPost(
  BuildContext context,
  DiaryEntryModel entry,
) async {
  try {
    final postRepo = PostRepository();
    final post = await postRepo.getPostBySource(
      postType: 'diary_entry',
      sourceId: entry.id,
    );
    if (!context.mounted) return;
    if (post != null) {
      final currentUserId = _safeCurrentUserId();
      if (currentUserId != null) {
        context.pushNamed(
          'userPostFeed',
          extra: {'userId': currentUserId, 'initialPostId': post.id},
        );
      }
    } else {
      AppSnackbar.error('Post not found', description: 'Error');
    }
  } catch (e, s) {
    logW('Error opening diary post', error: e, stackTrace: s);
  }
}

// ============================================================
// DELETE POST
// ============================================================
Future<void> _handleDeletePost(
  BuildContext context,
  DiaryEntryModel entry,
) async {
  final confirmed = await ErrorHandler.showConfirmationDialog(
    context,
    title: 'Remove Post',
    message: 'Are you sure you want to remove this post from the feed?',
  );

  if (!confirmed || !context.mounted) return;

  try {
    ErrorHandler.showLoading('Removing post...');
    final provider = context.read<DiaryProvider>();
    final success = await provider.deletePost(entry.id);
    if (context.mounted && !success) {
      AppSnackbar.error('Failed to remove post', description: 'Error');
    }
  } catch (e, s) {
    ErrorHandler.handleError(e, s, 'Delete diary post');
    if (context.mounted) {
      AppSnackbar.error('Failed to remove post', description: 'Error');
    }
  } finally {
    ErrorHandler.hideLoading();
  }
}

Future<void> _openShareScreen(
  BuildContext context,
  DiaryEntryModel entry,
) async {
  final provider = context.read<DiaryProvider>();
  final chatIds = await showChatPicker(
    context,
    title: 'Share Diary Entry...',
    multiSelect: true,
  );

  if (chatIds != null && chatIds.isNotEmpty && context.mounted) {
    bool allSuccess = true;
    for (final chatId in chatIds) {
      final success = await provider.shareEntryViaChat(
        entryId: entry.id,
        chatId: chatId,
        messageText: 'Diary Entry: ${entry.title ?? ''}',
      );
      if (!success) allSuccess = false;
    }

    if (allSuccess) {
      AppSnackbar.success(
        'Diary entry shared to ${chatIds.length} chat(s)',
        description: 'Shared',
      );
    } else {
      AppSnackbar.error('Failed to share to some chats', description: 'Error');
    }
  }
}
