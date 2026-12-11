import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../features/analytics/dashboard/repositories/user_dashboard_repository.dart';
import '../../features/analytics/dashboard/services/performance_report_service.dart';
import '../../services/supabase_service.dart';
import '../../subscription/models/subscription_models.dart';
import '../../subscription/screens/gamified_rewards_plan_screen.dart';
import '../../subscription/screens/manage_squad_screen.dart';
import '../../subscription/screens/subscription_plan_screen.dart';
import '../../subscription/services/entitlement_guard.dart';
import '../../subscription/services/squad_service.dart';
import '../../user_profile/create_edit_profile/profile_models.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/logger.dart';
import '../../widgets/futuristic_loading_indicator.dart';

/// Representation of a 30-day monthly audit cycle starting from user signup.
class MonthlyReportCycle {
  final int cycleNumber;
  final DateTime startDate;
  final DateTime endDate;
  final bool isCurrent;

  const MonthlyReportCycle({
    required this.cycleNumber,
    required this.startDate,
    required this.endDate,
    required this.isCurrent,
  });

  String get label => 'Cycle $cycleNumber';

  String get periodString {
    final f = DateFormat('dd MMM yyyy');
    return '${f.format(startDate)} – ${f.format(endDate)}';
  }
}

/// Screen presenting all monetization and membership options:
/// 1. Subscription & Sachet Plans (Free, Pro, Ultimate Elite, Sachet Passes)
/// 2. Study Squad (4-Member Shared Plan)
/// 3. Gamified Pro Rewards (7-Day Streak & Referral Program)
/// 4. Monthly Performance Report (Cycle-based PDF audit calculated from user signup)
class AllPlansScreen extends StatefulWidget {
  const AllPlansScreen({super.key});

  static Route<void> route() {
    return MaterialPageRoute<void>(builder: (_) => const AllPlansScreen());
  }

  @override
  State<AllPlansScreen> createState() => _AllPlansScreenState();
}

class _AllPlansScreenState extends State<AllPlansScreen> {
  int _selectedCycleIndex = 0;
  bool _isGeneratingPdf = false;
  String _statusMessage = '';
  bool _didAutoSelectCurrentCycle = false;
  Future<Squad?>? _squadFuture;
  String? _cachedSquadUserId;

  Future<Squad?> _getSquadFuture(String userId) {
    if (userId.isEmpty) return Future.value(null);
    if (_squadFuture == null || _cachedSquadUserId != userId) {
      _cachedSquadUserId = userId;
      _squadFuture = SquadService().getSquadForUser(userId);
    }
    return _squadFuture!;
  }

  /// Calculates contiguous 1-month cycles starting from the user's signup date up to today.
  List<MonthlyReportCycle> _calculateMonthlyCycles(DateTime signupDate) {
    final now = DateTime.now();
    final cycles = <MonthlyReportCycle>[];

    DateTime currentStart = DateTime(
      signupDate.year,
      signupDate.month,
      signupDate.day,
    );
    int cycleNum = 1;

    while (true) {
      int targetMonth = currentStart.month + 1;
      int targetYear = currentStart.year;
      if (targetMonth > 12) {
        targetMonth = 1;
        targetYear += 1;
      }

      final daysInNextMonth = DateTime(targetYear, targetMonth + 1, 0).day;
      final anchorDay = signupDate.day > daysInNextMonth
          ? daysInNextMonth
          : signupDate.day;

      final nextCycleStart = DateTime(targetYear, targetMonth, anchorDay);
      final currentEnd = nextCycleStart.subtract(const Duration(seconds: 1));

      final isCurrent =
          now.isAfter(currentStart) &&
          (now.isBefore(nextCycleStart) ||
              now.isAtSameMomentAs(nextCycleStart));

      cycles.add(
        MonthlyReportCycle(
          cycleNumber: cycleNum,
          startDate: currentStart,
          endDate: currentEnd,
          isCurrent: isCurrent,
        ),
      );

      // Stop once we have reached or exceeded the current real-time timestamp (or safety max 120 cycles)
      if (nextCycleStart.isAfter(now) || cycleNum >= 120) {
        break;
      }

      currentStart = nextCycleStart;
      cycleNum++;
    }

    return cycles;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final userProfileProvider = context.watch<ProfileProvider>();
    final profile =
        userProfileProvider.currentProfile ?? userProfileProvider.myProfile;
    final signupDate =
        profile?.createdAt ??
        DateTime.tryParse(
          SupabaseService.instance.client.auth.currentUser?.createdAt ?? '',
        ) ??
        DateTime.now();
    final cycles = _calculateMonthlyCycles(signupDate);

    if (!_didAutoSelectCurrentCycle && cycles.isNotEmpty) {
      _selectedCycleIndex = cycles.length - 1;
      _didAutoSelectCurrentCycle = true;
    }
    if (_selectedCycleIndex >= cycles.length) {
      _selectedCycleIndex = (cycles.length - 1).clamp(0, cycles.length - 1);
    }
    final selectedCycle = cycles.isNotEmpty
        ? cycles[_selectedCycleIndex]
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plans & Memberships'),
        centerTitle: true,
        elevation: 0,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32, top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top Header Banner
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Choose Your Experience',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Flexible plans, shared squad savings, or earn 100% free Pro access through daily consistency.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // 1. Core Subscription Plan Card
              _buildSubscriptionCard(context),

              const SizedBox(height: 8),

              // 2. Study Squad Card (Active Squad or Join/Create)
              _buildSquadCard(context),

              const SizedBox(height: 8),

              // 3. Free Gamified Pro Rewards Card
              _buildGamifiedRewardsCard(context),

              const SizedBox(height: 8),

              // 4. Monthly Performance Report Card (Monthly cycles starting from signup date)
              if (selectedCycle != null)
                _buildMonthlyPerformanceReportCard(
                  context: context,
                  profile: profile,
                  signupDate: signupDate,
                  cycles: cycles,
                  selectedCycle: selectedCycle,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Builds the Monthly Performance Report export section
  Widget _buildMonthlyPerformanceReportCard({
    required BuildContext context,
    required UserProfile? profile,
    required DateTime signupDate,
    required List<MonthlyReportCycle> cycles,
    required MonthlyReportCycle selectedCycle,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    const brandGold = Color(0xFFD4A843);
    const brandNavy = Color(0xFF1E2A3E);

    final formattedSignup = DateFormat('dd MMMM yyyy').format(signupDate);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: isDark ? 2 : 3,
      shadowColor: brandGold.withValues(alpha: isDark ? 0.25 : 0.15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: brandGold.withValues(alpha: isDark ? 0.45 : 0.35),
          width: 1.3,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [colorScheme.surface, brandNavy.withValues(alpha: 0.3)]
                  : [colorScheme.surface, brandGold.withValues(alpha: 0.06)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row: Icon + Title & Badges
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: brandGold.withValues(alpha: isDark ? 0.22 : 0.14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: brandGold.withValues(alpha: isDark ? 0.5 : 0.35),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      Icons.analytics_rounded,
                      color: brandGold,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Monthly Performance Report',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: brandGold.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: brandGold.withValues(alpha: 0.4),
                                  width: 0.8,
                                ),
                              ),
                              child: const Text(
                                'Monthly Cycle',
                                style: TextStyle(
                                  color: brandGold,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Comprehensive 8-page productivity, psychological AI mindset, and habit audit.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Signup Date & Cycle Tracker Banner
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.4,
                        )
                      : colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.65,
                        ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.verified_user_rounded,
                          size: 15,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Member since: $formattedSignup',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: brandGold.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'Cycle ${selectedCycle.cycleNumber} of ${cycles.length}',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: brandGold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Cycle Selector (Dropdown if multiple, or informative row if 1)
                    if (cycles.length > 1) ...[
                      Text(
                        'Select Audit Cycle Period:',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.scaffoldBackgroundColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            value: _selectedCycleIndex,
                            isExpanded: true,
                            icon: const Icon(Icons.arrow_drop_down_rounded),
                            items: cycles.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final c = entry.value;
                              return DropdownMenuItem<int>(
                                value: idx,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Cycle ${c.cycleNumber}: ${c.periodString}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: c.isCurrent
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.isCurrent
                                            ? colorScheme.primaryContainer
                                            : colorScheme
                                                  .surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        c.isCurrent ? 'Current' : 'Closed',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                          color: c.isCurrent
                                              ? colorScheme.onPrimaryContainer
                                              : colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            onChanged: _isGeneratingPdf
                                ? null
                                : (val) {
                                    if (val != null) {
                                      setState(() => _selectedCycleIndex = val);
                                    }
                                  },
                          ),
                        ),
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_month_rounded,
                            size: 14,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Current Cycle: ${selectedCycle.periodString} (In Progress)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Highlights list
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildReportPill(
                    Icons.description_rounded,
                    '8-Page Audit',
                    colorScheme,
                    isDark,
                  ),
                  _buildReportPill(
                    Icons.psychology_rounded,
                    'AI Mindset Analysis',
                    colorScheme,
                    isDark,
                  ),
                  _buildReportPill(
                    Icons.insights_rounded,
                    'Streaks & Mood',
                    colorScheme,
                    isDark,
                  ),
                  _buildReportPill(
                    Icons.military_tech_rounded,
                    'Verified Certificate',
                    colorScheme,
                    isDark,
                  ),
                ],
              ),

              if (_isGeneratingPdf) ...[
                const SizedBox(height: 14),
                const FuturisticLinearLoadingIndicator(
                  minHeight: 4,
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                ),
                const SizedBox(height: 6),
                Center(
                  child: Text(
                    _statusMessage.isNotEmpty
                        ? _statusMessage
                        : 'Generating PDF report...',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _isGeneratingPdf
                          ? null
                          : () => _handleGenerateReport(
                              selectedCycle,
                              profile: profile,
                              share: true,
                            ),
                      icon: _isGeneratingPdf
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: FuturisticLoadingIndicator(
                                strokeWidth: 2,
                                radius: 7,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.share_rounded, size: 17),
                      label: Text(
                        _isGeneratingPdf
                            ? 'Generating...'
                            : 'Export Cycle ${selectedCycle.cycleNumber} Report',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: brandGold,
                        foregroundColor: Colors.black87,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _isGeneratingPdf
                        ? null
                        : () => _handleGenerateReport(
                            selectedCycle,
                            profile: profile,
                            share: false,
                          ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: BorderSide(color: brandGold.withValues(alpha: 0.5)),
                    ),
                    child: const Icon(
                      Icons.print_rounded,
                      size: 18,
                      color: brandGold,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportPill(
    IconData icon,
    String label,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: colorScheme.primary),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleGenerateReport(
    MonthlyReportCycle cycle, {
    required UserProfile? profile,
    required bool share,
  }) async {
    if (!EntitlementGuard.canExportAnalyticsPdf(context: context)) return;

    setState(() {
      _isGeneratingPdf = true;
      _statusMessage = 'Connecting to analytics engine...';
    });

    try {
      final userId = SupabaseService.instance.currentUserId;
      if (userId == null) {
        AppSnackbar.error('Please log in to generate report');
        return;
      }

      final dashboardRepo = UserDashboardRepository();
      var dashboard = await dashboardRepo.getUserDashboardByUserId(userId);

      if (dashboard == null) {
        AppSnackbar.error('Could not load dashboard data for report.');
        return;
      }

      // Stamp dashboard with cycle startDate for member since / cycle date rendering
      dashboard = dashboard.copyWith(createdAt: cycle.startDate);

      // Resolve user display name, email and avatar image bytes
      String userName = 'Valued Member';
      String? userEmail;
      Uint8List? profileBytes;

      if (profile != null) {
        if (profile.displayName.trim().isNotEmpty) {
          userName = profile.displayName.trim();
        } else if (profile.username.trim().isNotEmpty) {
          userName = profile.username.trim();
        }
        userEmail = profile.email;

        if (profile.profileUrl != null && profile.profileUrl!.isNotEmpty) {
          try {
            final uri = Uri.parse(profile.profileUrl!);
            final response = await http.get(uri);
            if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
              profileBytes = response.bodyBytes;
            }
          } catch (_) {}
        }
      }

      if (userName == 'Valued Member') {
        final user = SupabaseService.instance.client.auth.currentUser;
        if (user != null) {
          userEmail ??= user.email;
          final meta = user.userMetadata;
          final name =
              meta?['display_name'] ?? meta?['full_name'] ?? meta?['name'];
          if (name != null && name.toString().trim().isNotEmpty) {
            userName = name.toString().trim();
          }
        }
      }

      final pdfBytes = await PerformanceReportService.generate(
        dashboard: dashboard,
        userName: userName,
        userEmail: userEmail,
        profileImageBytes: profileBytes,
        generateAiAnalysis: true,
        onProgress: (step, total, msg) {
          if (mounted) {
            setState(() => _statusMessage = msg);
          }
        },
      );

      final fileName =
          '${userName.replaceAll(' ', '_')}_Cycle_${cycle.cycleNumber}_Report.pdf';

      if (share) {
        await Printing.sharePdf(bytes: pdfBytes, filename: fileName);
      } else {
        await Printing.layoutPdf(
          onLayout: (PdfPageFormat format) async => pdfBytes,
          name: fileName,
        );
      }

      if (mounted) {
        AppSnackbar.success(
          'Report ready',
          description:
              'Cycle ${cycle.cycleNumber} performance report generated successfully.',
        );
      }
    } catch (e, s) {
      logE('Report generation failed', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Failed to generate report',
          description:
              'Unable to generate cycle performance report. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isGeneratingPdf = false);
      }
    }
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  Widget _buildSubscriptionCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final userProfileProvider = context.watch<ProfileProvider>();
    final profile =
        userProfileProvider.currentProfile ?? userProfileProvider.myProfile;
    final tier = SubscriptionTier.fromString(profile?.subscriptionTier);
    final entitlements = UserEntitlements.fromProfile(
      tierString: profile?.subscriptionTier,
      expiresAtIso: profile?.subscriptionExpiresAt?.toIso8601String(),
    );

    final isPaid = tier != SubscriptionTier.free;
    final accentColor = isPaid ? tier.badgeColor : colorScheme.primary;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: isDark ? 2 : 3,
      shadowColor: accentColor.withValues(alpha: isDark ? 0.25 : 0.15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: accentColor.withValues(alpha: isDark ? 0.4 : 0.25),
          width: isPaid ? 1.5 : 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () {
            Plan3dCardCarouselDialog.show(context, currentTier: tier.dbValue);
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        colorScheme.surface,
                        accentColor.withValues(alpha: isPaid ? 0.14 : 0.08),
                      ]
                    : [
                        colorScheme.surface,
                        accentColor.withValues(alpha: isPaid ? 0.09 : 0.05),
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Icon + Title & Tag + Action Button
                Row(
                  children: [
                    // Avatar / Tier Badge Icon
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(
                          alpha: isDark ? 0.2 : 0.12,
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: accentColor.withValues(
                            alpha: isDark ? 0.5 : 0.35,
                          ),
                          width: 1.2,
                        ),
                      ),
                      child: Icon(
                        isPaid
                            ? Icons.workspace_premium_rounded
                            : Icons.auto_awesome_rounded,
                        color: accentColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Tier Title & Badge
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  tier.displayName,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: colorScheme.onSurface,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(
                                    alpha: isDark ? 0.25 : 0.15,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: accentColor.withValues(
                                      alpha: isDark ? 0.6 : 0.45,
                                    ),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  tier.badgeName.toUpperCase(),
                                  style: TextStyle(
                                    color: accentColor,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Icon(
                                isPaid
                                    ? Icons.schedule_rounded
                                    : Icons.bolt_rounded,
                                size: 14,
                                color: isPaid
                                    ? (isDark
                                          ? const Color(0xFF34D399)
                                          : const Color(0xFF059669))
                                    : colorScheme.primary,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  isPaid
                                      ? entitlements.remainingTimeText
                                      : 'Starting at ₹9 UPI • Unlimited AI & Tasks',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isPaid
                                        ? (isDark
                                              ? const Color(0xFF34D399)
                                              : const Color(0xFF059669))
                                        : colorScheme.onSurfaceVariant,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Action Button
                    ElevatedButton(
                      onPressed: () {
                        Plan3dCardCarouselDialog.show(
                          context,
                          currentTier: tier.dbValue,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isPaid
                            ? (isDark
                                  ? tier.badgeColor.withValues(alpha: 0.22)
                                  : tier.badgeColor.withValues(alpha: 0.16))
                            : colorScheme.primary,
                        foregroundColor: isPaid
                            ? tier.badgeColor
                            : colorScheme.onPrimary,
                        elevation: isPaid ? 0 : 2,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: isPaid
                              ? BorderSide(
                                  color: tier.badgeColor.withValues(
                                    alpha: 0.45,
                                  ),
                                )
                              : BorderSide.none,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!isPaid) ...[
                            const Icon(Icons.bolt_rounded, size: 16),
                            const SizedBox(width: 3),
                          ],
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              isPaid ? 'Manage' : 'Upgrade',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: isPaid
                                    ? tier.badgeColor
                                    : colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Subtle Bottom Divider
                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? colorScheme.outlineVariant.withValues(alpha: 0.2)
                      : colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),

                const SizedBox(height: 10),

                // Perks Quick Row
                Row(
                  children:
                      (isPaid
                              ? const [
                                  '✓ Unlimited Tasks',
                                  '✓ AI Mentor',
                                  '✓ Cloud Sync',
                                ]
                              : const [
                                  '⚡ 1-Tap UPI Passes',
                                  '🤖 AI Chat',
                                  '📊 Full Analytics',
                                ])
                          .map(
                            (perk) => Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isPaid
                                        ? accentColor.withValues(
                                            alpha: isDark ? 0.12 : 0.08,
                                          )
                                        : (isDark
                                              ? colorScheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.45)
                                              : colorScheme
                                                    .surfaceContainerHighest
                                                    .withValues(alpha: 0.7)),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isPaid
                                          ? accentColor.withValues(alpha: 0.25)
                                          : colorScheme.outlineVariant
                                                .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      perk,
                                      style: TextStyle(
                                        color: isPaid
                                            ? accentColor
                                            : colorScheme.onSurfaceVariant,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Squad Card — Displays user's squad membership or squad plan options
  Widget _buildSquadCard(BuildContext context) {
    final userProfileProvider = context.watch<ProfileProvider>();
    final profile =
        userProfileProvider.currentProfile ?? userProfileProvider.myProfile;
    final userId = profile?.id ?? profile?.userId ?? '';

    final tierStr = profile?.subscriptionTier.toLowerCase().trim() ?? '';
    final isExplicitSquadTier = tierStr == 'study_squad' || tierStr == 'squad';

    return FutureBuilder<Squad?>(
      future: _getSquadFuture(userId),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          // Gracefully fall back to standard squad state if network fails
        }
        final squad = snapshot.hasError ? null : snapshot.data;
        final hasSquad =
            isExplicitSquadTier || (squad != null && !squad.isExpired);

        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        const accentColor = Color(0xFFA78BFA); // Violet / Squad Accent
        const primaryColor = Color(0xFF7C3AED);

        final isHost = squad == null || squad.ownerId == userId;
        final filledCount = squad?.filledSlots ?? (hasSquad ? 1 : 0);

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          elevation: isDark ? 2 : 3,
          shadowColor: primaryColor.withValues(alpha: isDark ? 0.3 : 0.18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: primaryColor.withValues(alpha: isDark ? 0.45 : 0.3),
              width: 1.4,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: () =>
                  Navigator.of(context).push(ManageSquadScreen.route()),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [
                            colorScheme.surface,
                            primaryColor.withValues(alpha: 0.16),
                          ]
                        : [
                            colorScheme.surface,
                            primaryColor.withValues(alpha: 0.09),
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Row: Icon + Title & Tag + Action Button
                    Row(
                      children: [
                        // Squad Icon
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(
                              alpha: isDark ? 0.22 : 0.14,
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: accentColor.withValues(
                                alpha: isDark ? 0.55 : 0.4,
                              ),
                              width: 1.2,
                            ),
                          ),
                          child: const Icon(
                            Icons.groups_rounded,
                            color: accentColor,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Title & Badge
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Squad Plan',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            color: colorScheme.onSurface,
                                            fontSize: 16.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.2,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primaryColor.withValues(
                                        alpha: isDark ? 0.25 : 0.15,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: accentColor.withValues(
                                          alpha: isDark ? 0.6 : 0.45,
                                        ),
                                        width: 1,
                                      ),
                                    ),
                                    child: Text(
                                      hasSquad
                                          ? (isHost ? 'HOST' : 'MEMBER')
                                          : '4 ACCOUNTS',
                                      style: const TextStyle(
                                        color: accentColor,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.people_outline_rounded,
                                    size: 14,
                                    color: accentColor,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      hasSquad
                                          ? '$filledCount / ${Squad.maxSlots} Accounts Active • Tap to Manage'
                                          : 'Share Ultimate Elite with 4 friends at ₹299',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: isDark
                                                ? accentColor
                                                : primaryColor,
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Action Button
                        ElevatedButton(
                          onPressed: () => Navigator.of(
                            context,
                          ).push(ManageSquadScreen.route()),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            elevation: 2,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                hasSquad ? 'Manage' : 'Join / Create',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 3),
                              const Icon(
                                Icons.arrow_forward_ios_rounded,
                                size: 12,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Subtle Bottom Divider
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: isDark
                          ? colorScheme.outlineVariant.withValues(alpha: 0.2)
                          : colorScheme.outlineVariant.withValues(alpha: 0.35),
                    ),

                    const SizedBox(height: 10),

                    // Squad Perks Row
                    Row(
                      children:
                          const [
                                '✓ 4 Individual Accounts',
                                '✓ 👑 Ultimate Elite',
                                '✓ Shared Sync',
                              ]
                              .map(
                                (perk) => Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: primaryColor.withValues(
                                          alpha: isDark ? 0.12 : 0.08,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: accentColor.withValues(
                                            alpha: 0.25,
                                          ),
                                        ),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          perk,
                                          style: TextStyle(
                                            color: isDark
                                                ? accentColor
                                                : primaryColor,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGamifiedRewardsCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const accentColor = Color(0xFF10B981); // Emerald Rewards Accent

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: isDark ? 2 : 3,
      shadowColor: accentColor.withValues(alpha: isDark ? 0.25 : 0.15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: accentColor.withValues(alpha: isDark ? 0.4 : 0.25),
          width: 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => _navigateTo(context, const GamifiedRewardsScreen()),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [colorScheme.surface, accentColor.withValues(alpha: 0.12)]
                    : [
                        colorScheme.surface,
                        accentColor.withValues(alpha: 0.08),
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: Icon + Title & Tag + Action Button
                Row(
                  children: [
                    // Rewards Trophy / Flame Icon
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(
                          alpha: isDark ? 0.2 : 0.12,
                        ),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: accentColor.withValues(
                            alpha: isDark ? 0.5 : 0.35,
                          ),
                          width: 1.2,
                        ),
                      ),
                      child: const Icon(
                        Icons.card_giftcard_rounded,
                        color: accentColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),

                    // Title & Badge
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Free Pro Rewards',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    color: colorScheme.onSurface,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(
                                    alpha: isDark ? 0.25 : 0.15,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: accentColor.withValues(
                                      alpha: isDark ? 0.6 : 0.45,
                                    ),
                                    width: 1,
                                  ),
                                ),
                                child: const Text(
                                  '₹0 FREE',
                                  style: TextStyle(
                                    color: accentColor,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              const Icon(
                                Icons.local_fire_department_rounded,
                                size: 14,
                                color: accentColor,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '7-Day Consistency & Referral Program',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: isDark
                                        ? const Color(0xFF34D399)
                                        : const Color(0xFF059669),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Action Button
                    ElevatedButton(
                      onPressed: () =>
                          _navigateTo(context, const GamifiedRewardsScreen()),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark
                            ? accentColor.withValues(alpha: 0.22)
                            : accentColor.withValues(alpha: 0.16),
                        foregroundColor: accentColor,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: accentColor.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: accentColor,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Earn Free',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              color: accentColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Subtle Bottom Divider
                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? colorScheme.outlineVariant.withValues(alpha: 0.2)
                      : colorScheme.outlineVariant.withValues(alpha: 0.35),
                ),

                const SizedBox(height: 10),

                // Perks Quick Row
                Row(
                  children:
                      const [
                            '🔥 15 Days Free Pro (Streak)',
                            '🎁 30 Days Pro (Referrals)',
                          ]
                          .map(
                            (perk) => Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accentColor.withValues(
                                      alpha: isDark ? 0.12 : 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: accentColor.withValues(
                                        alpha: 0.25,
                                      ),
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      perk,
                                      style: TextStyle(
                                        color: accentColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                          .toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
