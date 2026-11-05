import 'dart:ui';
import 'package:agri_next/core/services/media_service_extensions.dart';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart'
    hide AppSnackbar, FuturisticLoadingIndicator, FuturisticLinearLoadingIndicator, logE;
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/error_handler.dart';
import '../../../../widgets/futuristic_loading_indicator.dart';
import '../../model/chat_model.dart';
import '../../providers/chat_provider.dart';
import '../../repositories/chat_repository.dart';
import '../../widgets/common/user_avatar_cached.dart';
import '../invites/qr_code_screen.dart';

class CommunityPreviewScreen extends StatefulWidget {
  final ChatModel? community;
  final String? communityId;

  const CommunityPreviewScreen({super.key, this.community, this.communityId});

  @override
  State<CommunityPreviewScreen> createState() => _CommunityPreviewScreenState();
}

class _CommunityPreviewScreenState extends State<CommunityPreviewScreen> {
  bool _isLoading = true;
  bool _isJoining = false;
  bool _isMember = false;
  bool _isAdmin = false;
  ChatModel? _community;
  List<Map<String, dynamic>> _admins = [];
  List<Map<String, dynamic>> _milestones = [];

  String get _effectiveId => widget.community?.id ?? widget.communityId ?? '';

  @override
  void initState() {
    super.initState();
    _loadCommunityData();
  }

  Future<void> _loadCommunityData() async {
    try {
      setState(() => _isLoading = true);
      final chatProvider = context.read<ChatProvider>();
      final chatRepo = context.read<ChatRepository>();

      ChatModel? target = widget.community;
      if (target == null && _effectiveId.isNotEmpty) {
        target = await chatProvider.getChatById(_effectiveId);
      }

      bool isMember = false;
      bool isAdmin = false;
      List<Map<String, dynamic>> adminsList = [];

      if (target != null) {
        try {
          final members = await chatRepo.getChatMembers(target.id);
          final currentUserId = chatRepo.currentUserId;
          final myMember = members
              .where((m) => m['user_id'] == currentUserId)
              .firstOrNull;
          isMember = myMember != null;
          final role = myMember?['role']?.toString();
          isAdmin = role == 'admin' || target.createdBy == currentUserId;
          adminsList = members
              .where((m) => m['role']?.toString() == 'admin')
              .toList();
        } catch (_) {
          isMember = target.myRole != null;
        }

        final rawMilestones =
            target.metadata['progress_updates'] ??
            target.metadata['milestones'] ??
            [];
        if (rawMilestones is List) {
          _milestones = rawMilestones
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      }

      if (mounted) {
        setState(() {
          _community = target;
          _isMember = isMember;
          _isAdmin = isAdmin;
          _admins = adminsList;
          _isLoading = false;
        });
      }
    } catch (e, st) {
      ErrorHandler.handleError(
        e,
        st,
        'CommunityPreviewScreen.loadCommunityData',
      );
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _canJoin() {
    if (_community == null) return false;
    if (_isMember) return false;

    final whoCanAdd = _community!.whoCanAddMembers;
    final membersCanInvite = _community!.metadata['members_can_invite'] == true;
    final publicJoin = _community!.metadata['public_join'] != false;

    return whoCanAdd == ChatPermission.all || membersCanInvite || publicJoin;
  }

  bool get _canInviteMembers {
    if (_community == null) return false;
    if (_isAdmin) return true;
    try {
      final currentUserId = context.read<ChatRepository>().currentUserId;
      if (currentUserId != null && _community!.createdBy == currentUserId) return true;
    } catch (_) {}

    if (!_isMember) return false;

    final whoCanAdd = _community!.whoCanAddMembers;
    final membersCanInvite = _community!.metadata['members_can_invite'] == true;

    return whoCanAdd == ChatPermission.all || membersCanInvite;
  }

  bool _requiresApproval() {
    if (_community == null) return false;
    return _community!.metadata['require_approval'] == true;
  }

  Future<void> _joinCommunity() async {
    if (_community == null || _isJoining) return;
    setState(() => _isJoining = true);
    HapticFeedback.heavyImpact();

    try {
      final chatProvider = context.read<ChatProvider>();
      final result = await chatProvider.joinCommunity(_community!.id);

      if (result.isSuccess) {
        AppSnackbar.success(
          'Joined ${_community!.name}!',
          description: 'Welcome to the community.',
        );

        if (mounted) {
          setState(() {
            _isMember = true;
            _isJoining = false;
          });
          context.pushReplacementNamed(
            'communityChatScreen',
            pathParameters: {'chatId': _community!.id},
          );
        }
      } else {
        AppSnackbar.error(result.errorMessage ?? 'Failed to join community');
        if (mounted) setState(() => _isJoining = false);
      }
    } catch (e, st) {
      ErrorHandler.handleError(e, st, 'CommunityPreviewScreen.joinCommunity');
      if (mounted) setState(() => _isJoining = false);
    }
  }

  Future<void> _requestMembership() async {
    HapticFeedback.mediumImpact();
    AppSnackbar.success(
      'Membership Requested',
      description: 'Your request has been sent to community administrators.',
    );
  }

  void _openQrShare() {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => QrCodeScreen(chatId: _effectiveId, chat: _community),
      ),
    );
  }

  Future<void> _showPostProgressDialog() async {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    double progressPercent = 75;
    String selectedCategory = 'Feature';
    String selectedStatus = 'IN_PROGRESS';

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final colorScheme = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;

        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 24,
                top: 20,
                left: 20,
                right: 20,
              ),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF161922)
                    : theme.colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.rocket_launch_rounded,
                            color: colorScheme.primary,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Post Community Progress',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        labelText: 'Update / Milestone Title',
                        hintText: 'e.g. Flutter SDK v3.0 Release',
                        filled: true,
                        fillColor: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.3),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Short Description',
                        hintText: 'Details regarding this milestone...',
                        filled: true,
                        fillColor: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.3),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedCategory,
                            decoration: InputDecoration(
                              labelText: 'Category',
                              filled: true,
                              fillColor: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.3),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'Feature',
                                child: Text('Feature'),
                              ),
                              DropdownMenuItem(
                                value: 'Release',
                                child: Text('Release'),
                              ),
                              DropdownMenuItem(
                                value: 'Security',
                                child: Text('Security'),
                              ),
                              DropdownMenuItem(
                                value: 'Community',
                                child: Text('Community'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => selectedCategory = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: selectedStatus,
                            decoration: InputDecoration(
                              labelText: 'Status',
                              filled: true,
                              fillColor: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.3),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'IN_PROGRESS',
                                child: Text('In Progress'),
                              ),
                              DropdownMenuItem(
                                value: 'COMPLETED',
                                child: Text('Completed'),
                              ),
                              DropdownMenuItem(
                                value: 'UPCOMING',
                                child: Text('Upcoming'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => selectedStatus = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Progress Percentage: ${progressPercent.toInt()}%',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    Slider(
                      value: progressPercent,
                      min: 0,
                      max: 100,
                      divisions: 20,
                      activeColor: colorScheme.primary,
                      label: '${progressPercent.toInt()}%',
                      onChanged: (val) {
                        setModalState(() => progressPercent = val);
                      },
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton(
                        onPressed: () {
                          if (titleController.text.trim().isEmpty) return;
                          Navigator.pop(ctx, true);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Publish Progress Milestone',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (result == true && _community != null) {
      final newMilestone = {
        'id': DateTime.now().millisecondsSinceEpoch.toString(),
        'title': titleController.text.trim(),
        'description': descController.text.trim(),
        'category': selectedCategory,
        'status': selectedStatus,
        'progress': progressPercent.toInt(),
        'created_at': DateTime.now().toIso8601String(),
      };

      final updatedMilestones = List<Map<String, dynamic>>.from(_milestones)
        ..insert(0, newMilestone);

      setState(() => _milestones = updatedMilestones);

      try {
        if (!mounted) return;
        final chatProvider = context.read<ChatProvider>();
        final meta = Map<String, dynamic>.from(_community!.metadata);
        meta['progress_updates'] = updatedMilestones;

        await chatProvider.updateChatMetadata(_community!.id, meta);

        AppSnackbar.success('Milestone published successfully!');
      } catch (e) {
        AppSnackbar.error('Failed to save milestone to cloud');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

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
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const Center(child: Text('Community not found')),
      );
    }

    final community = _community!;
    final tags = (community.metadata['tags'] as List?)?.cast<String>() ?? [];
    final rules = (community.metadata['rules'] as List?)?.cast<String>() ?? [];
    final categoryName =
        community.metadata['category_name']?.toString() ??
        community.metadata['category_type']?.toString() ??
        'Community Hub';
    final isPrivate = community.visibility == ChatVisibility.private;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ─── FUTURISTIC SLIVER APP BAR WITH GLASS HERO CARD ───
          _buildFuturisticSliverAppBar(
            theme,
            colorScheme,
            community,
            isDark,
            categoryName,
            isPrivate,
          ),

          // ─── MAIN BODY CONTENT ───
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Dynamic Join / Chat Action Bar
                  _buildJoinActionBar(theme, colorScheme),
                  const SizedBox(height: 24),

                  // Cyber Key Metrics
                  _buildCyberMetricsMatrix(theme, colorScheme),
                  const SizedBox(height: 24),

                  // Description
                  if (community.description != null &&
                      community.description!.isNotEmpty) ...[
                    _buildSectionHeader(
                      theme,
                      colorScheme,
                      'About & Purpose',
                      Icons.info_outline_rounded,
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                      child: Text(
                        community.description!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.5,
                          fontSize: 13.5,
                          color: colorScheme.onSurface.withValues(alpha: 0.9),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Futuristic Community Roadmap & Progress Updates
                  _buildProgressRoadmapSection(theme, colorScheme),
                  const SizedBox(height: 24),

                  // Tags & Focus Topics
                  if (tags.isNotEmpty) ...[
                    _buildTagsSection(theme, colorScheme, tags),
                    const SizedBox(height: 24),
                  ],

                  // Community Rules & Guidelines
                  if (rules.isNotEmpty) ...[
                    _buildRulesSection(theme, colorScheme, rules),
                    const SizedBox(height: 24),
                  ],

                  // Community Leadership / Admins
                  if (_admins.isNotEmpty) ...[
                    _buildAdminsRoster(theme, colorScheme),
                    const SizedBox(height: 24),
                  ],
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
    ChatModel community,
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
        if (_isAdmin)
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: _buildGlassIconButton(
              icon: Icons.post_add_rounded,
              tooltip: 'Post Update',
              onTap: _showPostProgressDialog,
            ),
          ),
        if (_canInviteMembers)
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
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
            // Banner Image
            if (community.banner != null && community.banner!.isNotEmpty)
              ResolvedMediaWidget(
                pathOrUrl: community.banner!,
                bucket: AppMediaBuckets.bucketMedia,
                builder: (resolvedUrl, isLocal) {
                  return Image(
                    image: isLocal
                        ? FileImage(File(resolvedUrl)) as ImageProvider
                        : CachedNetworkImageProvider(resolvedUrl),
                    fit: BoxFit.cover,
                  );
                },
                loadingBuilder: () =>
                    Container(color: colorScheme.surfaceContainerHighest),
                errorBuilder: () => _buildDefaultBanner(colorScheme),
              )
            else
              _buildDefaultBanner(colorScheme),

            // Ambient Darkness & Multi-layer Gradient Overlay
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
                community,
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

  Widget _buildDefaultBanner(ColorScheme colorScheme) {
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
    ChatModel community,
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
                    imageUrl: community.avatar,
                    name: community.displayName,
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
                            community.displayName,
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
                        if (community.metadata['is_verified'] == true) ...[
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
                                '${community.totalMembers} Members',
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

  Widget _buildSectionHeader(
    ThemeData theme,
    ColorScheme colorScheme,
    String title,
    IconData icon,
  ) {
    return Row(
      children: [
        Icon(icon, size: 17, color: colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  Widget _buildCyberMetricsMatrix(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildMetricItem(
            icon: Icons.people_alt_rounded,
            color: colorScheme.primary,
            label: 'Members',
            value: '${_community?.totalMembers ?? 0}',
          ),
          _buildDivider(colorScheme),
          _buildMetricItem(
            icon: Icons.auto_graph_rounded,
            color: colorScheme.secondary,
            label: 'Milestones',
            value: '${_milestones.length}',
          ),
          _buildDivider(colorScheme),
          _buildMetricItem(
            icon: _canJoin()
                ? Icons.lock_open_rounded
                : Icons.lock_outline_rounded,
            color: _canJoin() ? Colors.greenAccent : Colors.orangeAccent,
            label: 'Access',
            value: _requiresApproval()
                ? 'Approval'
                : (_canJoin() ? 'Open' : 'Invite Only'),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider(ColorScheme colorScheme) {
    return Container(
      width: 1,
      height: 28,
      color: colorScheme.outlineVariant.withValues(alpha: 0.3),
    );
  }

  Widget _buildMetricItem({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Column(
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressRoadmapSection(
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionHeader(
              theme,
              colorScheme,
              'Roadmap & Milestones',
              Icons.rocket_launch_rounded,
            ),
            if (_isAdmin)
              GestureDetector(
                onTap: _showPostProgressDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.add, size: 13, color: colorScheme.primary),
                      const SizedBox(width: 4),
                      Text(
                        'Update',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_milestones.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.explore_outlined,
                  color: colorScheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _isAdmin
                        ? 'No milestones published yet. Tap "+ Update" to share progress!'
                        : 'No public progress updates posted yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ..._milestones.map((m) => _buildMilestoneCard(theme, colorScheme, m)),
      ],
    );
  }

  Widget _buildMilestoneCard(
    ThemeData theme,
    ColorScheme colorScheme,
    Map<String, dynamic> item,
  ) {
    final title = item['title'] ?? 'Milestone';
    final desc = item['description'] ?? '';
    final category = item['category'] ?? 'Feature';
    final status = item['status'] ?? 'IN_PROGRESS';
    final progress = (item['progress'] as num?)?.toInt() ?? 50;

    Color statusColor = colorScheme.primary;
    if (status == 'COMPLETED') statusColor = Colors.greenAccent.shade400;
    if (status == 'UPCOMING') statusColor = Colors.amberAccent;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  category.toUpperCase(),
                  style: TextStyle(
                    color: colorScheme.primary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  status.replaceAll('_', ' '),
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          ),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              desc,
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Progress: $progress%',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FuturisticLinearLoadingIndicator(
            value: progress / 100.0,
            backgroundColor: colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.6,
            ),
            color: statusColor,
            minHeight: 5,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }

  Widget _buildTagsSection(
    ThemeData theme,
    ColorScheme colorScheme,
    List<String> tags,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          theme,
          colorScheme,
          'Topics & Focus',
          Icons.tag_rounded,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: tags.map((tag) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                '#$tag',
                style: TextStyle(
                  color: colorScheme.primary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildRulesSection(
    ThemeData theme,
    ColorScheme colorScheme,
    List<String> rules,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          theme,
          colorScheme,
          'Community Guidelines',
          Icons.gavel_rounded,
        ),
        const SizedBox(height: 10),
        ...rules.asMap().entries.map((entry) {
          final idx = entry.key + 1;
          final rule = entry.value;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$idx',
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    rule,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: colorScheme.onSurface.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildAdminsRoster(ThemeData theme, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(
          theme,
          colorScheme,
          'Leadership & Moderators',
          Icons.shield_rounded,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 68,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: _admins.length,
            itemBuilder: (context, i) {
              final admin = _admins[i];
              final name =
                  admin['display_name'] ?? admin['username'] ?? 'Admin';
              final avatarUrl = admin['profile_url']?.toString();

              return Container(
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    UserAvatarCached(imageUrl: avatarUrl, name: name, size: 34),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                        Text(
                          'Admin',
                          style: TextStyle(
                            color: colorScheme.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildJoinActionBar(ThemeData theme, ColorScheme colorScheme) {
    return _isMember
        ? Container(
            width: double.infinity,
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
              onPressed: () {
                context.pushReplacementNamed(
                  'communityChatScreen',
                  pathParameters: {'chatId': _community!.id},
                );
              },
              icon: const Icon(Icons.forum_rounded, size: 18),
              label: const Text(
                'Open Community Hub',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          )
        : (!_canJoin()
              ? Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.orange.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.lock_rounded,
                        color: Colors.orangeAccent,
                        size: 16,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Invite Only • Contact an Admin to Join',
                        style: TextStyle(
                          color: Colors.orangeAccent,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                )
              : (_requiresApproval()
                    ? SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: _requestMembership,
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: const Text(
                            'Request Membership Access',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.secondary,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      )
                    : Container(
                        width: double.infinity,
                        height: 48,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: colorScheme.primary.withValues(
                                alpha: 0.35,
                              ),
                              blurRadius: 14,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: FilledButton.icon(
                          onPressed: _isJoining ? null : _joinCommunity,
                          icon: _isJoining
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: FuturisticLoadingIndicator(
                                    radius: 8,
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.rocket_launch_rounded,
                                  size: 18,
                                ),
                          label: Text(
                            _isJoining
                                ? 'Joining Community...'
                                : 'Instant Join Community',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.primary,
                            foregroundColor: colorScheme.onPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      )));
  }
}
