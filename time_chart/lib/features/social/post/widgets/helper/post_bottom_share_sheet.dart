import 'package:time_chart/features/social/views/bottom_sheets/public_post_telemetry_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:time_chart/features/social/views/bottom_sheets/post_analytics_bottom_sheet.dart';
import 'package:time_chart/features/social/views/bottom_sheets/recent_viewers_bottom_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:share_plus/share_plus.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/features/chats/bottom_sheets/chat_picker_bottom_sheet.dart';
import 'package:time_chart/core/constants/app_links.dart';
import '../../models/post_model.dart';
import '../../providers/post_provider.dart';

class PostBottomShareSheet {
  static void show(BuildContext context, FeedPost post) {
    HapticFeedback.lightImpact();
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    final isOwner = post.post.userId == currentUserId;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Share Post',
                    subtitle: isOwner
                        ? 'Share options & viewer insights'
                        : 'Share with friends or external apps',
                    icon: Icons.share_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Actions List
                  Flexible(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Column(
                        children: [
                          if (isOwner) ...[
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.insights_rounded,
                              iconColor: colorScheme.primary,
                              iconBgColor: colorScheme.primaryContainer,
                              title: 'Post Insights & Analytics',
                              subtitle:
                                  'Creator Studio: Virality, retention waterfall & Nova AI',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                _navigateToAnalytics(context, post.post);
                              },
                            ),
                            const SizedBox(height: 8),

                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.people_outline_rounded,
                              iconColor: colorScheme.secondary,
                              iconBgColor: colorScheme.secondaryContainer,
                              title: 'Audience Viewers',
                              subtitle:
                                  'See members who recently viewed your post',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                _navigateToRecentViewers(context, post.post);
                              },
                            ),
                            const SizedBox(height: 8),
                          ] else ...[
                            _buildActionTile(
                              context: sheetContext,
                              icon: Icons.electric_bolt_rounded,
                              iconColor: const Color(0xFF00F0FF),
                              iconBgColor: const Color(
                                0xFF00F0FF,
                              ).withValues(alpha: 0.15),
                              title: 'Post Pulse & Virality Telemetry',
                              subtitle:
                                  'View velocity timeline, virality score & audience metrics',
                              badge: 'PULSE',
                              onTap: () {
                                Navigator.pop(sheetContext);
                                PublicPostTelemetryBottomSheet.show(
                                  context: context,
                                  postId: post.post.id,
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                          ],

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.send_rounded,
                            iconColor: colorScheme.primary,
                            iconBgColor: colorScheme.primaryContainer,
                            title: 'Send via Direct Message',
                            subtitle:
                                'Share privately with individuals or group chats',
                            badge: 'CHAT',
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _navigateToDirectMessage(context, post);
                            },
                          ),
                          const SizedBox(height: 8),

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.link_rounded,
                            iconColor: colorScheme.secondary,
                            iconBgColor: colorScheme.secondaryContainer,
                            title: 'Copy Post Link',
                            subtitle: 'Copy shareable URL to your clipboard',
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _copyPostLink(context, post.post.id);
                            },
                          ),
                          const SizedBox(height: 8),

                          _buildActionTile(
                            context: sheetContext,
                            icon: Icons.ios_share_rounded,
                            iconColor: colorScheme.tertiary,
                            iconBgColor: colorScheme.tertiaryContainer,
                            title: 'Share to Other Apps',
                            subtitle:
                                'Send to WhatsApp, Instagram, Telegram or system share',
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _shareToExternal(context, post);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildActionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    String? badge,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.6),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurface,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badge,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                                color: colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static void _navigateToDirectMessage(
    BuildContext context,
    FeedPost post,
  ) async {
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
          postProvider.incrementPostShare(postId: post.post.id);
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
    await Clipboard.setData(ClipboardData(text: AppLinks.postUrl(postId)));
    if (context.mounted) {
      try {
        context.read<PostProvider>().incrementPostShare(postId: postId);
      } catch (_) {}
      AppSnackbar.success('Link copied to clipboard');
    }
  }

  static Future<void> _shareToExternal(
    BuildContext context,
    FeedPost post,
  ) async {
    final message = AppLinks.postShareMessage(
      postId: post.post.id,
      caption: post.post.caption,
      authorName: post.displayName ?? post.username,
    );
    try {
      final result = await SharePlus.instance.share(ShareParams(text: message));
      if (result.status != ShareResultStatus.dismissed && context.mounted) {
        try {
          context.read<PostProvider>().incrementPostShare(postId: post.post.id);
        } catch (_) {}
      }
    } catch (_) {
      if (context.mounted) {
        AppSnackbar.error('Could not share post');
      }
    }
  }

  static void _navigateToAnalytics(BuildContext context, PostModel post) {
    PostAnalyticsBottomSheet.show(
      context: context,
      postId: post.id,
      postOwnerId: post.userId,
      currentUserId: Supabase.instance.client.auth.currentUser?.id ?? '',
      post: post,
    );
  }

  static void _navigateToRecentViewers(BuildContext context, PostModel post) {
    RecentViewersBottomSheet.show(
      context: context,
      postId: post.id,
      postOwnerId: post.userId,
      currentUserId: Supabase.instance.client.auth.currentUser?.id ?? '',
    );
  }
}
