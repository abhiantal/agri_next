import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:url_launcher/url_launcher.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const String _appName = 'Time Chart';
  static const String _version = 'Version 1.0.0+1 (Production Release)';
  static const String _companyName = 'NextGen Technologies';
  static const String _developerName = 'A. K. Antal';
  static const String _supportEmail = AppLinks.supportEmail;
  static const String _developerEmail = AppLinks.developerEmail;
  static const String _websiteUrl = AppLinks.officialWebsiteUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'About Time Chart',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          _buildAppHeroHeader(theme, isDark),
          const SizedBox(height: 24),

          _buildSectionHeader(
            theme,
            'COMPANY & DEVELOPER',
            Icons.business_rounded,
          ),
          const SizedBox(height: 12),
          _buildCompanyAndDeveloperCard(theme, isDark),
          const SizedBox(height: 24),

          _buildSectionHeader(
            theme,
            'CONTACT & SUPPORT',
            Icons.headset_mic_rounded,
          ),
          const SizedBox(height: 12),
          _buildContactCard(
            context: context,
            theme: theme,
            isDark: isDark,
            title: 'Customer Support',
            email: _supportEmail,
            subtitle:
                'For help, bug reports, feature requests & general support',
            icon: Icons.support_agent_rounded,
            accentColor: const Color(0xFF4FACFE),
          ),
          const SizedBox(height: 10),
          _buildContactCard(
            context: context,
            theme: theme,
            isDark: isDark,
            title: 'Lead Developer Contact',
            email: _developerEmail,
            subtitle:
                'Direct technical contact with $_developerName for development inquiries',
            icon: Icons.code_rounded,
            accentColor: const Color(0xFF667EEA),
          ),
          const SizedBox(height: 10),
          _buildActionTile(
            context: context,
            theme: theme,
            isDark: isDark,
            icon: Icons.language_rounded,
            color: const Color(0xFF00F2FE),
            title: 'Official Website',
            subtitle: _websiteUrl,
            onTap: () => _openExternalOrCopy(
              _websiteUrl,
              'Website link copied to clipboard',
            ),
          ),
          const SizedBox(height: 28),

          _buildSectionHeader(theme, 'ALL 16 CORE MODULES', Icons.apps_rounded),
          const SizedBox(height: 12),
          ..._buildFeatureList(theme, isDark),
          const SizedBox(height: 24),

          _buildSectionHeader(
            theme,
            'LEGAL, PRIVACY & POLICIES',
            Icons.policy_rounded,
          ),
          const SizedBox(height: 12),
          _buildActionTile(
            context: context,
            theme: theme,
            isDark: isDark,
            icon: Icons.description_rounded,
            color: const Color(0xFF4ECDC4),
            title: 'Terms, Privacy & Data Safety',
            subtitle:
                'Full 18 Terms clauses, Privacy Policy, UPI/Billing & Deletion rules (Offline)',
            onTap: () => context.pushNamed('termsAndConditionsScreen'),
          ),
          const SizedBox(height: 10),
          _buildActionTile(
            context: context,
            theme: theme,
            isDark: isDark,
            icon: Icons.rate_review_rounded,
            color: const Color(0xFFF093FB),
            title: 'Send Feedback & Suggestions',
            subtitle: 'Help NextGen Technologies improve Time Chart',
            onTap: () => context.pushNamed('feedbackScreen'),
          ),
          const SizedBox(height: 32),

          _buildFooterCredits(theme, isDark),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // APP HERO HEADER
  // ---------------------------------------------------------------------

  Widget _buildAppHeroHeader(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  const Color(0xFF667EEA).withValues(alpha: 0.2),
                  const Color(0xFF764BA2).withValues(alpha: 0.1),
                ]
              : [
                  const Color(0xFF667EEA).withValues(alpha: 0.12),
                  const Color(0xFF764BA2).withValues(alpha: 0.05),
                ],
        ),
        border: Border.all(
          color: const Color(0xFF667EEA).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFF667EEA), Color(0xFF764BA2)],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF667EEA).withValues(alpha: 0.4),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(
              Icons.timeline_rounded,
              size: 48,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _appName,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'By $_companyName',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              Text(
                _version,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Master your daily schedule, build lasting habits, challenge your peers, and visualize your personal growth with intelligent time analytics.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? Colors.white70 : Colors.black87,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // COMPANY & DEVELOPER CARD
  // ---------------------------------------------------------------------

  Widget _buildCompanyAndDeveloperCard(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.3 : 0.4,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF667EEA).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF667EEA).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.corporate_fare_rounded,
                  color: Color(0xFF667EEA),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _companyName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Independent Software Publisher • India • Local-First Productivity OS',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF4FACFE).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.person_pin_rounded,
                  color: Color(0xFF4FACFE),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _developerName,
                      style: GoogleFonts.playfairDisplay(
                        textStyle: theme.textTheme.titleMedium,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                        letterSpacing: 0.4,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Founder, Lead Developer & Grievance Officer • $_companyName',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _buildInfoChip(
                theme: theme,
                label: 'Offline-First SQLite',
                icon: Icons.offline_bolt_rounded,
              ),
              _buildInfoChip(
                theme: theme,
                label: 'Zero Ad Trackers',
                icon: Icons.verified_user_rounded,
              ),
              _buildInfoChip(
                theme: theme,
                label: 'Package: com.timechart.app',
                icon: Icons.android_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  static Future<void> _openExternalOrCopy(
    String url,
    String copyMessage,
  ) async {
    final uri = Uri.parse(url);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        Clipboard.setData(ClipboardData(text: url));
        HapticFeedback.lightImpact();
        AppSnackbar.success(copyMessage);
      }
    } catch (_) {
      Clipboard.setData(ClipboardData(text: url));
      HapticFeedback.lightImpact();
      AppSnackbar.success(copyMessage);
    }
  }

  Widget _buildInfoChip({
    required ThemeData theme,
    required String label,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.20),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: theme.colorScheme.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(ThemeData theme, String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
              color: theme.colorScheme.primary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // INTERACTIVE CONTACT CARD
  // ---------------------------------------------------------------------

  Widget _buildContactCard({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required String title,
    required String email,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
  }) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: email));
        HapticFeedback.lightImpact();
        AppSnackbar.success('Copied $email to clipboard');
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: isDark ? 0.3 : 0.4,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.25),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: accentColor, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.copy_rounded,
                              size: 11,
                              color: accentColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'COPY',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: accentColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? Colors.white60 : Colors.black54,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // ACTION TILE
  // ---------------------------------------------------------------------

  Widget _buildActionTile({
    required BuildContext context,
    required ThemeData theme,
    required bool isDark,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: isDark ? 0.25 : 0.35,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.dividerColor.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? Colors.white60 : Colors.black54,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // FOOTER CREDITS
  // ---------------------------------------------------------------------

  Widget _buildFooterCredits(ThemeData theme, bool isDark) {
    return Column(
      children: [
        const Divider(),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          children: [
            const Icon(
              Icons.favorite_rounded,
              color: Color(0xFFFF6B6B),
              size: 16,
            ),
            Text(
              'Crafted with passion for high achievers',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? Colors.white70 : Colors.black87,
              fontWeight: FontWeight.w500,
              fontSize: 11.5,
            ),
            children: [
              const TextSpan(text: 'Developed by '),
              TextSpan(
                text: _developerName,
                style: GoogleFonts.playfairDisplay(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                  color: theme.colorScheme.primary,
                ),
              ),
              const TextSpan(text: ' • $_companyName'),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 2),
        Text(
          '© ${DateTime.now().year} $_appName ($_companyName). All rights reserved.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: isDark ? Colors.white38 : Colors.black38,
            fontSize: 10,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // FEATURE DATA
  // ---------------------------------------------------------------------

  List<Widget> _buildFeatureList(ThemeData theme, bool isDark) {
    final features = <_Feature>[
      _Feature(
        icon: Icons.today_rounded,
        color: const Color(0xFF4CAF50),
        title: 'Day Tasks',
        description:
            'Plan focused single-day blocks with precise time windows, submission feedback, and performance point multipliers.',
      ),
      _Feature(
        icon: Icons.view_week_rounded,
        color: const Color(0xFF2196F3),
        title: 'Weekly Tasks',
        description:
            'Build persistent routines across custom days of the week, build consistency streaks, and analyze weekly score trends.',
      ),
      _Feature(
        icon: Icons.flag_rounded,
        color: const Color(0xFFFF9800),
        title: 'Vision Board & Long Goals',
        description:
            'Break down multi-week and annual ambitions into structured actionable milestones with step-by-step progress tracking.',
      ),
      _Feature(
        icon: Icons.shopping_bag_rounded,
        color: const Color(0xFFFF5E36),
        title: 'Bucket List',
        description:
            'Curate life aspirations, attach commemorative photos and memories, and track lifelong dreams checked off over time.',
      ),
      _Feature(
        icon: Icons.menu_book_rounded,
        color: const Color(0xFF8BC34A),
        title: 'Reflective Diary',
        description:
            'Secure daily private journal with emotion & mood tracking that locks end-of-day, preserving authentic memories.',
      ),
      _Feature(
        icon: Icons.public_rounded,
        color: const Color(0xFF00E5FF),
        title: 'Dashboard & Solar System 3D',
        description:
            'Comprehensive growth overview featuring 3D planetary habit visualizations, time allocation stats, and score heatmaps.',
      ),
      _Feature(
        icon: Icons.emoji_events_rounded,
        color: const Color(0xFFFFD700),
        title: 'Competitions & Battles',
        description:
            'Engage in head-to-head live productivity challenges with friends and rivals in real-time ranked matchups.',
      ),
      _Feature(
        icon: Icons.leaderboard_rounded,
        color: const Color(0xFFFFC107),
        title: 'Global Leaderboard',
        description:
            'Compete on global and regional standings, earn elite rank badges, and establish your consistency score.',
      ),
      _Feature(
        icon: Icons.school_rounded,
        color: const Color(0xFF3F51B5),
        title: 'Mentorship Connect',
        description:
            'Connect with trusted mentors or mentees, exchange transparent progress logs, and elevate your discipline.',
      ),
      _Feature(
        icon: Icons.people_rounded,
        color: const Color(0xFFFF2D55),
        title: 'Social Community',
        description:
            'Discover inspiring peers, celebrate major milestones, comment on achievements, and follow productive creators.',
      ),
      _Feature(
        icon: Icons.chat_bubble_rounded,
        color: const Color(0xFF00C6FF),
        title: 'Real-time Chat & Channels',
        description:
            'Instant messaging for 1-on-1 chats, group hubs, and broadcast community channels with rich media and task sharing.',
      ),
      _Feature(
        icon: Icons.video_call_rounded,
        color: const Color(0xFF26C6DA),
        title: 'Encrypted Voice & Video Calling',
        description:
            'Low-latency peer-to-peer WebRTC audio and video calling with native call notifications and background resilience.',
      ),
      _Feature(
        icon: Icons.edit_note_rounded,
        color: const Color(0xFF7C4DFF),
        title: 'StudyBook & Academic Canvas',
        description:
            'Digital notebook featuring freehand stylus canvas, Cornell templates, voice memos, and executive A4 PDF exports.',
      ),
      _Feature(
        icon: Icons.timer_rounded,
        color: const Color(0xFFFF7043),
        title: 'TimePromo Focus & Deep Work',
        description:
            'Pomodoro focus sprints, Zen Flow timers, custom countdown sessions, and task-linked study discipline tracking.',
      ),
      _Feature(
        icon: Icons.auto_awesome_rounded,
        color: const Color(0xFFD500F9),
        title: 'Nova AI Intelligent Copilot',
        description:
            'AI-assisted task feedback verification, structured goal breakdowns, daily diary reflection prompts, and personal advice.',
      ),
      _Feature(
        icon: Icons.notifications_active_rounded,
        color: const Color(0xFF78909C),
        title: 'Smart Notifications & Wake Alarms',
        description:
            'Customizable reminders, full-screen wake alarms, exact schedules, and spoken announcements (productivity use only).',
      ),
    ];

    return features
        .map(
          (feature) =>
              _FeatureCard(feature: feature, theme: theme, isDark: isDark),
        )
        .toList();
  }
}

// ---------------------------------------------------------------------
// REUSABLE FEATURE MODEL + WIDGET
// ---------------------------------------------------------------------

class _Feature {
  final IconData icon;
  final Color color;
  final String title;
  final String description;

  const _Feature({
    required this.icon,
    required this.color,
    required this.title,
    required this.description,
  });
}

class _FeatureCard extends StatelessWidget {
  final _Feature feature;
  final ThemeData theme;
  final bool isDark;

  const _FeatureCard({
    required this.feature,
    required this.theme,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: isDark ? 0.2 : 0.3,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: feature.color.withValues(alpha: 0.15)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: feature.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(feature.icon, color: feature.color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    feature.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    feature.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? Colors.white70 : Colors.black87,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
