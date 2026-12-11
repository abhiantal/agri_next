import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../../../features/chats/model/chat_model.dart';
import '../../../features/chats/widgets/common/user_avatar_cached.dart';

/// Modal bottom sheet showcasing promoted communities on a user's profile.
class PromotedCommunitiesBottomSheet extends StatefulWidget {
  final List<String> communityIds;

  const PromotedCommunitiesBottomSheet({super.key, required this.communityIds});

  /// Static helper to display the Promoted Communities bottom sheet.
  static Future<void> show(
    BuildContext context, {
    required List<String> communityIds,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) =>
          PromotedCommunitiesBottomSheet(communityIds: communityIds),
    );
  }

  @override
  State<PromotedCommunitiesBottomSheet> createState() =>
      _PromotedCommunitiesBottomSheetState();
}

class _PromotedCommunitiesBottomSheetState
    extends State<PromotedCommunitiesBottomSheet> {
  final Map<String, Future<ChatModel?>> _communityFutures = {};

  @override
  void initState() {
    super.initState();
    _primeFutures();
  }

  @override
  void didUpdateWidget(covariant PromotedCommunitiesBottomSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.communityIds != widget.communityIds) {
      _primeFutures();
    }
  }

  void _primeFutures() {
    final chatProvider = context.read<ChatProvider>();
    for (final id in widget.communityIds) {
      _communityFutures.putIfAbsent(id, () => chatProvider.getChatById(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final communityIds = widget.communityIds;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Material(
        color: colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Standard Header
              StandardBottomSheetHeader(
                title: 'Promoted Communities',
                subtitle:
                    '${communityIds.length} community hubs featured by creator',
                icon: Icons.hub_rounded,
                showDragHandle: true,
                showDivider: true,
              ),

              const SizedBox(height: 16),

              // Horizontal community cards
              SizedBox(
                height: 220,
                child: communityIds.isEmpty
                    ? Center(
                        child: Text(
                          'No communities featured yet',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: communityIds.length,
                        itemBuilder: (context, index) {
                          final communityId = communityIds[index];
                          return FutureBuilder<ChatModel?>(
                            future:
                                _communityFutures[communityId] ??
                                context.read<ChatProvider>().getChatById(
                                  communityId,
                                ),
                            builder: (context, snapshot) {
                              if (snapshot.hasError) {
                                return const SizedBox.shrink();
                              }
                              if (snapshot.connectionState ==
                                  ConnectionState.waiting) {
                                return Container(
                                  width: 160,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Center(
                                    child: FuturisticLoadingIndicator(),
                                  ),
                                );
                              }
                              final community = snapshot.data;
                              if (community == null) {
                                return const SizedBox.shrink();
                              }

                              return _buildCommunityCard(
                                context,
                                theme,
                                community,
                              );
                            },
                          );
                        },
                      ),
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommunityCard(
    BuildContext context,
    ThemeData theme,
    ChatModel chat,
  ) {
    final colorScheme = theme.colorScheme;

    return GestureDetector(
      onTap: () async {
        final connectivity = await Connectivity().checkConnectivity();
        if (!connectivity.any((r) => r != ConnectivityResult.none)) {
          HapticFeedback.heavyImpact();
          AppSnackbar.warning(
            'Offline Mode',
            description:
                'Please connect to the internet to preview community hubs.',
          );
          return;
        }

        if (!context.mounted) return;
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
        context.pushNamed(
          'communityPreviewScreen',
          pathParameters: {'communityId': chat.id},
          extra: chat,
        );
      },
      child: Container(
        width: 160,
        margin: const EdgeInsets.symmetric(horizontal: 8),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colorScheme.outlineVariant.withAlpha((255 * 0.5).toInt()),
          ),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withAlpha((255 * 0.05).toInt()),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Banner / Avatar area
            Expanded(
              flex: 3,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (chat.banner != null && chat.banner!.isNotEmpty)
                    ResolvedMediaWidget(
                      pathOrUrl: chat.banner!,
                      bucket: MediaBucket.chatMedia,
                      builder: (resolvedUrl, isLocal) {
                        return Image(
                          image: isLocal
                              ? FileImage(File(resolvedUrl)) as ImageProvider
                              : CachedNetworkImageProvider(resolvedUrl),
                          fit: BoxFit.cover,
                        );
                      },
                      loadingBuilder: () =>
                          const Center(child: FuturisticLoadingIndicator()),
                      errorBuilder: () => Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              colorScheme.primaryContainer,
                              colorScheme.surfaceContainerHighest,
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            colorScheme.primaryContainer,
                            colorScheme.surfaceContainerHighest,
                          ],
                        ),
                      ),
                    ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withAlpha((255 * 0.7).toInt()),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: UserAvatarCached(
                      imageUrl: chat.avatar,
                      name: chat.displayName,
                      size: 36,
                    ),
                  ),
                ],
              ),
            ),
            // Info area
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      chat.displayName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const Spacer(),
                    Text(
                      '${chat.totalMembers} members',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
