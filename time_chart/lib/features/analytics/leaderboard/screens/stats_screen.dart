// ============================================================
// FILE: lib/features/analytics/leaderboard/create_post_screens/stats_screen.dart
// v3.0 — Premium Cosmic Championship redesign
//        • Animated constellation app bar
//        • Trophy podium with animated rising bars + glow rings
//        • Per-entry: donut breakdown, sparkline, scratch cards
//        • Radar chart in expanded stats
//        • Full tier system, medals, streaks, all entry fields
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:go_router/go_router.dart';
import '../../../../media_utility/universal_media_service.dart';
import '../../../../media_utility/media_display.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../reward_tags/reward_manager.dart';
import '../../../../reward_tags/reward_scratch_card.dart';
import '../../../../widgets/logger.dart';
import '../../../../user_profile/create_edit_profile/profile_models.dart';
import '../../../../user_profile/create_edit_profile/profile_repository.dart';
import '../../analytics_sidebar.dart';
import '../models/user_stats_model.dart';
import '../providers/user_stats_provider.dart';

import '../../../../user_profile/view_profile/screens/user_profile_screen.dart';
import '../../../../widgets/feature_info_widgets.dart';
import '../../dashboard/providers/user_dashboard_provider.dart';
import '../../../../user_profile/create_edit_profile/profile_provider.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../user_profile/view_profile/widgets/profile_badge_widget.dart';

// ─────────────────────────────────────────────────────────────────────────────
// COSMIC PALETTE
// ─────────────────────────────────────────────────────────────────────────────

class _Cosmic {
  static const bg0 = Color(0xFF08080F);
  static const card = Color(0xFF161626);
  static const cardB = Color(0xFF1C1C30);
  static const gold = Color(0xFFFFD700);
  static const silver = Color(0xFFC0C0C0);
  static const bronze = Color(0xFFCD7F32);
  static const blue = Color(0xFF4FACFE);
  static const green = Color(0xFF43E97B);
  static const purple = Color(0xFF9333EA);
  static const pink = Color(0xFFEC4899);
  static const amber = Color(0xFFF59E0B);
  static const orange = Color(0xFFFF7043);
  static const teal = Color(0xFF00BCD4);
  static const indigo = Color(0xFF6366F1);
}

// ─────────────────────────────────────────────────────────────────────────────
// RANK TIER VISUAL
// ─────────────────────────────────────────────────────────────────────────────

class _TierVis {
  final String emoji;
  final String label;
  final Color color;
  const _TierVis(this.emoji, this.label, this.color);
}

_TierVis _tier(RewardTier t) {
  switch (t) {
    case RewardTier.rank1:
      return const _TierVis('🦄', 'Mystic Sentinel', Color(0xFFD946EF));
    case RewardTier.rank2:
      return const _TierVis('☀️', 'Solar Champion', Color(0xFFF59E0B));
    case RewardTier.rank3:
      return const _TierVis('🔱', 'Vanguard Supreme', Color(0xFF6366F1));
    case RewardTier.rank4:
      return const _TierVis('💠', 'Ice Icon', Color(0xFF06B6D4));
    case RewardTier.rank5:
      return const _TierVis('💫', 'Godsend Alpha', Color(0xFFEAB308));
    case RewardTier.rank6:
      return const _TierVis('🔮', 'Amethyst Mystic', Color(0xFF9333EA));
    case RewardTier.rank7:
      return const _TierVis('🌿', 'Emerald Sage', Color(0xFF10B981));
    case RewardTier.rank8:
      return const _TierVis('🛡️', 'Sapphire Knight', Color(0xFF2563EB));
    case RewardTier.rank9:
      return const _TierVis('⚔️', 'Crimson Blade', Color(0xFFDC2626));
    case RewardTier.rank10:
      return const _TierVis('🛡️', 'Obsidian Guard', Color(0xFF1E293B));
    case RewardTier.rankLegend:
      return const _TierVis('🐉', 'Legend Unbound', Color(0xFF15803D));
    case RewardTier.rankMaster:
      return const _TierVis('🏹', 'Master Tactician', Color(0xFFF59E0B));
    case RewardTier.rankElite:
      return const _TierVis('🐲', 'Dragon Vanguard', Color(0xFF16A34A));
    default:
      return const _TierVis('⭐', 'Contender', Color(0xFF64748B));
  }
}

Color _podiumColor(int rank) => rank == 1
    ? _Cosmic.gold
    : rank == 2
    ? _Cosmic.silver
    : _Cosmic.bronze;

// ─────────────────────────────────────────────────────────────────────────────
// PAINTERS
// ─────────────────────────────────────────────────────────────────────────────

/// Constellation background
class _ConstellationPainter extends CustomPainter {
  final double anim;
  final Color color;
  const _ConstellationPainter({required this.anim, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(42);
    final stars = List.generate(
      60,
      (_) =>
          Offset(rng.nextDouble() * size.width, rng.nextDouble() * size.height),
    );
    final starP = Paint()..color = color.withValues(alpha: 0.55);
    for (final s in stars) {
      canvas.drawCircle(s, 1.2 + rng.nextDouble() * 1.2, starP);
    }
    // Twinkling
    final twinkP = Paint()
      ..color = color.withValues(
        alpha: 0.2 + 0.3 * math.sin(anim * math.pi * 2),
      );
    for (int i = 0; i < 8; i++) {
      final s = stars[i * 7 % stars.length];
      canvas.drawCircle(s, 2.5, twinkP);
    }
    // Lines between nearby stars
    final lineP = Paint()
      ..color = color.withValues(alpha: 0.06)
      ..strokeWidth = 0.8;
    for (int i = 0; i < stars.length; i++) {
      for (int j = i + 1; j < stars.length; j++) {
        final d = (stars[i] - stars[j]).distance;
        if (d < 80) {
          canvas.drawLine(stars[i], stars[j], lineP);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ConstellationPainter o) => anim != o.anim;
}

/// Radar chart
class _RadarPainter extends CustomPainter {
  final List<double> values;
  final List<String> labels;
  final Color color;
  const _RadarPainter({
    required this.values,
    required this.labels,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n < 3) return;
    final cx = size.width / 2, cy = size.height / 2;
    final r = math.min(cx, cy) - 22;

    for (int ring = 1; ring <= 4; ring++) {
      final rr = r * ring / 4;
      final p = Path();
      for (int i = 0; i < n; i++) {
        final a = (2 * math.pi * i / n) - math.pi / 2;
        final x = cx + rr * math.cos(a), y = cy + rr * math.sin(a);
        i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      p.close();
      canvas.drawPath(
        p,
        Paint()
          ..color = color.withValues(alpha: 0.10)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi * i / n) - math.pi / 2;
      canvas.drawLine(
        Offset(cx, cy),
        Offset(cx + r * math.cos(a), cy + r * math.sin(a)),
        Paint()
          ..color = color.withValues(alpha: 0.12)
          ..strokeWidth = 1,
      );
    }

    final fp = Path();
    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi * i / n) - math.pi / 2;
      final rv = r * values[i].clamp(0.0, 1.0);
      final x = cx + rv * math.cos(a), y = cy + rv * math.sin(a);
      i == 0 ? fp.moveTo(x, y) : fp.lineTo(x, y);
    }
    fp.close();
    canvas.drawPath(fp, Paint()..color = color.withValues(alpha: 0.20));
    canvas.drawPath(
      fp,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi * i / n) - math.pi / 2;
      final rv = r * values[i].clamp(0.0, 1.0);
      final x = cx + rv * math.cos(a), y = cy + rv * math.sin(a);
      canvas.drawCircle(Offset(x, y), 4.5, Paint()..color = color);
      canvas.drawCircle(
        Offset(x, y),
        4.5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (int i = 0; i < n; i++) {
      final a = (2 * math.pi * i / n) - math.pi / 2;
      final lx = cx + (r + 16) * math.cos(a), ly = cy + (r + 16) * math.sin(a);
      tp.text = TextSpan(
        text: labels[i],
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w700,
          color: color.withValues(alpha: 0.85),
        ),
      );
      tp.layout();
      tp.paint(canvas, Offset(lx - tp.width / 2, ly - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _RadarPainter o) => values != o.values;
}

/// Sparkline
class _SparkPainter extends CustomPainter {
  final List<double> values;
  final Color color;
  const _SparkPainter({required this.values, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final max = values.reduce(math.max).clamp(1.0, double.infinity);
    final step = size.width / (values.length - 1);
    final path = Path(), fill = Path();
    for (int i = 0; i < values.length; i++) {
      final x = i * step, y = size.height - (values[i] / max) * size.height;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      i == 0 ? fill.moveTo(x, y) : fill.lineTo(x, y);
    }
    fill.lineTo(size.width, size.height);
    fill.lineTo(0, size.height);
    fill.close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          colors: [color.withValues(alpha: 0.35), Colors.transparent],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (int i = 0; i < values.length; i++) {
      final x = i * step, y = size.height - (values[i] / max) * size.height;
      canvas.drawCircle(Offset(x, y), 3, Paint()..color = color);
      canvas.drawCircle(
        Offset(x, y),
        3,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter o) => values != o.values;
}

/// Donut
class _DonutPainter extends CustomPainter {
  final List<_DonutSeg> segs;
  const _DonutPainter({required this.segs});

  @override
  void paint(Canvas canvas, Size s) {
    final total = segs.fold<double>(0, (a, b) => a + b.value);
    if (total == 0) return;
    final rect = Rect.fromLTWH(8, 8, s.width - 16, s.height - 16);
    double start = -math.pi / 2;
    for (final seg in segs) {
      final sweep = (seg.value / total) * 2 * math.pi;
      canvas.drawArc(
        rect,
        start + 0.06,
        sweep - 0.12,
        false,
        Paint()
          ..color = seg.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..strokeCap = StrokeCap.round,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter o) => true;
}

class _DonutSeg {
  final double value;
  final Color color;
  final String label;
  const _DonutSeg(this.value, this.color, this.label);
}

// ─────────────────────────────────────────────────────────────────────────────
// REUSABLE MINI WIDGETS
// ─────────────────────────────────────────────────────────────────────────────

class _GlowBadge extends StatelessWidget {
  final String text;
  final Color color;
  const _GlowBadge(this.text, {required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: color.withValues(alpha: 0.4)),
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: 0.2), blurRadius: 8),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

class _CosmicCard extends StatelessWidget {
  final Widget child;
  final Color? accentColor;
  final EdgeInsetsGeometry? padding;
  const _CosmicCard({required this.child, this.accentColor, this.padding});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? _Cosmic.card : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: accentColor != null
              ? accentColor!.withValues(alpha: 0.3)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.06)),
        ),
        boxShadow: [
          if (accentColor != null)
            BoxShadow(
              color: accentColor!.withValues(alpha: 0.12),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AVATAR
// ─────────────────────────────────────────────────────────────────────────────

class _Avatar extends StatelessWidget {
  final LeaderboardEntry entry;
  final double size;
  final Color ringColor;
  final bool showRing;
  const _Avatar({
    required this.entry,
    required this.size,
    this.ringColor = _Cosmic.blue,
    this.showRing = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.primary.withValues(alpha: 0.1),
        border: Border.all(
          color: showRing ? ringColor : Colors.white.withValues(alpha: 0.2),
          width: showRing ? 2.5 : 2,
        ),
        boxShadow: showRing
            ? [
                BoxShadow(
                  color: ringColor.withValues(alpha: 0.4),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: entry.avatarUrl != null && entry.avatarUrl!.isNotEmpty
          ? ResolvedMediaWidget(
              pathOrUrl: entry.avatarUrl!,
              bucket: MediaBucket.userAvatars,
              builder: (resolvedUrl, isLocal) {
                return Image(
                  image: isLocal
                      ? FileImage(File(resolvedUrl)) as ImageProvider
                      : CachedNetworkImageProvider(resolvedUrl),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _initials(cs),
                );
              },
              loadingBuilder: () => _initials(cs),
              errorBuilder: () => _initials(cs),
            )
          : _initials(cs),
    );
  }

  Widget _initials(ColorScheme cs) => Container(
    color: cs.primaryContainer.withValues(alpha: 0.4),
    child: Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          entry.initials,
          style: TextStyle(
            color: cs.primary,
            fontWeight: FontWeight.w900,
            fontSize: size * 0.36,
          ),
        ),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER MODEL
// ─────────────────────────────────────────────────────────────────────────────

class LeaderboardFilterModel {
  final String searchQuery;
  final String? filterType; // null/'all', 'org', 'location', 'top10', 'streak'
  final String? selectedTier;

  const LeaderboardFilterModel({
    this.searchQuery = '',
    this.filterType,
    this.selectedTier,
  });

  static const empty = LeaderboardFilterModel();

  bool get hasActiveFilters =>
      searchQuery.isNotEmpty ||
      (filterType != null && filterType != 'all') ||
      selectedTier != null;

  LeaderboardFilterModel copyWith({
    String? searchQuery,
    String? filterType,
    String? selectedTier,
    bool clearFilterType = false,
    bool clearSelectedTier = false,
  }) {
    return LeaderboardFilterModel(
      searchQuery: searchQuery ?? this.searchQuery,
      filterType: clearFilterType ? null : (filterType ?? this.filterType),
      selectedTier: clearSelectedTier
          ? null
          : (selectedTier ?? this.selectedTier),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MAIN SCREEN
// ─────────────────────────────────────────────────────────────────────────────

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen>
    with TickerProviderStateMixin {
  late final AnimationController _cosmos;
  late final AnimationController _entry;
  final Set<String> _expanded = {};

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSearching = false;
  LeaderboardFilterModel _currentFilter = LeaderboardFilterModel.empty;

  @override
  void initState() {
    super.initState();
    _cosmos = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    _entry = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => context.read<LeaderboardProvider>().initialize(),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_cosmos.isAnimating) _cosmos.stop();
    } else if (!_cosmos.isAnimating) {
      _cosmos.repeat();
    }
  }

  @override
  void dispose() {
    _cosmos.dispose();
    _entry.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _isSearching = false;
      _currentFilter = LeaderboardFilterModel.empty;
    });
  }

  List<LeaderboardEntry> _filterEntries(
    List<LeaderboardEntry> entries,
    UserProfile? myProfile,
  ) {
    var list = entries;

    // Filter Type
    if (_currentFilter.filterType != null &&
        _currentFilter.filterType != 'all') {
      switch (_currentFilter.filterType) {
        case 'org':
          final myOrg = myProfile?.organizationName?.trim().toLowerCase();
          if (myOrg != null && myOrg.isNotEmpty) {
            list = list.where((e) {
              final eOrg = e.organization?.trim().toLowerCase();
              return eOrg != null &&
                  (eOrg.contains(myOrg) || myOrg.contains(eOrg));
            }).toList();
          } else {
            list = list
                .where(
                  (e) =>
                      e.organization != null &&
                      e.organization!.trim().isNotEmpty,
                )
                .toList();
          }
          break;
        case 'location':
          final myLoc = (myProfile?.organizationLocation ?? myProfile?.address)
              ?.trim()
              .toLowerCase();
          if (myLoc != null && myLoc.isNotEmpty) {
            list = list.where((e) {
              final eLoc = e.location?.trim().toLowerCase();
              return eLoc != null &&
                  (eLoc.contains(myLoc) || myLoc.contains(eLoc));
            }).toList();
          } else {
            list = list
                .where(
                  (e) => e.location != null && e.location!.trim().isNotEmpty,
                )
                .toList();
          }
          break;
        case 'top10':
          list = list
              .where((e) => e.globalRank > 0 && e.globalRank <= 10)
              .toList();
          break;
        case 'streak':
          list = list
              .where((e) => e.currentStreak >= 3 || e.longestStreak >= 7)
              .toList();
          break;
      }
    }

    // Tier filter
    if (_currentFilter.selectedTier != null) {
      list = list
          .where(
            (e) =>
                e.bestTierAchieved.toLowerCase() ==
                _currentFilter.selectedTier!.toLowerCase(),
          )
          .toList();
    }

    // Search query (matches user name, username, organization, location, bestTierAchieved, rank)
    if (_currentFilter.searchQuery.isNotEmpty) {
      final q = _currentFilter.searchQuery.toLowerCase().trim();
      list = list.where((e) {
        final nameMatch = e.name.toLowerCase().contains(q);
        final usernameMatch = e.username.toLowerCase().contains(q);
        final orgMatch = e.organization?.toLowerCase().contains(q) ?? false;
        final locMatch = e.location?.toLowerCase().contains(q) ?? false;
        final tierMatch = e.bestTierAchieved.toLowerCase().contains(q);
        final rankMatch =
            '#${e.globalRank}'.contains(q) || '${e.globalRank}'.contains(q);
        return nameMatch ||
            usernameMatch ||
            orgMatch ||
            locMatch ||
            tierMatch ||
            rankMatch;
      }).toList();
    }

    return list;
  }

  void _toggle(String uid) {
    HapticFeedback.selectionClick();
    setState(() {
      _expanded.contains(uid) ? _expanded.remove(uid) : _expanded.add(uid);
    });
  }

  void _openProfile(String uid) {
    HapticFeedback.lightImpact();
    if (GoRouter.maybeOf(context) != null) {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': uid},
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => UserProfileScreen(userId: uid)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? _Cosmic.bg0 : const Color(0xFFF1F5F9),
      body:
          Consumer3<
            LeaderboardProvider,
            UserDashboardProvider,
            ProfileProvider
          >(
            builder: (_, prov, dashboardProv, profileProv, _) {
              LeaderboardEntry? myEntry = prov.currentUserEntry;

              final dashboard = dashboardProv.userDashboard;
              final profile = profileProv.currentProfile;
              final summary = dashboard?.overview.summary;

              final dtPts = summary?.dailyTasksPoints ?? 0;
              final wtPts = summary?.weeklyTasksPoints ?? 0;
              final lgPts = summary?.longGoalsPoints ?? 0;
              final blPts = summary?.bucketListPoints ?? 0;
              final totalPts =
                  (summary?.totalPoints != null && summary!.totalPoints > 0)
                  ? summary.totalPoints
                  : (dtPts + wtPts + lgPts + blPts);

              final unlockedRewards =
                  dashboard?.rewards.unlockedRewards.map((u) {
                    final tier = RewardManager.parseTier(u.tier);
                    final meta = kTierRegistry[tier];
                    return RewardPackage(
                      earned: true,
                      tier: tier,
                      rewardColor: meta?.color.hexCode,
                      tagName: u.tagName.isNotEmpty
                          ? u.tagName
                          : (meta?.tagName ?? ''),
                      tagReason: u.taskName.isNotEmpty
                          ? u.taskName
                          : (meta?.description ?? ''),
                      points: (u.points != null && u.points! > 0)
                          ? u.points!
                          : (meta?.points ?? 0),
                      source: RewardSource.values.firstWhere(
                        (s) => s.name == u.earnedFrom,
                        orElse: () => RewardSource.dashboard,
                      ),
                      suggestion: meta?.description ?? '',
                      calculatedAt: u.earnedAt ?? DateTime.now().toUtc(),
                    );
                  }).toList() ??
                  const <RewardPackage>[];

              if (myEntry == null) {
                final userId =
                    profile?.userId ?? dashboard?.userId ?? prov.currentUserId;
                final displayName = (profile?.displayName.isNotEmpty == true)
                    ? profile!.displayName
                    : 'My Stats';
                final avatarUrl = profile?.profileUrl;
                final userRank = prov.currentUserRank > 0
                    ? prov.currentUserRank
                    : 1;

                myEntry = LeaderboardEntry(
                  id: dashboard?.id ?? 'local_user',
                  userId: userId,
                  username: '',
                  displayName: displayName,
                  avatarUrl: avatarUrl,
                  organization: profile?.organizationName,
                  location: profile?.organizationLocation ?? profile?.address,
                  globalRank: userRank,
                  pointsToday:
                      dashboard?.today.summary.pointsEarned ??
                      (summary?.pointsToday ?? 0),
                  totalPoints: totalPts,
                  totalRewards: unlockedRewards.isNotEmpty
                      ? unlockedRewards.length
                      : (summary?.totalRewards ?? 0),
                  averageRating: summary?.averageRating ?? 0.0,
                  currentStreak:
                      dashboard?.streaks.currentStreak ??
                      (summary?.currentStreak ?? 0),
                  longestStreak:
                      dashboard?.streaks.longestStreak ??
                      (summary?.longestStreak ?? 0),
                  averageProgress: summary?.averageProgress ?? 0,
                  pointsThisWeek: summary?.pointsThisWeek ?? 0,
                  bestTierAchieved: summary?.bestTierAchieved ?? 'none',
                  completionRateAll: summary?.completionRateAll ?? 0.0,
                  completionRateWeek: summary?.completionRateWeek ?? 0.0,
                  completionRateToday: summary?.completionRateToday ?? 0.0,
                  dailyTasksPoints: dtPts,
                  weeklyTasksPoints: wtPts,
                  longGoalsPoints: lgPts,
                  bucketListPoints: blPts,
                  rewards: unlockedRewards,
                  rankReward: RewardManager.forGlobalRank(
                    globalRank: userRank,
                    totalParticipants: prov.totalParticipants > 0
                        ? prov.totalParticipants
                        : 1,
                    isVerified: true,
                  ),
                  updatedAt: dashboard?.updatedAt ?? DateTime.now(),
                );
              } else if (myEntry.rewards.isEmpty &&
                  unlockedRewards.isNotEmpty) {
                myEntry = LeaderboardEntry(
                  id: myEntry.id,
                  userId: myEntry.userId,
                  username: myEntry.username,
                  displayName: myEntry.displayName,
                  avatarUrl: myEntry.avatarUrl,
                  organization:
                      myEntry.organization ?? profile?.organizationName,
                  location:
                      myEntry.location ??
                      (profile?.organizationLocation ?? profile?.address),
                  globalRank: myEntry.globalRank,
                  pointsToday: myEntry.pointsToday > 0
                      ? myEntry.pointsToday
                      : (dashboard?.today.summary.pointsEarned ?? 0),
                  totalPoints: myEntry.totalPoints > 0
                      ? myEntry.totalPoints
                      : totalPts,
                  totalRewards: myEntry.totalRewards > 0
                      ? myEntry.totalRewards
                      : unlockedRewards.length,
                  averageRating: myEntry.averageRating > 0
                      ? myEntry.averageRating
                      : (summary?.averageRating ?? 0.0),
                  currentStreak: myEntry.currentStreak > 0
                      ? myEntry.currentStreak
                      : (dashboard?.streaks.currentStreak ?? 0),
                  longestStreak: myEntry.longestStreak > 0
                      ? myEntry.longestStreak
                      : (dashboard?.streaks.longestStreak ?? 0),
                  averageProgress: myEntry.averageProgress > 0
                      ? myEntry.averageProgress
                      : (summary?.averageProgress ?? 0),
                  pointsThisWeek: myEntry.pointsThisWeek > 0
                      ? myEntry.pointsThisWeek
                      : (summary?.pointsThisWeek ?? 0),
                  bestTierAchieved: myEntry.bestTierAchieved != 'none'
                      ? myEntry.bestTierAchieved
                      : (summary?.bestTierAchieved ?? 'none'),
                  completionRateAll: myEntry.completionRateAll > 0
                      ? myEntry.completionRateAll
                      : (summary?.completionRateAll ?? 0.0),
                  completionRateWeek: myEntry.completionRateWeek > 0
                      ? myEntry.completionRateWeek
                      : (summary?.completionRateWeek ?? 0.0),
                  completionRateToday: myEntry.completionRateToday > 0
                      ? myEntry.completionRateToday
                      : (summary?.completionRateToday ?? 0.0),
                  dailyTasksPoints: myEntry.dailyTasksPoints > 0
                      ? myEntry.dailyTasksPoints
                      : dtPts,
                  weeklyTasksPoints: myEntry.weeklyTasksPoints > 0
                      ? myEntry.weeklyTasksPoints
                      : wtPts,
                  longGoalsPoints: myEntry.longGoalsPoints > 0
                      ? myEntry.longGoalsPoints
                      : lgPts,
                  bucketListPoints: myEntry.bucketListPoints > 0
                      ? myEntry.bucketListPoints
                      : blPts,
                  rewards: unlockedRewards,
                  rankReward: myEntry.rankReward,
                  updatedAt: myEntry.updatedAt,
                );
              } else if (myEntry.organization == null ||
                  myEntry.location == null) {
                myEntry = myEntry.copyWith(
                  organization:
                      myEntry.organization ?? profile?.organizationName,
                  location:
                      myEntry.location ??
                      (profile?.organizationLocation ?? profile?.address),
                );
              }

              return NestedScrollView(
                headerSliverBuilder: (_, inner) => [
                  _appBar(prov, isDark, inner, myEntry),
                ],
                body: _body(prov, isDark, myEntry, profile),
              );
            },
          ),
    );
  }

  // ── App Bar ───────────────────────────────────────────────────────────────
  SliverAppBar _appBar(
    LeaderboardProvider prov,
    bool isDark,
    bool inner,
    LeaderboardEntry? myEntry,
  ) {
    int total = prov.totalParticipants;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SliverAppBar(
      expandedHeight: 140,
      floating: false,
      pinned: true,
      stretch: true,
      elevation: 0,
      scrolledUnderElevation: 4,
      backgroundColor: colorScheme.surface,
      surfaceTintColor: colorScheme.primary,
      leading: IconButton(
        icon: Icon(
          Icons.menu_rounded,
          color: theme.appBarTheme.iconTheme?.color ?? theme.iconTheme.color,
        ),
        onPressed: () {
          if (Get.isRegistered<DashboardSidebarController>()) {
            DashboardSidebarController.to.toggleSidebar();
          } else {
            Navigator.maybePop(context);
          }
        },
      ),
      actions: [
        IconButton(
          icon: Icon(
            Icons.help_outline_rounded,
            color: (theme.appBarTheme.iconTheme?.color ?? theme.iconTheme.color)
                ?.withValues(alpha: 0.7),
            size: 22,
          ),
          onPressed: () => FeatureInfoCard.showEliteDialog(
            context,
            EliteFeatures.leaderboard,
          ),
        ),
        IconButton(
          icon: prov.isLoading
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.primary,
                  ),
                )
              : Icon(
                  Icons.refresh_rounded,
                  color:
                      theme.appBarTheme.iconTheme?.color ??
                      theme.iconTheme.color,
                ),
          onPressed: prov.isLoading ? null : prov.refresh,
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground, StretchMode.fadeTitle],
        titlePadding: const EdgeInsetsDirectional.fromSTEB(56, 0, 0, 16),
        background: _AppBarBg(
          cosmosAnim: _cosmos,
          total: total,
          isDark: isDark,
        ),
      ),
    );
  }

  // ── Body ──────────────────────────────────────────────────────────────────
  Widget _body(
    LeaderboardProvider prov,
    bool isDark,
    LeaderboardEntry? fallbackEntry,
    UserProfile? profile,
  ) {
    if (prov.isLoading && !prov.hasData && fallbackEntry == null) {
      return _loading();
    }

    final isOffline = !prov.hasData || prov.leaderboard.isEmpty;
    final allRest = !isOffline
        ? prov.leaderboard
        : (fallbackEntry != null ? [fallbackEntry] : <LeaderboardEntry>[]);

    if (allRest.isEmpty) {
      if (prov.isLoading) return _loading();
      return _empty(prov, isDark);
    }

    final total = prov.totalParticipants;
    final myRank = prov.currentUserRank;
    final showRewards = EntitlementGuard.canViewLeaderboardRewards(
      context: context,
    );
    final canViewGlobal = EntitlementGuard.getEntitlements(
      context,
    ).isProOrHigher;

    final filteredRest = _filterEntries(allRest, profile);

    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        // ── My Rank & Rewards Strip ────────────────────────────────
        if (fallbackEntry != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _MyRankCard(
                    entry: fallbackEntry,
                    rank: myRank > 0 ? myRank : 1,
                    total: total,
                  ),
                  if (showRewards &&
                      fallbackEntry.rewards
                          .where((r) => r.earned)
                          .isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.zero,
                        physics: const BouncingScrollPhysics(),
                        itemCount: fallbackEntry.rewards
                            .where((r) => r.earned)
                            .length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (ctx, idx) {
                          final r = fallbackEntry.rewards
                              .where((r) => r.earned)
                              .toList()[idx];
                          return PremiumRewardBox(
                            autoRevealIfEarned: true,
                            rewardPackage: r,
                            taskId: 'rank_${r.tier.name}_$idx',
                            taskType: r.source.name,
                            taskTitle: r.tagName,
                            width: 70,
                            height: 70,
                            borderRadius: BorderRadius.circular(16),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

        // ── Quick Filter Chips (All, Org, Location, Top 10, Streak) ──
        if (canViewGlobal && allRest.length > 1)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: _buildQuickFilters(isDark, profile, allRest.length),
            ),
          ),

        // ── Section header with expandable search bar ────────────────
        SliverToBoxAdapter(
          child: _buildSearchHeader(
            isDark,
            filteredRest.length,
            allRest.length,
            canViewGlobal,
            isOffline,
            myRank,
          ),
        ),

        if (!canViewGlobal) ...[
          // Free Starter Plan: See own rank only
          if (fallbackEntry != null)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              sliver: SliverToBoxAdapter(
                child: _RowCard(
                  entry: fallbackEntry,
                  isExpanded: false,
                  isCurrentUser: true,
                  isDark: isDark,
                  onTap: () {
                    EntitlementGuard.canExpandLeaderboardCard(context: context);
                  },
                  onProfileTap: () => _openProfile(fallbackEntry.userId),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [const Color(0xFF1E1B4B), const Color(0xFF0F172A)]
                        : [const Color(0xFFEEF2FF), Colors.white],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        size: 32,
                        color: Color(0xFF6366F1),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Global Leaderboard (${prov.leaderboard.length} Builders)',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Free Starter accounts see personal rank only. Upgrade to Pro for ₹49/mo to see all global ranks and compete with champions worldwide!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.black87,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () =>
                          EntitlementGuard.canViewGlobalLeaderboard(
                            context: context,
                          ),
                      icon: const Icon(Icons.bolt_rounded, color: Colors.white),
                      label: const Text(
                        'Unlock Global Rankings',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF6366F1),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ] else if (filteredRest.isEmpty && _currentFilter.hasActiveFilters)
          SliverFillRemaining(
            hasScrollBody: false,
            child: _buildNoResultsState(isDark),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((ctx, i) {
                final e = filteredRest[i];
                return AnimatedBuilder(
                  animation: _entry,
                  builder: (_, child) {
                    final delay = (i * 0.05).clamp(0.0, 0.5);
                    final t = Curves.easeOut.transform(
                      ((_entry.value - delay) / (1.0 - delay)).clamp(0.0, 1.0),
                    );
                    return Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, 20 * (1 - t)),
                        child: child,
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _RowCard(
                      entry: e,
                      isExpanded: _expanded.contains(e.userId),
                      isCurrentUser: e.userId == prov.currentUserId,
                      isDark: isDark,
                      onTap: () {
                        if (!EntitlementGuard.canExpandLeaderboardCard(
                          context: context,
                        )) {
                          return;
                        }
                        _toggle(e.userId);
                      },
                      onProfileTap: () => _openProfile(e.userId),
                    ),
                  ),
                );
              }, childCount: filteredRest.length),
            ),
          ),
      ],
    );
  }

  Widget _buildQuickFilters(bool isDark, UserProfile? profile, int totalCount) {
    final myOrg = profile?.organizationName?.trim();
    final myLoc = (profile?.organizationLocation ?? profile?.address)?.trim();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _LeaderboardFilterChip(
            label: 'All',
            icon: Icons.public_rounded,
            isSelected:
                _currentFilter.filterType == null ||
                _currentFilter.filterType == 'all',
            count: totalCount,
            color: _Cosmic.indigo,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.copyWith(clearFilterType: true);
              });
            },
          ),
          const SizedBox(width: 8),
          _LeaderboardFilterChip(
            label: (myOrg != null && myOrg.isNotEmpty) ? myOrg : 'Organization',
            icon: Icons.business_rounded,
            isSelected: _currentFilter.filterType == 'org',
            color: _Cosmic.blue,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'org'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'org');
              });
            },
          ),
          const SizedBox(width: 8),
          _LeaderboardFilterChip(
            label: (myLoc != null && myLoc.isNotEmpty) ? myLoc : 'Location',
            icon: Icons.location_on_rounded,
            isSelected: _currentFilter.filterType == 'location',
            color: _Cosmic.teal,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'location'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'location');
              });
            },
          ),
          const SizedBox(width: 8),
          _LeaderboardFilterChip(
            label: 'Top 10',
            icon: Icons.military_tech_rounded,
            isSelected: _currentFilter.filterType == 'top10',
            color: _Cosmic.gold,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'top10'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'top10');
              });
            },
          ),
          const SizedBox(width: 8),
          _LeaderboardFilterChip(
            label: 'Streakers',
            icon: Icons.local_fire_department_rounded,
            isSelected: _currentFilter.filterType == 'streak',
            color: _Cosmic.orange,
            isDark: isDark,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() {
                _currentFilter = _currentFilter.filterType == 'streak'
                    ? _currentFilter.copyWith(clearFilterType: true)
                    : _currentFilter.copyWith(filterType: 'streak');
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSearchHeader(
    bool isDark,
    int filteredCount,
    int totalCount,
    bool canViewGlobal,
    bool isOffline,
    int myRank,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _isSearching
            ? CustomTextField(
                key: const ValueKey('search_active'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                autofocus: true,
                hint: 'Search users, org, location, tier...',
                prefixIcon: Icons.search_rounded,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.search,
                showClearButton: true,
                isDense: true,
                borderRadius: BorderRadius.circular(22),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                suffixIcon: Icons.close_rounded,
                onSuffixIconTap: () {
                  _searchController.clear();
                  setState(() {
                    _isSearching = false;
                    _currentFilter = _currentFilter.copyWith(searchQuery: '');
                  });
                },
                onChanged: (val) {
                  setState(() {
                    _currentFilter = _currentFilter.copyWith(
                      searchQuery: val.trim(),
                    );
                  });
                },
              )
            : Row(
                key: const ValueKey('search_inactive'),
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isOffline
                              ? [_Cosmic.teal, _Cosmic.indigo]
                              : [_Cosmic.indigo, _Cosmic.purple],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: (isOffline ? _Cosmic.teal : _Cosmic.indigo)
                                .withValues(alpha: 0.35),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isOffline
                                ? Icons.cloud_off_rounded
                                : Icons.leaderboard_rounded,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              isOffline
                                  ? 'Personal Performance'
                                  : (canViewGlobal
                                        ? 'Rankings'
                                        : 'Personal Rank'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              isOffline
                                  ? 'Offline'
                                  : (canViewGlobal
                                        ? '$filteredCount / $totalCount'
                                        : 'Rank #${myRank > 0 ? myRank : 1}'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_currentFilter.hasActiveFilters) ...[
                    TextButton.icon(
                      onPressed: _clearFilters,
                      icon: const Icon(Icons.clear_all_rounded, size: 16),
                      label: const Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? Colors.white70
                            : Colors.black54,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  IconButton(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      setState(() => _isSearching = true);
                      Future.delayed(const Duration(milliseconds: 60), () {
                        if (mounted) {
                          _searchFocusNode.requestFocus();
                        }
                      });
                    },
                    icon: const Icon(Icons.search_rounded, size: 20),
                    tooltip: 'Search Users',
                    style: IconButton.styleFrom(
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      foregroundColor: isDark ? Colors.white : Colors.black87,
                      padding: const EdgeInsets.all(8),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildNoResultsState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _Cosmic.indigo.withValues(alpha: isDark ? 0.18 : 0.1),
                shape: BoxShape.circle,
                border: Border.all(
                  color: _Cosmic.indigo.withValues(alpha: 0.3),
                  width: 1.5,
                ),
              ),
              child: const Icon(
                Icons.person_search_rounded,
                size: 44,
                color: _Cosmic.indigo,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No Builders Found',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _currentFilter.searchQuery.isNotEmpty
                  ? 'No results matching "${_currentFilter.searchQuery}" for the selected filter.'
                  : 'No champions match the selected filter.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white60 : Colors.black54,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _clearFilters,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Reset All Filters'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _Cosmic.indigo,
                side: const BorderSide(color: _Cosmic.indigo),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _loading() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 72,
          height: 72,
          child: FuturisticLoadingIndicator(
            strokeWidth: 4,
            color: _Cosmic.blue,
          ),
        ),
        const SizedBox(height: 16),
        const Text('Loading champions…', style: TextStyle(color: _Cosmic.blue)),
      ],
    ),
  );

  Widget _empty(LeaderboardProvider prov, bool isDark) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FeatureInfoCard(feature: EliteFeatures.leaderboard),
          const SizedBox(height: 40),
          StreamBuilder<UserProfile?>(
            stream: ProfileRepository().watchMyProfile(),
            builder: (ctx, snap) {
              if (snap.hasError) {
                return const SizedBox.shrink();
              }
              final isPublic = snap.data?.isProfilePublic ?? false;
              return _CosmicCard(
                accentColor: isPublic ? _Cosmic.green : null,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isPublic
                            ? _Cosmic.green.withValues(alpha: 0.15)
                            : Colors.grey.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isPublic
                            ? Icons.public_rounded
                            : Icons.public_off_rounded,
                        color: isPublic ? _Cosmic.green : Colors.grey,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Public Profile',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            isPublic
                                ? 'You are on the global board'
                                : 'Enable to join the board',
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withValues(alpha: 0.55),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      value: isPublic,
                      activeThumbColor: _Cosmic.green,
                      activeTrackColor: _Cosmic.green.withValues(alpha: 0.5),
                      onChanged: (v) async {
                        HapticFeedback.mediumImpact();
                        try {
                          await ProfileRepository().updateMyProfile(
                            ProfileUpdateDto(isProfilePublic: v),
                          );
                          prov.refresh();
                        } catch (e) {
                          logE('Profile update failed', error: e);
                        }
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// FILTER CHIP
// ─────────────────────────────────────────────────────────────────────────────

class _LeaderboardFilterChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final int? count;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  const _LeaderboardFilterChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    this.count,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(colors: [color, color.withValues(alpha: 0.8)])
              : null,
          color: isSelected
              ? null
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? color
                : (isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.08)),
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.white70 : Colors.black87),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected
                    ? Colors.white
                    : (isDark ? Colors.white : Colors.black87),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? Colors.white.withValues(alpha: 0.25)
                      : (isDark ? Colors.white12 : Colors.black12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : Colors.black54),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// APP BAR BACKGROUND
// ─────────────────────────────────────────────────────────────────────────────

class _AppBarBg extends StatelessWidget {
  final AnimationController cosmosAnim;
  final int total;
  final bool isDark;
  const _AppBarBg({
    required this.cosmosAnim,
    required this.total,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ClipRect(
      child: AnimatedBuilder(
        animation: cosmosAnim,
        builder: (_, _) => Container(
          decoration: BoxDecoration(color: colorScheme.surface),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ConstellationPainter(
                    anim: cosmosAnim.value,
                    color: isDark
                        ? Colors.white
                        : const Color.fromARGB(255, 0, 0, 0),
                  ),
                ),
              ),
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 56, 20, 16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _Cosmic.gold.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _Cosmic.gold.withValues(alpha: 0.35),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _Cosmic.gold.withValues(alpha: 0.3),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: const Text('🏆', style: TextStyle(fontSize: 24)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Champions League',
                              style: TextStyle(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w900,
                                fontSize: 22,
                                letterSpacing: -0.8,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              total > 0
                                  ? '$total builders on the board'
                                  : 'Personal Stats · Offline Mode',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyRankCard extends StatelessWidget {
  final LeaderboardEntry entry;
  final int rank;
  final int total;
  const _MyRankCard({
    required this.entry,
    required this.rank,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tier = _tier(entry.rankReward.tier);
    final isOffline = total <= 0;
    final pct = total > 0
        ? ((1 - (rank - 1) / total) * 100).toStringAsFixed(0)
        : null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.18)
              : Colors.black.withValues(alpha: 0.1),
        ),
        boxShadow: [
          BoxShadow(color: tier.color.withValues(alpha: 0.25), blurRadius: 14),
        ],
      ),
      child: Row(
        children: [
          Text(tier.emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        isOffline
                            ? 'Your Performance'
                            : 'Your Rank: #${rank > 0 ? rank : 1}',
                        style: TextStyle(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (entry.subscriptionTier != null &&
                        entry.subscriptionTier!.isNotEmpty &&
                        entry.subscriptionTier!.toLowerCase() != 'free') ...[
                      const SizedBox(width: 6),
                      ProfileBadgeWidget.fromTier(
                        tier: entry.subscriptionTier,
                        size: 15,
                      ),
                    ],
                  ],
                ),
                Text(
                  isOffline
                      ? '${entry.pointsLabel}  ·  ${tier.label}  ·  Offline Mode'
                      : 'Top $pct%  ·  ${entry.pointsLabel}  ·  ${tier.label}',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tier.color.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tier.color.withValues(alpha: 0.5)),
            ),
            child: Text(tier.emoji, style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ROW CARD
// ─────────────────────────────────────────────────────────────────────────────

class _RowCard extends StatelessWidget {
  final LeaderboardEntry entry;
  final bool isExpanded;
  final bool isCurrentUser;
  final bool isDark;
  final VoidCallback onTap;
  final VoidCallback onProfileTap;
  const _RowCard({
    required this.entry,
    required this.isExpanded,
    required this.isCurrentUser,
    required this.isDark,
    required this.onTap,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rank = entry.globalRank;
    final tv = _tier(entry.rankReward.tier);
    final rAccent = rank <= 3
        ? _podiumColor(rank)
        : rank <= 10
        ? _Cosmic.indigo
        : isCurrentUser
        ? cs.primary
        : null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isCurrentUser
              ? [
                  cs.primary.withValues(alpha: isDark ? 0.22 : 0.10),
                  cs.primaryContainer.withValues(alpha: isDark ? 0.08 : 0.04),
                ]
              : [
                  isDark ? _Cosmic.card : Colors.white,
                  isDark ? _Cosmic.cardB : const Color(0xFFFAFAFC),
                ],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isCurrentUser
              ? cs.primary.withValues(alpha: 0.5)
              : rAccent != null
              ? rAccent.withValues(alpha: 0.25)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.07)
                    : Colors.black.withValues(alpha: 0.06)),
          width: isCurrentUser ? 2 : 1.5,
        ),
        boxShadow: [
          if (isCurrentUser)
            BoxShadow(
              color: cs.primary.withValues(alpha: 0.18),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          if (rank <= 3)
            BoxShadow(
              color: _podiumColor(rank).withValues(alpha: 0.12),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(26),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                // ── Collapsed header ──────────────────────────────────────────
                Row(
                  children: [
                    if (EntitlementGuard.canViewLeaderboardRewards(
                      context: context,
                    )) ...[
                      PremiumRewardBox(
                        autoRevealIfEarned: true,
                        taskId:
                            'rank_${entry.id}_${entry.rankReward.tier.name}_reward',
                        taskType: entry.rankReward.source.name,
                        taskTitle: entry.rankReward.tagName,
                        rewardPackage: entry.rankReward,
                        width: 44,
                        height: 44,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      const SizedBox(width: 8),
                    ],

                    // Avatar
                    GestureDetector(
                      onTap: onProfileTap,
                      child: _Avatar(
                        entry: entry,
                        size: 44,
                        ringColor: rAccent ?? cs.primary,
                        showRing: isCurrentUser || rank <= 3,
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Name + sub info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  entry.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (entry.subscriptionTier != null &&
                                  entry.subscriptionTier!.isNotEmpty &&
                                  entry.subscriptionTier!.toLowerCase() !=
                                      'free') ...[
                                const SizedBox(width: 4),
                                ProfileBadgeWidget.fromTier(
                                  tier: entry.subscriptionTier,
                                  size: 13,
                                ),
                              ],
                              if (isCurrentUser) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [cs.primary, cs.secondary],
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: const Text(
                                    'YOU',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 7.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if ((entry.organization != null &&
                                  entry.organization!.isNotEmpty) ||
                              (entry.location != null &&
                                  entry.location!.isNotEmpty)) ...[
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                if (entry.organization != null &&
                                    entry.organization!.isNotEmpty) ...[
                                  Icon(
                                    Icons.business_rounded,
                                    size: 11,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      entry.organization!,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                                if (entry.organization != null &&
                                    entry.organization!.isNotEmpty &&
                                    entry.location != null &&
                                    entry.location!.isNotEmpty)
                                  Text(
                                    ' · ',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isDark
                                          ? Colors.white38
                                          : Colors.black38,
                                    ),
                                  ),
                                if (entry.location != null &&
                                    entry.location!.isNotEmpty) ...[
                                  Icon(
                                    Icons.location_on_outlined,
                                    size: 11,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                  const SizedBox(width: 2),
                                  Flexible(
                                    child: Text(
                                      entry.location!,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                          const SizedBox(height: 3),
                          if (entry.rankReward.earned)
                            _GlowBadge(tv.label, color: tv.color),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),

                    // Points + chevron
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: rAccent != null
                                ? rAccent.withValues(alpha: 0.15)
                                : (isDark
                                      ? Colors.white10
                                      : Colors.black.withValues(alpha: 0.05)),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: rAccent != null
                                  ? rAccent.withValues(alpha: 0.5)
                                  : (isDark ? Colors.white24 : Colors.black12),
                              width: 1,
                            ),
                            boxShadow: rAccent != null && rank <= 3
                                ? [
                                    BoxShadow(
                                      color: rAccent.withValues(alpha: 0.3),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.leaderboard_rounded,
                                size: 12,
                                color:
                                    rAccent ??
                                    (isDark ? Colors.white70 : Colors.black54),
                              ),
                              const SizedBox(width: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '${entry.globalRank}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color:
                                        rAccent ??
                                        (isDark
                                            ? Colors.white
                                            : Colors.black87),
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: isExpanded ? 0.5 : 0,
                          duration: const Duration(milliseconds: 280),
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: isDark ? Colors.white38 : Colors.black26,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // ── Expanded content ──────────────────────────────────────────
                AnimatedCrossFade(
                  duration: const Duration(milliseconds: 320),
                  sizeCurve: Curves.easeInOut,
                  crossFadeState: isExpanded
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  firstChild: const SizedBox.shrink(),
                  secondChild: _ExpandedStats(entry: entry, isDark: isDark),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// EXPANDED STATS
// ─────────────────────────────────────────────────────────────────────────────

class _ExpandedStats extends StatelessWidget {
  final LeaderboardEntry entry;
  final bool isDark;
  const _ExpandedStats({required this.entry, required this.isDark});

  @override
  Widget build(BuildContext context) {
    // Score breakdown donut
    (entry.dailyTasksPoints +
            entry.weeklyTasksPoints +
            entry.longGoalsPoints +
            entry.bucketListPoints)
        .toDouble()
        .clamp(1.0, double.infinity);
    final segs = [
      _DonutSeg(entry.dailyTasksPoints.toDouble(), _Cosmic.blue, 'Daily'),
      _DonutSeg(entry.weeklyTasksPoints.toDouble(), _Cosmic.green, 'Weekly'),
      _DonutSeg(entry.longGoalsPoints.toDouble(), _Cosmic.purple, 'Goals'),
      _DonutSeg(entry.bucketListPoints.toDouble(), _Cosmic.amber, 'Bucket'),
    ].where((s) => s.value > 0).toList();

    // Radar values
    final radarVals = [
      (entry.totalPoints / 20000).clamp(0.0, 1.0),
      (entry.averageRating / 5).clamp(0.0, 1.0),
      (entry.completionRateAll / 100).clamp(0.0, 1.0),
      (entry.currentStreak / 30).clamp(0.0, 1.0),
      (entry.averageProgress / 100).clamp(0.0, 1.0),
      (entry.totalRewards / 50).clamp(0.0, 1.0),
    ];
    const radarLabels = [
      'Points',
      'Rating',
      'Completion',
      'Streak',
      'Progress',
      'Rewards',
    ];

    // Sparkline (weekly pts trend — synthesised from available data)
    final sparkData = [
      entry.dailyTasksPoints.toDouble(),
      entry.weeklyTasksPoints.toDouble(),
      entry.longGoalsPoints.toDouble(),
      entry.bucketListPoints.toDouble(),
      entry.pointsToday.toDouble(),
      entry.pointsThisWeek.toDouble(),
    ].where((v) => v >= 0).toList();

    return Container(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Divider(
            color: isDark
                ? Colors.white10
                : Colors.black.withValues(alpha: 0.06),
            height: 1,
          ),
          const SizedBox(height: 16),

          // ── Row: Radar + Donut ──────────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Radar
              Expanded(
                child: _CosmicCard(
                  accentColor: _Cosmic.indigo,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        'PERFORMANCE',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        height: 160,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _RadarPainter(
                              values: radarVals,
                              labels: radarLabels,
                              color: _Cosmic.indigo,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Donut
              Expanded(
                child: _CosmicCard(
                  accentColor: _Cosmic.blue,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        'POINTS SPLIT',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: 100,
                        height: 100,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            if (segs.isNotEmpty)
                              CustomPaint(
                                size: const Size(100, 100),
                                painter: _DonutPainter(segs: segs),
                              ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '${entry.totalPoints}',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                Text(
                                  'pts',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: isDark
                                        ? Colors.white38
                                        : Colors.black38,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...[
                        ('📅 Daily', entry.dailyTasksPoints, _Cosmic.blue),
                        ('📆 Weekly', entry.weeklyTasksPoints, _Cosmic.green),
                        ('🎯 Goals', entry.longGoalsPoints, _Cosmic.purple),
                        ('🪣 Bucket', entry.bucketListPoints, _Cosmic.amber),
                      ].map(
                        (row) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  row.$1,
                                  style: const TextStyle(fontSize: 9),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${row.$2}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: row.$3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Sparkline ───────────────────────────────────────────────────────
          if (sparkData.length >= 2)
            _CosmicCard(
              accentColor: _Cosmic.teal,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'POINTS BREAKDOWN',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.5,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${sparkData.last.toInt()}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _Cosmic.teal,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _SparkPainter(
                          values: sparkData,
                          color: _Cosmic.teal,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

          const SizedBox(height: 10),

          // ── Organization & Location info (if available) ──────────────────────
          if ((entry.organization != null && entry.organization!.isNotEmpty) ||
              (entry.location != null && entry.location!.isNotEmpty)) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06),
                ),
              ),
              child: Row(
                children: [
                  if (entry.organization != null &&
                      entry.organization!.isNotEmpty) ...[
                    const Icon(
                      Icons.business_rounded,
                      size: 14,
                      color: _Cosmic.indigo,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ORGANIZATION',
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                          ),
                          Text(
                            entry.organization!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (entry.organization != null &&
                      entry.organization!.isNotEmpty &&
                      entry.location != null &&
                      entry.location!.isNotEmpty)
                    Container(
                      height: 24,
                      width: 1,
                      color: isDark ? Colors.white12 : Colors.black12,
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  if (entry.location != null && entry.location!.isNotEmpty) ...[
                    const Icon(
                      Icons.location_on_rounded,
                      size: 14,
                      color: _Cosmic.teal,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LOCATION',
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                          ),
                          Text(
                            entry.location!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          // ── Metric cards row 1 ──────────────────────────────────────────────
          Row(
            children: [
              _MetCard(
                'Today',
                '${entry.pointsToday}',
                'pts',
                Icons.wb_sunny_rounded,
                _Cosmic.gold,
              ),
              const SizedBox(width: 8),
              _MetCard(
                'This Week',
                '${entry.pointsThisWeek}',
                'pts',
                Icons.date_range_rounded,
                _Cosmic.blue,
              ),
              const SizedBox(width: 8),
              _MetCard(
                'Best Streak',
                '${entry.longestStreak}',
                'days',
                Icons.local_fire_department_rounded,
                _Cosmic.orange,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _MetCard(
                'Avg Rating',
                entry.ratingLabel,
                '/ 5.0',
                Icons.star_rounded,
                _Cosmic.gold,
              ),
              const SizedBox(width: 8),
              _MetCard(
                'Completion',
                '${entry.completionRateAll.toStringAsFixed(0)}%',
                'all time',
                Icons.pie_chart_rounded,
                _Cosmic.green,
              ),
              const SizedBox(width: 8),
              _MetCard(
                'Rewards',
                '${entry.totalRewards}',
                'earned',
                Icons.emoji_events_rounded,
                entry.bestTierColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Completion rates row
          Row(
            children: [
              _MetCard(
                'Today Rate',
                '${entry.completionRateToday.toStringAsFixed(0)}%',
                'today',
                Icons.today_rounded,
                _Cosmic.teal,
              ),
              const SizedBox(width: 8),
              _MetCard(
                'Week Rate',
                '${entry.completionRateWeek.toStringAsFixed(0)}%',
                'this wk',
                Icons.view_week_rounded,
                _Cosmic.indigo,
              ),
              const SizedBox(width: 8),
              _MetCard(
                'Avg Progress',
                '${entry.averageProgress}%',
                'overall',
                Icons.trending_up_rounded,
                _Cosmic.pink,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;
  const _MetCard(this.label, this.value, this.sub, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color.withValues(alpha: isDark ? 0.12 : 0.07),
              color.withValues(alpha: isDark ? 0.05 : 0.03),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.22)),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: 0.06), blurRadius: 6),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: color,
                ),
              ),
            ),
            Text(
              sub,
              style: TextStyle(
                fontSize: 8,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 1),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
