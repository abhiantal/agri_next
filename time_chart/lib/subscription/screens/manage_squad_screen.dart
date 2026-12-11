// ============================================================
// FILE: lib/subscription/widgets/manage_squad_screen.dart
// PURPOSE: Dedicated, ultra-premium screen to manage the 4-Account
//          Squad (Family Pack) plan. Shows all 4 slots, 6-digit
//          code sharing, live user search, and slot management.
// ============================================================

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/futuristic_loading_indicator.dart';
import '../services/squad_service.dart';
import '../bottom_sheets/add_squad_member_bottom_sheet.dart';
import '../widgets/join_squad_card.dart';
import 'subscription_plan_screen.dart';
import '../../core/constants/app_links.dart';

class ManageSquadScreen extends StatefulWidget {
  final String? initialInviteCode;

  const ManageSquadScreen({super.key, this.initialInviteCode});

  static Route<void> route({String? initialInviteCode}) {
    return PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black.withValues(alpha: 0.5),
      pageBuilder: (context, _, _) =>
          ManageSquadScreen(initialInviteCode: initialInviteCode),
      transitionsBuilder: (context, animation, _, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    );
  }

  @override
  State<ManageSquadScreen> createState() => _ManageSquadScreenState();
}

// Backward-compatibility alias
typedef ManageStudySquadScreen = ManageSquadScreen;

class _ManageSquadScreenState extends State<ManageSquadScreen> {
  final SquadService _squadService = SquadService();
  bool _isLoading = true;
  Squad? _squad;
  bool _isCopied = false;

  static const Color _bgDark = Color(0xFF070A13);
  static const Color _purple = Color(0xFF7C3AED);
  static const Color _purpleLight = Color(0xFFA78BFA);
  static const Color _gold = Color(0xFFF59E0B);
  static const Color _emerald = Color(0xFF10B981);

  String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadSquad();
    if (widget.initialInviteCode != null &&
        widget.initialInviteCode!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showJoinSquadModal();
      });
    }
  }

  Future<void> _loadSquad() async {
    setState(() => _isLoading = true);
    try {
      final profile =
          context.read<ProfileProvider>().currentProfile ??
          context.read<ProfileProvider>().myProfile;

      await _squadService.clearAllSquadCaches();

      final authUserId = _safeCurrentUserId();
      final currentUserId = (authUserId != null && authUserId.isNotEmpty)
          ? authUserId
          : (profile?.userId ?? profile?.id ?? '');

      final squad = await _squadService.getSquadForUser(currentUserId);

      if (mounted) {
        setState(() {
          _squad = squad;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _copyInviteCode(String code) {
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: code));
    setState(() => _isCopied = true);
    AppSnackbar.success(
      'Squad Code Copied!',
      description:
          'Share $code with family or friends to join your 4 accounts.',
    );
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _isCopied = false);
    });
  }

  Future<void> _shareInvite(String code) async {
    HapticFeedback.mediumImpact();
    final shareText = AppLinks.squadInviteMessage(
      squadCode: code,
      squadName: _squad?.ownerName,
    );
    try {
      // ignore: deprecated_member_use
      await Share.share(shareText, subject: 'Join my Time Chart Squad!');
    } catch (_) {
      Clipboard.setData(ClipboardData(text: shareText));
      AppSnackbar.success('Invite message copied to clipboard!');
    }
  }

  Future<void> _handleRemoveMember(SquadMember member) async {
    if (_squad == null) return;
    final profile =
        context.read<ProfileProvider>().currentProfile ??
        context.read<ProfileProvider>().myProfile;
    final currentUserId =
        _safeCurrentUserId() ?? profile?.userId ?? profile?.id ?? '';
    final isOwner = _squad?.ownerId == currentUserId;

    if (!isOwner) {
      AppSnackbar.warning('Only the Squad Owner can remove members.');
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.3)),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.person_remove_rounded,
                color: Colors.redAccent,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Remove Member?',
                style: TextStyle(
                  color: Theme.of(ctx).colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Remove ${member.name} (@${member.username}) from your Squad?',
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurface,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Their Ultimate access will be revoked immediately and this slot will become available for someone else.',
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Remove Member',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final success = await _squadService.removeMember(
      squad: _squad!,
      memberUserId: member.userId,
      hostUserId: currentUserId,
    );

    if (!mounted) return;
    if (success) {
      AppSnackbar.success(
        'Member Removed',
        description: 'Slot is now available for a new member.',
      );
      _loadSquad();
    } else {
      AppSnackbar.error(
        'Action Failed',
        description: 'Could not remove member. Ensure you are squad host.',
      );
    }
  }

  void _showAddMemberModal(int slotNumber) {
    if (_squad == null) return;

    final profile =
        context.read<ProfileProvider>().currentProfile ??
        context.read<ProfileProvider>().myProfile;
    final currentUserId =
        _safeCurrentUserId() ?? profile?.userId ?? profile?.id ?? '';
    final isOwner = _squad!.ownerId == currentUserId;
    final isPlanActive = !_squad!.isExpired;

    if (!isOwner) {
      AppSnackbar.warning(
        'Owner Only Feature',
        description: 'Only the Squad Owner can invite or add members.',
      );
      return;
    }

    if (!isPlanActive) {
      AppSnackbar.warning(
        'Squad Plan Not Active',
        description: 'Activate your Squad plan first to invite members.',
      );
      Plan3dCardCarouselDialog.show(context);
      return;
    }

    AddSquadMemberBottomSheet.show(
      context,
      squad: _squad!,
      slotNumber: slotNumber,
      onMemberAdded: () {
        _loadSquad();
      },
      onCopyCode: _copyInviteCode,
      onShareCode: _shareInvite,
    );
  }

  void _showJoinSquadModal() {
    JoinSquadCard.show(
      context,
      initialCode: widget.initialInviteCode,
      onJoined: () {
        _loadSquad();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final userProfileProvider = context.watch<ProfileProvider>();
    final profile =
        userProfileProvider.currentProfile ?? userProfileProvider.myProfile;
    final currentUserId = profile?.id ?? profile?.userId ?? '';
    final isOwner = _squad == null || _squad!.ownerId == currentUserId;
    final isPlanActive = _squad != null && !_squad!.isExpired;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            color: theme.brightness == Brightness.dark
                ? _bgDark.withValues(alpha: 0.88)
                : theme.colorScheme.surface,
            child: Stack(
              children: [
                // Background ambient gradient glow
                Positioned(
                  top: -80,
                  right: -60,
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _purple.withValues(alpha: 0.18),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 100,
                  left: -80,
                  child: Container(
                    width: 280,
                    height: 280,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _emerald.withValues(alpha: 0.10),
                    ),
                  ),
                ),

                SafeArea(
                  child: Column(
                    children: [
                      // Top App Bar
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                color: theme.brightness == Brightness.dark
                                    ? Colors.white
                                    : theme.colorScheme.onSurface,
                                size: 20,
                              ),
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    theme.brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : theme.colorScheme.surfaceContainerHighest
                                          .withValues(alpha: 0.5),
                                padding: const EdgeInsets.all(8),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _purple.withValues(
                                  alpha: theme.brightness == Brightness.dark
                                      ? 0.15
                                      : 0.1,
                                ),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: theme.brightness == Brightness.dark
                                      ? _purpleLight.withValues(alpha: 0.35)
                                      : _purple.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.groups_rounded,
                                    size: 16,
                                    color: theme.brightness == Brightness.dark
                                        ? _purpleLight
                                        : _purple,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'SQUAD (4 ACCOUNTS)',
                                    style: TextStyle(
                                      color: theme.brightness == Brightness.dark
                                          ? _purpleLight
                                          : _purple,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 11.5,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: _showJoinSquadModal,
                              icon: Icon(
                                Icons.key_rounded,
                                color: theme.brightness == Brightness.dark
                                    ? Colors.white70
                                    : theme.colorScheme.onSurfaceVariant,
                                size: 20,
                              ),
                              tooltip: 'Join with Code',
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    theme.brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : theme.colorScheme.surfaceContainerHighest
                                          .withValues(alpha: 0.5),
                                padding: const EdgeInsets.all(8),
                              ),
                            ),
                          ],
                        ),
                      ),

                      Expanded(
                        child: _isLoading
                            ? const Center(child: FuturisticLoadingIndicator())
                            : SingleChildScrollView(
                                physics: const BouncingScrollPhysics(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // 1. Overview Plan Card with Active/Not Active indicator
                                    _buildHeaderCard(
                                      theme,
                                      isPlanActive: isPlanActive,
                                      squad: _squad,
                                    ),
                                    const SizedBox(height: 20),

                                    // 2. Squad Invite Code Card (ONLY for owner when active, or Activate button when inactive)
                                    if (isOwner) ...[
                                      _buildInviteCodeCard(
                                        theme,
                                        isPlanActive: isPlanActive,
                                      ),
                                      const SizedBox(height: 24),
                                    ],

                                    // 3. 4 Member Slots Title (Wraps cleanly on compact / large-text viewports)
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      alignment: WrapAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          'Squad Member Slots',
                                          style: TextStyle(
                                            color:
                                                theme.brightness ==
                                                    Brightness.dark
                                                ? Colors.white
                                                : theme.colorScheme.onSurface,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 18,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: (_squad?.isFull ?? false)
                                                    ? Colors.red.withValues(
                                                        alpha: 0.15,
                                                      )
                                                    : _emerald.withValues(
                                                        alpha: 0.15,
                                                      ),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color:
                                                      (_squad?.isFull ?? false)
                                                      ? Colors.redAccent
                                                            .withValues(
                                                              alpha: 0.4,
                                                            )
                                                      : _emerald.withValues(
                                                          alpha: 0.4,
                                                        ),
                                                ),
                                              ),
                                              child: Text(
                                                '${_squad?.filledSlots ?? 0} / ${Squad.maxSlots} SLOTS FILLED',
                                                style: TextStyle(
                                                  color:
                                                      (_squad?.isFull ?? false)
                                                      ? (theme.brightness ==
                                                                Brightness.dark
                                                            ? Colors.redAccent
                                                            : Colors
                                                                  .red
                                                                  .shade700)
                                                      : (theme.brightness ==
                                                                Brightness.dark
                                                            ? _emerald
                                                            : const Color(
                                                                0xFF047857,
                                                              )),
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ),
                                            if (isOwner &&
                                                isPlanActive &&
                                                !(_squad?.isFull ?? false)) ...[
                                              const SizedBox(width: 8),
                                              TextButton.icon(
                                                onPressed: () =>
                                                    _showAddMemberModal(
                                                      (_squad?.filledSlots ??
                                                              0) +
                                                          1,
                                                    ),
                                                icon: Icon(
                                                  Icons.person_add_rounded,
                                                  size: 14,
                                                  color:
                                                      theme.brightness ==
                                                          Brightness.dark
                                                      ? _purpleLight
                                                      : _purple,
                                                ),
                                                label: Text(
                                                  'Add',
                                                  style: TextStyle(
                                                    color:
                                                        theme.brightness ==
                                                            Brightness.dark
                                                        ? _purpleLight
                                                        : _purple,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                style: TextButton.styleFrom(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4,
                                                      ),
                                                  backgroundColor: _purple
                                                      .withValues(alpha: 0.15),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                  ),
                                                  minimumSize: Size.zero,
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),

                                    // 4. Render All 4 Slots (Top cell: Owner, subsequent: Members)
                                    Builder(
                                      builder: (context) {
                                        final fallbackOwner = SquadMember(
                                          userId: currentUserId,
                                          name:
                                              profile?.displayName.isNotEmpty ==
                                                  true
                                              ? profile!.displayName
                                              : (profile?.username ??
                                                    'Squad Host'),
                                          username: profile?.username ?? 'user',
                                          avatarUrl: profile?.profileUrl,
                                          isOwner: true,
                                          joinedAt: DateTime.now(),
                                          slotIndex: 0,
                                        );
                                        final squadMembers =
                                            _squad?.members ??
                                            const <SquadMember>[];
                                        final ownerMember = squadMembers.isEmpty
                                            ? fallbackOwner
                                            : squadMembers.firstWhere(
                                                (m) =>
                                                    m.isOwner ||
                                                    m.userId == _squad?.ownerId,
                                                orElse: () =>
                                                    squadMembers.first,
                                              );
                                        final nonOwnerMembers = squadMembers
                                            .where(
                                              (m) =>
                                                  m.userId != _squad?.ownerId &&
                                                  !m.isOwner,
                                            )
                                            .toList();

                                        return Column(
                                          children: List.generate(
                                            Squad.maxSlots,
                                            (index) {
                                              SquadMember? member;
                                              if (index == 0) {
                                                member = ownerMember;
                                              } else {
                                                final memberIndex = index - 1;
                                                if (memberIndex <
                                                    nonOwnerMembers.length) {
                                                  member =
                                                      nonOwnerMembers[memberIndex];
                                                }
                                              }

                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 12,
                                                ),
                                                child: _buildSlotCard(
                                                  theme,
                                                  slotIndex: index,
                                                  member: member,
                                                  isCurrentUserOwner: isOwner,
                                                  isPlanActive: isPlanActive,
                                                ),
                                              );
                                            },
                                          ),
                                        );
                                      },
                                    ),

                                    const SizedBox(height: 16),
                                    _buildInfoBanner(theme),
                                    const SizedBox(height: 18),

                                    // Quick button to enter a 6-digit code to join a different squad
                                    Center(
                                      child: TextButton.icon(
                                        onPressed: _showJoinSquadModal,
                                        icon: Icon(
                                          Icons.vpn_key_rounded,
                                          size: 16,
                                          color:
                                              theme.brightness ==
                                                  Brightness.dark
                                              ? _purpleLight
                                              : _purple,
                                        ),
                                        label: Text(
                                          'Have an Invite Code? Enter 6-Digit Code',
                                          style: TextStyle(
                                            color:
                                                theme.brightness ==
                                                    Brightness.dark
                                                ? _purpleLight
                                                : _purple,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          backgroundColor:
                                              theme.brightness ==
                                                  Brightness.dark
                                              ? Colors.white.withValues(
                                                  alpha: 0.05,
                                                )
                                              : theme
                                                    .colorScheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.5),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 10,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            side: BorderSide(
                                              color: _purple.withValues(
                                                alpha: 0.3,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 30),
                                  ],
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard(
    ThemeData theme, {
    required bool isPlanActive,
    Squad? squad,
  }) {
    // Format helper
    String fmtDate(DateTime d) {
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${d.day} ${months[d.month - 1]} ${d.year}';
    }

    final isMonthly = (squad?.billingCycle ?? 'monthly') != 'annual';
    final cycleLabel = isMonthly ? 'Monthly' : 'Annual';
    final cycleColor = isMonthly ? _purpleLight : _gold;
    final startDate = squad != null ? fmtDate(squad.createdAt) : '—';
    final endDate = squad != null ? fmtDate(squad.expiresAt) : '—';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark ? null : Colors.white,
        gradient: theme.brightness == Brightness.dark
            ? LinearGradient(
                colors: [
                  const Color(0xFF1E1B4B).withValues(alpha: 0.8),
                  const Color(0xFF0F172A).withValues(alpha: 0.9),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _purple.withValues(alpha: 0.35), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: _purple.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Title Row ──────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _purple.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: _purpleLight,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Squad (Family Pack)',
                      style: TextStyle(
                        color: theme.brightness == Brightness.dark
                            ? Colors.white
                            : theme.colorScheme.onSurface,
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '₹299/mo or ₹2,399/yr • 4 Accounts Share Ultimate',
                      style: TextStyle(
                        color: theme.brightness == Brightness.dark
                            ? Colors.white.withValues(alpha: 0.7)
                            : theme.colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Active / Not Active badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isPlanActive
                      ? _emerald.withValues(alpha: 0.15)
                      : Colors.redAccent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isPlanActive
                        ? _emerald.withValues(alpha: 0.45)
                        : Colors.redAccent.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isPlanActive ? _emerald : Colors.redAccent,
                        boxShadow: [
                          BoxShadow(
                            color: isPlanActive
                                ? _emerald.withValues(alpha: 0.6)
                                : Colors.redAccent.withValues(alpha: 0.6),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isPlanActive ? 'ACTIVE' : 'NOT ACTIVE',
                      style: TextStyle(
                        color: isPlanActive ? _emerald : Colors.redAccent,
                        fontWeight: FontWeight.w900,
                        fontSize: 10,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // ── Plan Date Info (only when active) ──────────────────
          if (isPlanActive && squad != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: theme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.04)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.brightness == Brightness.dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : theme.colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  // Billing cycle pill
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cycleColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: cycleColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isMonthly
                              ? Icons.calendar_month_rounded
                              : Icons.auto_awesome_rounded,
                          size: 11,
                          color: cycleColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          cycleLabel.toUpperCase(),
                          style: TextStyle(
                            color: cycleColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 10,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Dates (Responsive zero-overflow with FittedBox)
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            size: 13,
                            color: _emerald.withValues(alpha: 0.8),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            startDate,
                            style: TextStyle(
                              color: theme.brightness == Brightness.dark
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : theme.colorScheme.onSurface,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(
                              '→',
                              style: TextStyle(
                                color: theme.brightness == Brightness.dark
                                    ? Colors.white.withValues(alpha: 0.35)
                                    : theme.colorScheme.outline,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.flag_rounded,
                            size: 13,
                            color: _gold.withValues(alpha: 0.8),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            endDate,
                            style: TextStyle(
                              color: theme.brightness == Brightness.dark
                                  ? Colors.white.withValues(alpha: 0.85)
                                  : theme.colorScheme.onSurface,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Status banner when plan is not active ───────────────
          if (!isPlanActive) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: theme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.04)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.brightness == Brightness.dark
                      ? Colors.white.withValues(alpha: 0.08)
                      : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: Colors.amberAccent,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'No active Squad subscription. Activate plan to unlock invite codes and 4 member slots.',
                      style: TextStyle(
                        color: theme.brightness == Brightness.dark
                            ? Colors.white70
                            : theme.colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // ── Benefits row ────────────────────────────────────────
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? Colors.white.withValues(alpha: 0.04)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: theme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.08)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: _emerald,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'All 4 members get 150k AI tokens, unlimited tasks & goals, deep analytics, and squad progress sync.',
                    style: TextStyle(
                      color: theme.brightness == Brightness.dark
                          ? Colors.white70
                          : theme.colorScheme.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInviteCodeCard(ThemeData theme, {required bool isPlanActive}) {
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;

    // Requirement 2: If plan not active, show button to activate plan
    if (!isPlanActive) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF111827).withValues(alpha: 0.7)
              : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : cs.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'SQUAD INVITE CODE',
                  style: TextStyle(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.6)
                        : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    letterSpacing: 1.1,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.redAccent.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Text(
                    'Plan Not Active',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Your Squad plan is currently not active. Activate the plan to generate and share your 6-digit invite code.',
              style: TextStyle(
                color: isDark ? Colors.white70 : cs.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: () {
                  Plan3dCardCarouselDialog.show(context);
                },
                icon: const Icon(Icons.bolt_rounded, size: 20),
                label: const Text(
                  'Activate Squad Plan (₹299/mo)',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _purple,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final code = _squad!.inviteCode;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF111827).withValues(alpha: 0.7)
            : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : cs.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SQUAD INVITE CODE',
                style: TextStyle(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.6)
                      : cs.onSurfaceVariant,
                  fontWeight: FontWeight.w800,
                  fontSize: 11,
                  letterSpacing: 1.1,
                ),
              ),
              GestureDetector(
                onTap: () async {
                  final profile =
                      context.read<ProfileProvider>().currentProfile ??
                      context.read<ProfileProvider>().myProfile;
                  final hostUserId =
                      _safeCurrentUserId() ??
                      profile?.userId ??
                      profile?.id ??
                      '';
                  final newCode = await _squadService.regenerateCode(
                    squad: _squad!,
                    hostUserId: hostUserId,
                  );
                  if (!mounted) return;
                  setState(
                    () => _squad = _squad!.copyWith(inviteCode: newCode),
                  );
                  AppSnackbar.success(
                    'New Code Generated',
                    description: newCode,
                  );
                },
                child: Row(
                  children: [
                    Icon(
                      Icons.refresh_rounded,
                      size: 14,
                      color: isDark ? _purpleLight : _purple,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Refresh Code',
                      style: TextStyle(
                        color: isDark ? _purpleLight : _purple,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? _purple.withValues(alpha: 0.12)
                  : _purple.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _purple.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  code,
                  style: TextStyle(
                    color: isDark ? Colors.white : cs.onSurface,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _copyInviteCode(code),
                      icon: Icon(
                        _isCopied
                            ? Icons.check_circle_rounded
                            : Icons.copy_rounded,
                      ),
                      color: _isCopied
                          ? _emerald
                          : (isDark ? Colors.white : cs.onSurface),
                      tooltip: 'Copy Code',
                      style: IconButton.styleFrom(
                        backgroundColor: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : cs.surfaceContainerHighest,
                        padding: const EdgeInsets.all(8),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => _shareInvite(code),
                      icon: const Icon(Icons.share_rounded),
                      color: Colors.white,
                      tooltip: 'Share Invite',
                      style: IconButton.styleFrom(
                        backgroundColor: _purple,
                        padding: const EdgeInsets.all(8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlotCard(
    ThemeData theme, {
    required int slotIndex,
    required SquadMember? member,
    required bool isCurrentUserOwner,
    required bool isPlanActive,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final isHost = slotIndex == 0;
    final isOccupied = member != null;

    if (!isOccupied) {
      // Empty slot card
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : cs.outlineVariant.withValues(alpha: 0.5),
            style: BorderStyle.solid,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : cs.surfaceContainerHighest,
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.15)
                      : cs.outlineVariant,
                ),
              ),
              child: Center(
                child: Text(
                  '${slotIndex + 1}',
                  style: TextStyle(
                    color: isDark ? Colors.white54 : cs.onSurfaceVariant,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Empty Account Slot ${slotIndex + 1}',
                    style: TextStyle(
                      color: isDark ? Colors.white60 : cs.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isCurrentUserOwner
                        ? (isPlanActive
                              ? 'Tap to add family or batchmate'
                              : 'Activate plan to invite members')
                        : 'Available squad slot',
                    style: TextStyle(
                      color: isDark ? Colors.white38 : cs.outline,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
              decoration: BoxDecoration(
                color: isHost
                    ? _gold.withValues(alpha: 0.12)
                    : _purple.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isHost
                      ? _gold.withValues(alpha: 0.35)
                      : _purpleLight.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                isHost ? 'OWNER' : 'MEMBER',
                style: TextStyle(
                  color: isHost
                      ? (isDark ? _gold : const Color(0xFFB45309))
                      : (isDark ? _purpleLight : _purple),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            if (isCurrentUserOwner) ...[
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () {
                  if (!isPlanActive) {
                    AppSnackbar.warning(
                      'Squad Plan Not Active',
                      description:
                          'Activate your Squad plan first to invite members.',
                    );
                    Plan3dCardCarouselDialog.show(context);
                    return;
                  }
                  _showAddMemberModal(slotIndex + 1);
                },
                icon: Icon(
                  isPlanActive
                      ? Icons.person_add_rounded
                      : Icons.lock_outline_rounded,
                  size: 15,
                ),
                label: Text(
                  isPlanActive ? 'Invite' : 'Activate',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: isPlanActive
                      ? _purple
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : cs.surfaceContainerHighest),
                  foregroundColor: isPlanActive
                      ? Colors.white
                      : (isDark ? Colors.white70 : cs.onSurfaceVariant),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    // Occupied slot card
    // Requirement 4: Click on member cell pops up confirmation for owner
    final canRemove = isCurrentUserOwner && !isHost;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: canRemove ? () => _handleRemoveMember(member) : null,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isHost
                ? (isDark
                      ? const Color(0xFF1E1B4B).withValues(alpha: 0.4)
                      : Colors.white)
                : (isDark
                      ? const Color(0xFF131722).withValues(alpha: 0.7)
                      : Colors.white),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isHost
                  ? (isDark
                        ? _gold.withValues(alpha: 0.4)
                        : _purple.withValues(alpha: 0.35))
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : cs.outlineVariant.withValues(alpha: 0.5)),
            ),
            boxShadow: [
              BoxShadow(
                color: isHost
                    ? _purple.withValues(alpha: isDark ? 0.1 : 0.06)
                    : Colors.black.withValues(alpha: isDark ? 0.0 : 0.03),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isHost
                      ? _gold.withValues(alpha: 0.15)
                      : _purple.withValues(alpha: 0.15),
                  border: Border.all(
                    color: isHost ? _gold : _purpleLight,
                    width: 1.5,
                  ),
                ),
                child: Center(
                  child: () {
                    final avatarUri = member.avatarUrl != null
                        ? Uri.tryParse(member.avatarUrl!)
                        : null;
                    final hasValidAvatar =
                        avatarUri != null &&
                        (avatarUri.scheme == 'http' ||
                            avatarUri.scheme == 'https') &&
                        avatarUri.host.isNotEmpty;
                    if (!hasValidAvatar) {
                      return Icon(
                        isHost
                            ? Icons.military_tech_rounded
                            : Icons.person_rounded,
                        color: isHost
                            ? (isDark ? _gold : const Color(0xFFB45309))
                            : (isDark ? _purpleLight : _purple),
                        size: 22,
                      );
                    }
                    return ClipOval(
                      child: Image.network(
                        member.avatarUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Icon(
                          isHost
                              ? Icons.military_tech_rounded
                              : Icons.person_rounded,
                          color: isHost
                              ? (isDark ? _gold : const Color(0xFFB45309))
                              : (isDark ? _purpleLight : _purple),
                          size: 22,
                        ),
                      ),
                    );
                  }(),
                ),
              ),
              const SizedBox(width: 14),

              // Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: TextStyle(
                        color: isDark ? Colors.white : cs.onSurface,
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${member.username}',
                      style: TextStyle(
                        color: isDark ? Colors.white54 : cs.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 10),

              // Right side: Role badge (Requirement 3: OWNER or MEMBER)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isHost
                      ? _gold.withValues(alpha: 0.15)
                      : _purple.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isHost
                        ? _gold.withValues(alpha: 0.45)
                        : _purpleLight.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  isHost ? 'OWNER' : 'MEMBER',
                  style: TextStyle(
                    color: isHost
                        ? (isDark ? _gold : const Color(0xFFB45309))
                        : (isDark ? _purpleLight : _purple),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoBanner(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : cs.outlineVariant.withValues(alpha: 0.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.0 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.shield_rounded, size: 18, color: _purpleLight),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Each account enjoys 100% private notes, diaries, and tasks. Only joint milestones, challenges, and the shared squad rank board are shared between members.',
              style: TextStyle(
                color: isDark ? Colors.white70 : cs.onSurfaceVariant,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
