import 'dart:async';
import 'dart:ui';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import '../../../../../widgets/futuristic_loading_indicator.dart';
import '../../../../../user_profile/create_edit_profile/profile_provider.dart';
import '../../../../../user_profile/create_edit_profile/profile_models.dart';
import '../../../widgets/common/user_avatar_cached.dart';
import '../../../providers/chat_provider.dart';
import '../../../providers/chat_message_provider.dart';
import '../../../model/chat_model.dart';
import '../../../model/chat_member_model.dart';
import '../../../repositories/chat_repository.dart';
import '../../../repositories/chat_member_repository.dart';
import '../../moderation/blocked_users_screen.dart';
import '../../moderation/moderation_queue_screen.dart';
import '../../moderation/reported_content_screen.dart';
import '../../../widgets/moderation/admin_chat_exit_handler.dart';

class CommunityDetailScreen extends StatefulWidget {
  final String communityId;

  const CommunityDetailScreen({super.key, required this.communityId});

  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen>
    with SingleTickerProviderStateMixin {
  bool _isLoading = true;
  ChatModel? _community;
  List<Map<String, dynamic>> _members = [];
  bool _isAdmin = false;
  bool _isMember = false;
  String? _resolvedBannerUrl;
  StreamSubscription<List<ChatMemberModel>>? _membersSub;

  late AnimationController _gradientAnimController;

  @override
  void initState() {
    super.initState();
    _gradientAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );
    _loadData();
    _subscribeToMembers();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_gradientAnimController.isAnimating) {
        _gradientAnimController.stop();
      }
    } else if (!_gradientAnimController.isAnimating) {
      _gradientAnimController.repeat(reverse: true);
    }
  }

  void _subscribeToMembers() {
    _membersSub?.cancel();
    _membersSub = ChatMemberRepository()
        .watchChatMembers(widget.communityId)
        .listen((models) {
          if (!mounted) return;
          if (models.isNotEmpty) {
            setState(() {
              _members = models
                  .map(
                    (m) => {
                      'user_id': m.userId,
                      'role': m.role.name,
                      'is_active': m.isActive ? 1 : 0,
                      'joined_at': m.joinedAt.toIso8601String(),
                      'user_profiles': {
                        'username': m.username,
                        'display_name': m.fullName,
                        'profile_url': m.avatarUrl,
                      },
                    },
                  )
                  .toList();
              final currentUserId =
                  Supabase.instance.client.auth.currentUser?.id;
              _isMember = models.any(
                (m) => m.userId == currentUserId && m.isActive,
              );
              _isAdmin = models.any(
                (m) =>
                    m.userId == currentUserId && m.role.isAdmin && m.isActive,
              );
            });
          }
        });
  }

  @override
  void dispose() {
    _membersSub?.cancel();
    _gradientAnimController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final chatProvider = context.read<ChatProvider>();
      final repo = context.read<ChatRepository>();
      final msgProvider = context.read<ChatMessageProvider>();

      var community = await chatProvider.getChatById(widget.communityId);

      if (community == null) {
        try {
          community = chatProvider.chats.firstWhere(
            (c) => c.id == widget.communityId,
          );
        } catch (_) {}
      }
      if (community == null) {
        try {
          if (msgProvider.activeChat?.id == widget.communityId) {
            community = msgProvider.activeChat;
          }
        } catch (_) {}
      }

      var members = await repo.getChatMembers(widget.communityId);
      if (members.length <= 1) {
        try {
          final liveList = await ChatMemberRepository()
              .watchChatMembers(widget.communityId)
              .first;
          if (liveList.length > members.length) {
            members = liveList
                .map(
                  (m) => {
                    'user_id': m.userId,
                    'role': m.role.name,
                    'is_active': m.isActive ? 1 : 0,
                    'joined_at': m.joinedAt.toIso8601String(),
                    'user_profiles': {
                      'username': m.username,
                      'display_name': m.fullName,
                      'profile_url': m.avatarUrl,
                    },
                  },
                )
                .toList();
          }
        } catch (_) {}
      }
      final isAdmin = await repo.isCurrentUserAdmin(widget.communityId);

      String? resolvedBanner;
      if (community != null &&
          community.banner != null &&
          community.banner!.isNotEmpty) {
        resolvedBanner = await UniversalMediaService().getValidAvatarUrl(
          community.banner!,
        );
      }

      if (mounted) {
        setState(() {
          _community = community;
          _members = members;
          _isAdmin = isAdmin;
          _resolvedBannerUrl = resolvedBanner;

          final currentUserId = Supabase.instance.client.auth.currentUser?.id;
          _isMember = members.any((m) => m['user_id'] == currentUserId);
          _isLoading = false;
        });
      }
    } catch (e, st) {
      logE('CommunityDetailScreen.loadData error', error: e, stackTrace: st);
      if (mounted) {
        AppSnackbar.error('Could not load community details.');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _leaveCommunity() async {
    final name = _community?.name ?? 'Community';
    await AdminChatExitHandler.handleLeaveChat(
      context: context,
      chatId: widget.communityId,
      isCommunity: true,
      chatName: name,
    );
  }

  Future<void> _deleteCommunity() async {
    final name = _community?.name ?? 'Community';
    await AdminChatExitHandler.handleDeleteOrDissolveChat(
      context: context,
      chatId: widget.communityId,
      isCommunity: true,
      chatName: name,
    );
  }

  Future<void> _blockCommunity() async {
    HapticFeedback.mediumImpact();
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Block Community'),
            content: const Text(
              'Are you sure you want to block this community? You will be removed and will not see messages from this community.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogCtx, true),
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.error,
                  foregroundColor: colorScheme.onError,
                ),
                child: const Text('Block'),
              ),
            ],
          ),
        ) ??
        false;
    if (confirmed) {
      if (!mounted) return;
      final chatProvider = context.read<ChatProvider>();
      AppSnackbar.loading(title: 'Blocking...');
      try {
        await chatProvider.blockChatById(widget.communityId);
        AppSnackbar.hideLoading();
        AppSnackbar.success('Community blocked');
        if (mounted) Navigator.pop(context);
      } catch (e) {
        AppSnackbar.hideLoading();
        logE('Block community failed', error: e);
        AppSnackbar.error('Failed to block community.');
      }
    }
  }

  bool get _canInviteMembers {
    if (_community == null) return false;
    if (_isAdmin) return true;
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (_community!.createdBy == currentUserId) return true;

    if (!_isMember) return false;

    final whoCanAdd = _community!.whoCanAddMembers;
    final membersCanInvite = _community!.metadata['members_can_invite'] == true;

    return whoCanAdd == ChatPermission.all || membersCanInvite;
  }

  void _openCommunityChat() {
    HapticFeedback.selectionClick();
    Navigator.pop(context);
  }

  void _openQrShare() {
    HapticFeedback.lightImpact();
    context.pushNamed(
      'qrCodeScreen',
      pathParameters: {'chatId': widget.communityId},
      extra: _community,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = colorScheme.primary;
    final secondaryColor = colorScheme.secondary;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          elevation: 0,
          leading: const BackButton(),
          backgroundColor: Colors.transparent,
        ),
        body: const Center(child: FuturisticLoadingIndicator()),
      );
    }

    if (_community == null) {
      return Scaffold(
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(child: Text('Community not found')),
      );
    }

    final categoryName =
        _community!.metadata['category_name']?.toString() ??
        _community!.metadata['category_type']?.toString() ??
        'Community Hub';
    final isPrivate = _community!.visibility == ChatVisibility.private;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ─── Sliver App Bar with Full Banner & Glass Hero Card ───
          _buildFuturisticSliverAppBar(
            theme,
            colorScheme,
            isDark,
            categoryName,
            isPrivate,
          ),

          // ─── Main Content ───
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Action Buttons Row
                  _buildActionsRow(theme, colorScheme, isDark),
                  const SizedBox(height: 24),

                  // About & Objective Section
                  _buildCyberHeader('About & Objective', primaryColor),
                  const SizedBox(height: 10),
                  _buildObjectiveCard(
                    theme,
                    colorScheme,
                    isDark,
                    categoryName,
                    isPrivate,
                  ),
                  const SizedBox(height: 24),

                  // Admin Controls (if Admin) or Guidelines & Safety (if Member)
                  if (_isAdmin) ...[
                    _buildCyberHeader('Admin Controls', secondaryColor),
                    const SizedBox(height: 10),
                    _buildAdminSection(primaryColor, secondaryColor, isDark),
                    const SizedBox(height: 24),
                  ] else ...[
                    _buildCyberHeader('Guidelines & Security', secondaryColor),
                    const SizedBox(height: 10),
                    _buildMemberSecuritySection(
                      primaryColor,
                      secondaryColor,
                      isDark,
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Promote on Profile Toggle
                  if (_isMember) ...[
                    _buildPromoteToggle(theme, primaryColor),
                    const SizedBox(height: 24),
                  ],

                  // Members Preview Section
                  _buildCyberHeader(
                    'Members (${_members.length})',
                    colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  _buildMembersPreviewCard(
                    primaryColor,
                    secondaryColor,
                    isDark,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFuturisticSliverAppBar(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
    String categoryName,
    bool isPrivate,
  ) {
    return SliverAppBar(
      expandedHeight: 280,
      pinned: true,
      stretch: true,
      backgroundColor: theme.scaffoldBackgroundColor,
      elevation: 0,
      leading: Padding(
        padding: const EdgeInsets.all(8.0),
        child: _buildGlassIconButton(
          icon: Icons.arrow_back_rounded,
          onTap: () => Navigator.pop(context),
        ),
      ),
      actions: [
        if (_canInviteMembers)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: _buildGlassIconButton(
              icon: Icons.qr_code_rounded,
              tooltip: 'Invite & QR Code',
              onTap: _openQrShare,
            ),
          ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [
          StretchMode.zoomBackground,
          StretchMode.blurBackground,
        ],
        background: Stack(
          fit: StackFit.expand,
          children: [
            // Banner Media or Gradient Fallback
            if (_resolvedBannerUrl != null && _resolvedBannerUrl!.isNotEmpty)
              _resolvedBannerUrl!.startsWith('http')
                  ? CachedNetworkImage(
                      imageUrl: _resolvedBannerUrl!,
                      fit: BoxFit.cover,
                      placeholder: (ctx, url) =>
                          Container(color: colorScheme.surfaceContainerHighest),
                      errorWidget: (ctx, url, err) =>
                          _buildBannerFallback(colorScheme),
                    )
                  : Image.file(File(_resolvedBannerUrl!), fit: BoxFit.cover)
            else if (_community?.banner != null &&
                _community!.banner!.isNotEmpty)
              ResolvedMediaWidget(
                pathOrUrl: _community!.banner!,
                bucket: MediaBucket.chatMedia,
                builder: (url, isLocal) {
                  return Image(
                    image: isLocal
                        ? FileImage(File(url)) as ImageProvider
                        : CachedNetworkImageProvider(url),
                    fit: BoxFit.cover,
                  );
                },
                loadingBuilder: () =>
                    Container(color: colorScheme.surfaceContainerHighest),
                errorBuilder: () => _buildBannerFallback(colorScheme),
              )
            else
              _buildBannerFallback(colorScheme),

            // Deep Gradient Overlay
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.55),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.65),
                    theme.scaffoldBackgroundColor,
                  ],
                  stops: const [0.0, 0.35, 0.75, 1.0],
                ),
              ),
            ),

            // Transparent Frosted Glass Hero Card
            Positioned(
              left: 16,
              right: 16,
              bottom: 12,
              child: _buildHeroIdentityCard(
                theme,
                colorScheme,
                categoryName,
                isPrivate,
                isDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGlassIconButton({
    required IconData icon,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
              width: 0.8,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerFallback(ColorScheme colorScheme) {
    return Image.asset(
      'assets/community/default_community_background.png',
      fit: BoxFit.cover,
      errorBuilder: (ctx, err, stack) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colorScheme.primary.withValues(alpha: 0.5),
              colorScheme.tertiary.withValues(alpha: 0.35),
              colorScheme.surface,
            ],
          ),
        ),
        child: Center(
          child: Icon(
            Icons.groups_3_rounded,
            size: 48,
            color: Colors.white.withValues(alpha: 0.25),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroIdentityCard(
    ThemeData theme,
    ColorScheme colorScheme,
    String categoryName,
    bool isPrivate,
    bool isDark,
  ) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: (isDark ? Colors.black : colorScheme.surface).withValues(
              alpha: isDark ? 0.45 : 0.65,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: Colors.white.withValues(alpha: isDark ? 0.2 : 0.4),
              width: 1.1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar with glowing border
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [colorScheme.primary, colorScheme.tertiary],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.4),
                      blurRadius: 10,
                    ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark ? Colors.black : Colors.white,
                      width: 2,
                    ),
                  ),
                  child: UserAvatarCached(
                    imageUrl: _community!.avatar,
                    name: _community!.name ?? 'Community',
                    size: 54,
                    isGroup: true,
                    isCommunity: true,
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Name & Metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _community!.name ?? 'Community',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.3,
                              color: isDark
                                  ? Colors.white
                                  : colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_community!.metadata['is_verified'] == true) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified_rounded,
                            color: colorScheme.primary,
                            size: 17,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),

                    // Pill badges row
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colorScheme.primary.withValues(
                                alpha: 0.35,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.people_alt_rounded,
                                size: 11,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 3.5),
                              Text(
                                '${_members.length} Members',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: isPrivate
                                ? Colors.redAccent.withValues(alpha: 0.18)
                                : Colors.greenAccent.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isPrivate
                                  ? Colors.redAccent.withValues(alpha: 0.4)
                                  : Colors.greenAccent.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 5,
                                height: 5,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isPrivate
                                      ? Colors.redAccent
                                      : Colors.greenAccent.shade400,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isPrivate ? 'PRIVATE' : 'ACTIVE HUB',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: isPrivate
                                      ? Colors.redAccent
                                      : Colors.greenAccent.shade400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionsRow(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Row(
      children: [
        // Primary Action: Open Chat
        Expanded(
          flex: 3,
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: FilledButton.icon(
              onPressed: _openCommunityChat,
              icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
              label: const Text(
                'Enter Community Chat',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),

        if (_canInviteMembers) ...[
          // QR Code & Invite
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: IconButton(
              icon: Icon(
                Icons.qr_code_rounded,
                color: colorScheme.primary,
                size: 20,
              ),
              tooltip: 'Invite via QR Code',
              onPressed: _openQrShare,
            ),
          ),
          const SizedBox(width: 8),
        ],

        // Leave Action
        Container(
          height: 48,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: Colors.orangeAccent.withValues(alpha: 0.4),
            ),
          ),
          child: IconButton(
            icon: const Icon(
              Icons.exit_to_app_rounded,
              color: Colors.orangeAccent,
              size: 20,
            ),
            tooltip: 'Leave Community',
            onPressed: _leaveCommunity,
          ),
        ),
        const SizedBox(width: 8),

        // Block Action
        Container(
          height: 48,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
          ),
          child: IconButton(
            icon: const Icon(
              Icons.block_rounded,
              color: Colors.redAccent,
              size: 20,
            ),
            tooltip: 'Block Community',
            onPressed: _blockCommunity,
          ),
        ),
      ],
    );
  }

  Widget _buildCyberHeader(String title, Color color) {
    return Row(
      children: [
        Container(
          width: 3.5,
          height: 15,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
            boxShadow: [
              BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildObjectiveCard(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
    String categoryName,
    bool isPrivate,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.category_rounded,
                color: colorScheme.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                categoryName,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ],
          ),
          if (_community!.description != null &&
              _community!.description!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              _community!.description!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.45,
                fontSize: 13.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAdminSection(
    Color primaryColor,
    Color secondaryColor,
    bool isDark,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            Icons.policy_rounded,
            'Reported Content & Violations',
            colorScheme.tertiary,
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    ReportedContentScreen(communityId: widget.communityId),
              ),
            ),
          ),
          _buildDivider(colorScheme),
          _buildSettingsTile(
            Icons.shield_rounded,
            'AI Sentinel Moderation',
            primaryColor,
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    ModerationQueueScreen(communityId: widget.communityId),
              ),
            ),
          ),
          _buildDivider(colorScheme),
          _buildSettingsTile(
            Icons.block_rounded,
            'Banned Users',
            Colors.redAccent,
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlockedUsersScreen(
                  chatId: widget.communityId,
                  isCommunity: true,
                ),
              ),
            ),
          ),
          _buildDivider(colorScheme),
          _buildSettingsTile(
            Icons.settings_suggest_rounded,
            'Permissions',
            secondaryColor,
            () => context.pushNamed(
              'communityRulesPage',
              pathParameters: {'communityId': widget.communityId},
            ),
          ),
          _buildDivider(colorScheme),
          _buildSettingsTile(
            Icons.delete_forever_rounded,
            'Delete & Dissolve Community',
            Colors.redAccent,
            _deleteCommunity,
          ),
        ],
      ),
    );
  }

  Widget _buildMemberSecuritySection(
    Color primaryColor,
    Color secondaryColor,
    bool isDark,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            Icons.settings_suggest_rounded,
            'Community Guidelines & Permissions',
            secondaryColor,
            () => context.pushNamed(
              'communityRulesPage',
              pathParameters: {'communityId': widget.communityId},
            ),
          ),
          _buildDivider(colorScheme),
          _buildSettingsTile(
            Icons.block_rounded,
            'Banned Users List',
            Colors.redAccent,
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => BlockedUsersScreen(
                  chatId: widget.communityId,
                  isCommunity: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsTile(
    IconData icon,
    String title,
    Color color,
    VoidCallback onTap,
  ) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          size: 20,
        ),
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
      ),
    );
  }

  Widget _buildDivider(ColorScheme colorScheme) {
    return Divider(
      height: 1,
      thickness: 0.7,
      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
      indent: 16,
      endIndent: 16,
    );
  }

  Widget _buildMembersPreviewCard(
    Color primaryColor,
    Color secondaryColor,
    bool isDark,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            await context.pushNamed(
              'chatMembersScreen',
              pathParameters: {'chatId': widget.communityId},
            );
            if (mounted) {
              _loadData();
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                SizedBox(
                  height: 38,
                  width: (_members.take(4).length * 26.0 + 12).clamp(
                    38.0,
                    130.0,
                  ),
                  child: Stack(
                    children: [
                      for (int i = 0; i < _members.take(4).length; i++)
                        Positioned(
                          left: i * 24.0,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Theme.of(
                                  context,
                                ).scaffoldBackgroundColor,
                                width: 2,
                              ),
                            ),
                            child: UserAvatarCached(
                              imageUrl:
                                  (_members[i]['user_profiles']
                                      as Map<String, dynamic>?)?['profile_url'],
                              name:
                                  (_members[i]['user_profiles']
                                      as Map<
                                        String,
                                        dynamic
                                      >?)?['display_name'] ??
                                  'Member',
                              size: 34,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_members.length} Members',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tap to view, add & manage members',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: primaryColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPromoteToggle(ThemeData theme, Color primaryColor) {
    final profileProvider = context.watch<ProfileProvider>();
    final myProfile = profileProvider.myProfile;
    if (myProfile == null) return const SizedBox.shrink();

    final isPromoted =
        myProfile.promotedCommunityIds?.contains(widget.communityId) ?? false;

    return Container(
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryColor.withValues(alpha: 0.25)),
      ),
      child: Material(
        color: Colors.transparent,
        child: SwitchListTile(
          title: const Text(
            'Promote on Profile',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: const Text(
            'Showcase this community on your profile page',
            style: TextStyle(fontSize: 11.5),
          ),
          value: isPromoted,
          activeThumbColor: primaryColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          onChanged: (val) async {
            final currentIds = List<String>.from(
              myProfile.promotedCommunityIds ?? [],
            );
            if (val) {
              if (!currentIds.contains(widget.communityId)) {
                currentIds.add(widget.communityId);
              }
            } else {
              currentIds.remove(widget.communityId);
            }
            final updatedProfile = myProfile.copyWith(
              promotedCommunityIds: currentIds,
            );

            try {
              await profileProvider.updateProfile(
                ProfileUpdateDto.fromProfile(updatedProfile),
              );
              AppSnackbar.success(
                val ? 'Community promoted' : 'Community removed from profile',
              );
            } catch (e) {
              AppSnackbar.error('Failed to update profile');
            }
          },
        ),
      ),
    );
  }
}
