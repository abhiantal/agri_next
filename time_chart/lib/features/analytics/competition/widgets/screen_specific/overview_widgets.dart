// ============================================================
// FILE: lib/features/competition/widgets/screen_specific/overview_widgets.dart
// Widgets for Competition Overview Screen
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_widgets.dart';
import '../common/competition_helpers.dart';
import '../../models/competition_model.dart';
import '../common/competition_shared_widgets.dart';
import '../../../../../widgets/bar_progress_indicator.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../../user_profile/view_profile/screens/user_profile_screen.dart';

// ============================================================
// STATS SUMMARY CARD

// ============================================================
// STATS SUMMARY CARD
// ============================================================
class StatsSummaryCard extends StatelessWidget {
  final int totalPoints;
  final int totalRewards;
  final double completionRate;
  final int currentStreak;

  const StatsSummaryCard({
    super.key,
    required this.totalPoints,
    required this.totalRewards,
    required this.completionRate,
    required this.currentStreak,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                  colorScheme.surfaceContainer.withValues(alpha: 0.2),
                ]
              : [
                  Colors.white.withValues(alpha: 0.9),
                  Colors.white.withValues(alpha: 0.6),
                ],
        ),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.black.withValues(alpha: 0.05),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: 0.1),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _buildStatItem(
            icon: Icons.auto_awesome_rounded,
            value: ScoreHelper.format(totalPoints),
            label: 'Total Pts',
            color: colorScheme.primary,
            isDark: isDark,
          ),
          _buildDivider(isDark),
          _buildStatItem(
            icon: Icons.workspace_premium_rounded,
            value: totalRewards.toString(),
            label: 'Rewards',
            color: const Color(0xFFFBBF24),
            isDark: isDark,
          ),
          _buildDivider(isDark),
          _buildStatItem(
            icon: Icons.incomplete_circle_rounded,
            value: '${completionRate.toStringAsFixed(0)}%',
            label: 'Avg Rate',
            color: colorScheme.secondary,
            isDark: isDark,
          ),
          _buildDivider(isDark),
          _buildStatItem(
            icon: Icons.local_fire_department_rounded,
            value: currentStreak.toString(),
            label: 'Top Streak',
            color: const Color(0xFFF97316),
            isDark: isDark,
            suffix: 'd',
          ),
        ],
      ),
    );
  }

  Widget _buildDivider(bool isDark) {
    return Container(
      height: 48,
      width: 1.5,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            isDark ? Colors.white24 : Colors.black12,
            Colors.transparent,
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
    required bool isDark,
    String suffix = '',
  }) {
    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  color.withValues(alpha: 0.25),
                  color.withValues(alpha: 0.05),
                ],
              ),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.3), width: 1),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: isDark ? Colors.white : Colors.black87,
                  letterSpacing: -0.5,
                ),
              ),
              if (suffix.isNotEmpty) ...[
                const SizedBox(width: 2),
                Text(
                  suffix,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white60 : Colors.black54,
              letterSpacing: 0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// COMPETITOR AVATAR STRIP
// ============================================================
class CompetitorAvatarStrip extends StatelessWidget {
  final List<CompetitorData> competitors;
  final String? selectedId;
  final Function(CompetitorData) onTap;
  final VoidCallback onAddTap;
  final int maxDisplay;

  const CompetitorAvatarStrip({
    super.key,
    required this.competitors,
    this.selectedId,
    required this.onTap,
    required this.onAddTap,
    this.maxDisplay = 5,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayList = competitors.take(maxDisplay).toList();

    return SizedBox(
      height: 125,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: displayList.length + 1,
        itemBuilder: (context, index) {
          if (index == displayList.length) {
            return _AddCompetitorCard(onTap: onAddTap, isDark: isDark);
          }

          final competitor = displayList[index];
          return Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _CompetitorAvatarItem(
              competitor: competitor,
              isSelected: selectedId == competitor.id,
              onTap: () => onTap(competitor),
              isDark: isDark,
            ),
          );
        },
      ),
    );
  }
}

class _AddCompetitorCard extends StatelessWidget {
  final VoidCallback onTap;
  final bool isDark;

  const _AddCompetitorCard({required this.onTap, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        width: 80,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colorScheme.outlineVariant,
            style: BorderStyle.solid,
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_add_rounded,
                color: colorScheme.primary,
                size: 20,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Add',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompetitorAvatarItem extends StatelessWidget {
  final CompetitorData competitor;
  final bool isSelected;
  final VoidCallback onTap;
  final bool isDark;

  const _CompetitorAvatarItem({
    required this.competitor,
    required this.isSelected,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        width: 80,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.secondary.withValues(alpha: 0.1)
              : colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? colorScheme.secondary
                : colorScheme.outlineVariant,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                PulseAvatar(
                  imageUrl: competitor.profileUrl,
                  name: competitor.name,
                  size: 40,
                  borderGradient: competitor.globalRank == 1
                      ? const [Color(0xFFFBBF24), Color(0xFFF59E0B)]
                      : const [Color(0xFF3B82F6), Color(0xFF06B6D4)],
                  showPulse: false,
                  userId: competitor.id,
                ),
                if (competitor.globalRank <= 3)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: RankBadge(rank: competitor.globalRank, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              competitor.name.length > 6
                  ? '${competitor.name.substring(0, 5)}...'
                  : competitor.name,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected
                    ? colorScheme.secondary
                    : (isDark ? Colors.white : Colors.black87),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              ScoreHelper.format(competitor.totalScore),
              style: TextStyle(
                fontSize: 10,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// PROGRESS GRID CARD
// ============================================================
class ProgressGridCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final double progress;
  final String value;
  final String subtitle;
  final List<Color> gradientColors;
  final VoidCallback? onTap;

  const ProgressGridCard({
    super.key,
    required this.title,
    required this.icon,
    required this.progress,
    required this.value,
    required this.subtitle,
    required this.gradientColors,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap != null
          ? () {
              HapticFeedback.lightImpact();
              onTap!();
            }
          : null,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    gradientColors.first.withValues(alpha: 0.15),
                    gradientColors.last.withValues(alpha: 0.05),
                  ]
                : [
                    gradientColors.first.withValues(alpha: 0.1),
                    Colors.white.withValues(alpha: 0.8),
                  ],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: gradientColors.first.withValues(alpha: isDark ? 0.3 : 0.15),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: gradientColors.first.withValues(alpha: 0.1),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradientColors,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: gradientColors.first.withValues(alpha: 0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : Colors.black87,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                CustomProgressIndicator(
                  progress: progress / 100,
                  width: double.infinity,
                  baseHeight: 8,
                  backgroundColor: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.05),
                  progressColor: gradientColors.first,
                  borderRadius: 8,
                  progressBarName: '',
                  progressLabelDisplay: ProgressLabelDisplay.none,
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: gradientColors.first,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// ACTIVITY TIMELINE TILE
// ============================================================
class ActivityTimelineTile extends StatelessWidget {
  final ActivityEvent event;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onAvatarTap;

  const ActivityTimelineTile({
    super.key,
    required this.event,
    required this.isSelected,
    required this.onTap,
    this.onAvatarTap,
  });

  void _navigateToProfile(BuildContext context, String targetUserId) {
    if (targetUserId.trim().isEmpty) return;

    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId != null && currentUserId == targetUserId.trim()) {
      try {
        context.push('/profile');
      } catch (_) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const UserProfileScreen()),
        );
      }
      return;
    }

    try {
      context.pushNamed(
        'otherUserProfileScreen',
        pathParameters: {'userId': targetUserId.trim()},
      );
    } catch (_) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => UserProfileScreen(userId: targetUserId.trim()),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? event.typeColor.withValues(alpha: 0.1)
              : (isDark
                    ? Colors.white10
                    : Colors.black.withValues(alpha: 0.03)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? event.typeColor
                : (isDark ? Colors.white10 : Colors.black12),
          ),
        ),
        child: Row(
          children: [
            // Avatar
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap:
                  onAvatarTap ??
                  () => _navigateToProfile(context, event.userId),
              child: ProfileAvatar(
                imageUrl: event.userAvatar,
                fallbackText: event.userName,
                size: 40,
                borderColor: event.typeColor,
                borderWidth: 2,
                userId: event.userId,
                onTap:
                    onAvatarTap ??
                    () => _navigateToProfile(context, event.userId),
              ),
            ),
            const SizedBox(width: 12),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          event.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      if (event.points > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFFBBF24,
                            ).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 10,
                                color: Color(0xFFFBBF24),
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '+${event.points}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFFBBF24),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${event.userName} • ${event.timeAgo}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),

            // Type icon
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: event.typeColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(event.typeIcon, color: event.typeColor, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}
