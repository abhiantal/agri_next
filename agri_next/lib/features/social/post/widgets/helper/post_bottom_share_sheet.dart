import 'package:flutter/material.dart';

import 'package:agri_next/features/social/views/screens/post_analytics_screen.dart';
import 'package:agri_next/features/social/views/screens/recent_viewers_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:agri_next/widgets/app_snackbar.dart';
import 'package:share_plus/share_plus.dart';
import 'package:agri_next/features/chats/providers/chat_provider.dart';
import 'package:agri_next/features/chats/widgets/shared_content/chat_picker_sheet.dart';

import 'package:agri_next/core/constants/app_links.dart';

import '../../models/post_model.dart';
import '../../providers/post_provider.dart';

class PostBottomShareSheet {
  static void show(BuildContext context, FeedPost post) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        final currentUserId = Supabase.instance.client.auth.currentUser?.id;
        final isOwner = post.post.userId == currentUserId;
        final theme = Theme.of(sheetContext);

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              if (isOwner) ...[
                ListTile(
                  leading: const Icon(Icons.analytics_outlined),
                  title: const Text('Post Insights'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _navigateToAnalytics(context, post.post);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.group_outlined),
                  title: const Text('Recent Viewers'),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _navigateToRecentViewers(context, post.post);
                  },
                ),
                const Divider(),
              ],
              ListTile(
                leading: const Icon(Icons.send),
                title: const Text('Send via Direct Message'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _navigateToDirectMessage(context, post);
                },
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Copy Link'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _copyPostLink(context, post.post.id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.share),
                title: const Text('Share to...'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _shareToExternal(context, post);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  static void _navigateToDirectMessage(
    BuildContext context,
    FeedPost post,
  ) async {
    // Ensure chat provider is initialized if user hasn't visited chats yet
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null && context.mounted) {
      try {
        final chatProvider = context.read<ChatProvider>();
        if (!chatProvider.initialized) {
          await chatProvider.initialize(userId: uid);
        }
      } catch (_) {}
    }

    if (!context.mounted) return;

    final chatIds = await showChatPicker(
      context,
      title: 'Send Post to...',
      multiSelect: true,
    );

    if (chatIds != null && chatIds.isNotEmpty && context.mounted) {
      final postProvider = context.read<PostProvider>();

      final successCount = await postProvider.sharePostViaChat(
        post: post.post,
        chatIds: chatIds,
      );

      if (context.mounted) {
        if (successCount > 0) {
          AppSnackbar.success(
            'Post shared with $successCount chat${successCount > 1 ? 's' : ''}',
          );
        } else {
          AppSnackbar.error('Failed to share post');
        }
      }
    }
  }

  static void _copyPostLink(BuildContext context, String postId) async {
    await Clipboard.setData(
      ClipboardData(text: AppLinks.postUrl(postId)),
    );
    if (context.mounted) {
      AppSnackbar.success('Link copied to clipboard');
    }
  }

  static void _shareToExternal(BuildContext context, FeedPost post) {
    final message = AppLinks.postShareMessage(
      postId: post.post.id,
      caption: post.post.caption,
      authorName: post.displayName ?? post.username,
    );
    // ignore: deprecated_member_use
    Share.share(message);
  }

  static void _navigateToAnalytics(BuildContext context, PostModel post) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) {
        return PostAnalyticsScreen(
          postId: post.id,
          postOwnerId: post.userId,
          currentUserId: Supabase.instance.client.auth.currentUser?.id ?? '',
          post: post,
          isBottomSheet: true,
        );
      },
    );
  }

  static void _navigateToRecentViewers(BuildContext context, PostModel post) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) {
        return RecentViewersScreen(
          postId: post.id,
          postOwnerId: post.userId,
          currentUserId: Supabase.instance.client.auth.currentUser?.id ?? '',
          isBottomSheet: true,
        );
      },
    );
  }
}
