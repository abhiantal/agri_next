import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:url_launcher/url_launcher.dart';

enum _LegalTabFilter { all, terms, privacy, deletion }

/// Comprehensive, offline-first Terms of Service and Privacy Policy screen
/// for Time Chart by NextGen Technologies, with structured sub-clauses (a, b, c...).
class TermsAndConditionsScreen extends StatefulWidget {
  const TermsAndConditionsScreen({super.key});

  @override
  State<TermsAndConditionsScreen> createState() =>
      _TermsAndConditionsScreenState();
}

class _TermsAndConditionsScreenState extends State<TermsAndConditionsScreen> {
  static const String _lastUpdated = 'December 2026';
  static const String _appVersion = '1.0.0 (Version 1)';
  static const String _appName = 'Time Chart';
  static const String _companyName = 'NextGen Technologies';
  static const String _developerName = 'A. K. Antal';
  static const String _supportEmail = AppLinks.supportEmail;
  static const String _developerEmail = AppLinks.developerEmail;

  static const Color _termsAccent = AppTheme.blueAccent;
  static const Color _privacyAccent = Color(0xFF10B981);
  static const Color _deletionAccent = Color(0xFFE11D48);

  _LegalTabFilter _filter = _LegalTabFilter.all;
  final Set<String> _collapsedIds = <String>{};

  bool _isExpanded(String id) => !_collapsedIds.contains(id);

  void _toggleClause(String id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_collapsedIds.contains(id)) {
        _collapsedIds.remove(id);
      } else {
        _collapsedIds.add(id);
      }
    });
  }

  void _toggleAll(List<String> visibleIds, bool currentlyAnyExpanded) {
    HapticFeedback.selectionClick();
    setState(() {
      if (currentlyAnyExpanded) {
        _collapsedIds.addAll(visibleIds);
      } else {
        _collapsedIds.removeAll(visibleIds);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final showTerms =
        _filter == _LegalTabFilter.all || _filter == _LegalTabFilter.terms;
    final showPrivacy =
        _filter == _LegalTabFilter.all || _filter == _LegalTabFilter.privacy;
    final showDeletion =
        _filter == _LegalTabFilter.all ||
        _filter == _LegalTabFilter.privacy ||
        _filter == _LegalTabFilter.deletion;

    final termsData = _termsSectionsData();
    final privacyData = _privacySectionsData();
    final deletionData = _deletionSectionsData();
    final visibleIds = <String>[
      if (showTerms) ...termsData.map((s) => s.id),
      if (showPrivacy) ...privacyData.map((s) => s.id),
      if (showDeletion) ...deletionData.map((s) => s.id),
    ];
    final anyExpanded = visibleIds.any(_isExpanded);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Terms & Privacy Policy',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeroHeader(context, theme, isDark),
                const SizedBox(height: 16),
                _buildFilterAndControlsBar(
                  theme: theme,
                  isDark: isDark,
                  visibleIds: visibleIds,
                  anyExpanded: anyExpanded,
                ),
                const SizedBox(height: 20),
                if (showTerms) ...[
                  _buildSectionHeaderBanner(
                    theme: theme,
                    isDark: isDark,
                    label: 'PART I • TERMS OF SERVICE (18 CLAUSES)',
                    subtitle:
                        'Usage rules, billing, AI disclaimers & legal terms',
                    accent: _termsAccent,
                    icon: Icons.gavel_rounded,
                  ),
                  const SizedBox(height: 12),
                  ...termsData.map(
                    (sec) => _TermSectionCard(
                      section: sec,
                      theme: theme,
                      isDark: isDark,
                      isExpanded: _isExpanded(sec.id),
                      onToggle: () => _toggleClause(sec.id),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (showPrivacy) ...[
                  _buildSectionHeaderBanner(
                    theme: theme,
                    isDark: isDark,
                    label: 'PART II • PRIVACY POLICY & DATA SAFETY (8 CLAUSES)',
                    subtitle:
                        'Collection scope, Android permissions & deletion rights',
                    accent: _privacyAccent,
                    icon: Icons.verified_user_rounded,
                  ),
                  const SizedBox(height: 12),
                  ...privacyData.map(
                    (sec) => _TermSectionCard(
                      section: sec,
                      theme: theme,
                      isDark: isDark,
                      isExpanded: _isExpanded(sec.id),
                      onToggle: () => _toggleClause(sec.id),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (showDeletion) ...[
                  _buildSectionHeaderBanner(
                    theme: theme,
                    isDark: isDark,
                    label:
                        'PART III • ACCOUNT & DATA DELETION & RETENTION (3 SECTIONS)',
                    subtitle:
                        'In-app, web & email deletion steps, clear data, and retention timelines',
                    accent: _deletionAccent,
                    icon: Icons.delete_sweep_rounded,
                  ),
                  const SizedBox(height: 12),
                  ...deletionData.map(
                    (sec) => _TermSectionCard(
                      section: sec,
                      theme: theme,
                      isDark: isDark,
                      isExpanded: _isExpanded(sec.id),
                      onToggle: () => _toggleClause(sec.id),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _buildContactCard(theme, isDark),
                const SizedBox(height: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // HERO HEADER & ACTION BAR
  // ---------------------------------------------------------------------

  Widget _buildHeroHeader(BuildContext context, ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  _termsAccent.withValues(alpha: 0.16),
                  AppTheme.cyanAccent.withValues(alpha: 0.05),
                ]
              : [
                  _termsAccent.withValues(alpha: 0.10),
                  AppTheme.cyanAccent.withValues(alpha: 0.04),
                ],
        ),
        border: Border.all(
          color: _termsAccent.withValues(alpha: isDark ? 0.30 : 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _termsAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'LEGAL & PRIVACY CHARTER',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: _termsAccent,
                  ),
                ),
              ),
              Text(
                'App Version $_appVersion • Last Updated: $_lastUpdated • Governing Law: India',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$_appName Terms of Service & Privacy Policy',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Published & Operated by $_companyName • Package ID: com.timechart.app',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'These legal terms and privacy disclosures govern your use of the $_appName mobile app, offline SQLite sync, billing passes, WebRTC calling, StudyBook canvas, and Nova AI features provided by $_companyName.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              height: 1.48,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildTrustChip(
                theme: theme,
                isDark: isDark,
                icon: Icons.wifi_off_rounded,
                label: 'Offline Available',
                color: _termsAccent,
              ),
              _buildTrustChip(
                theme: theme,
                isDark: isDark,
                icon: Icons.verified_user_outlined,
                label: 'Zero Ad Trackers',
                color: _privacyAccent,
              ),
              _buildTrustChip(
                theme: theme,
                isDark: isDark,
                icon: Icons.balance_rounded,
                label: 'DPDP Act & India Law',
                color: AppTheme.brandPrimary,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildWebActionPill(
                theme: theme,
                icon: Icons.open_in_new_rounded,
                label: 'Web Terms & Privacy',
                onTap: () => _openExternalUrl(AppLinks.termsOfServiceUrl),
              ),
              _buildWebActionPill(
                theme: theme,
                icon: Icons.manage_accounts_outlined,
                label: 'Web Account & Deletion Portal',
                onTap: () => _openExternalUrl(AppLinks.deleteAccountUrl),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTrustChip({
    required ThemeData theme,
    required bool isDark,
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(
          alpha: isDark ? 0.55 : 0.85,
        ),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWebActionPill({
    required ThemeData theme,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: theme.colorScheme.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: theme.colorScheme.primary.withValues(alpha: 0.30),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: theme.colorScheme.primary),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterAndControlsBar({
    required ThemeData theme,
    required bool isDark,
    required List<String> visibleIds,
    required bool anyExpanded,
  }) {
    Widget chip(_LegalTabFilter target, String label) {
      final selected = _filter == target;
      return InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _filter = target);
        },
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: isDark ? 0.45 : 0.75,
                  ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurface,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            chip(_LegalTabFilter.all, 'All Policies (26)'),
            chip(_LegalTabFilter.terms, 'Terms of Service (18)'),
            chip(_LegalTabFilter.privacy, 'Privacy & Permissions (8)'),
            chip(_LegalTabFilter.deletion, 'Account & Data Deletion'),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Tap any clause card to expand or collapse details',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            InkWell(
              onTap: () => _toggleAll(visibleIds, anyExpanded),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.24),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      anyExpanded
                          ? Icons.unfold_less_rounded
                          : Icons.unfold_more_rounded,
                      size: 14,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        anyExpanded ? 'Collapse All' : 'Expand All',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSectionHeaderBanner({
    required ThemeData theme,
    required bool isDark,
    required String label,
    required String subtitle,
    required Color accent,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: accent,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // PART I: TERMS OF SERVICE (18 COMPREHENSIVE CLAUSES)
  // ---------------------------------------------------------------------

  List<_TermSection> _termsSectionsData() {
    return <_TermSection>[
      _TermSection(
        id: 't1',
        title: '1. Acceptance of Terms & Publisher Identity',
        content:
            'By downloading, installing, registering for, or using $_appName ("the App"), published and operated by $_companyName ("we", "us", or "our"), you agree to be legally bound by these Terms of Service and our Privacy Policy (Part II).',
        highlightNote:
            'We may update these Terms periodically. Material updates display a new revision date, and continued use constitutes acceptance.',
        icon: Icons.check_circle_outline_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't2',
        title: '2. Eligibility, Parental Consent & Account Security',
        content:
            'Account creation and ongoing security carry the following eligibility responsibilities:',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Minimum Age & Parental Consent',
            detail:
                'You must be at least 13 years old (or the minimum digital consent age in your region). Users under 18 in India require verifiable review and consent from a parent or legal guardian.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Credential & PIN Protection',
            detail:
                'You are solely responsible for safeguarding your login credentials, OAuth session, local security PIN, and device lock, and for all actions taken under your account.',
          ),
        ],
        icon: Icons.person_outline_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't3',
        title: '3. User Content & Intellectual Property Ownership',
        content:
            'You retain 100% ownership and intellectual property rights in all tasks, goals, diary entries, StudyBook notes, sketches, audio memos, photos, and PDFs you create inside $_appName.',
        highlightNote:
            'License Granted to $_companyName: Strictly limited, non-exclusive, and revocable — solely to host, sync, process user-triggered features (e.g., PDF export or AI summaries), and share when you choose.',
        icon: Icons.cloud_done_outlined,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't4',
        title: '4. Data Privacy, Local-First Storage & Transport Security',
        content:
            '$_appName operates on a local-first SQLite architecture (PowerSync) synchronized over encrypted HTTPS/TLS to Supabase cloud infrastructure. On-device PIN and biometric lock protect local access, and we maintain an absolute zero-data-selling policy.',
        icon: Icons.lock_outline_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't5',
        title: '5. Subscriptions, Sachet Passes, UPI/Billing & Refund Policy',
        content:
            '$_appName offers recurring memberships (Pro, Ultimate, Creator & Mentor VIP, Squad Family Pack on monthly or annual cycles) and one-time Sachet Passes (24-Hour Crunch Pass, 7-Day Sprint Pass), processed via Razorpay (UPI, Cards, NetBanking) and Google Play Billing / App Store where applicable.',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Recurring Auto-Renewal',
            detail:
                'Subscriptions automatically renew unless canceled at least 24 hours before cycle end via Google Play, App Store, or account billing controls. Sachet Passes expire automatically with zero auto-debit.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Refund Policy & Failed UPI Reversals',
            detail:
                'Activated digital subscriptions and consumed Sachet Passes are non-refundable except where required by law or store policy. Failed or duplicate debits without activation reverse automatically within 5–7 business days; contact $_supportEmail with your transaction ID for billing assistance.',
          ),
          _TermSubClause(
            code: 'c',
            heading: 'Quotas & Anti-Abuse',
            detail:
                'Daily Nova AI token quotas reset daily at 00:00 UTC and do not roll over. Automated scraping, API abuse, or quota bypass is strictly prohibited.',
          ),
        ],
        icon: Icons.credit_card_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't6',
        title: '6. Nova AI & Automated Intelligence Disclaimer',
        content:
            'Nova AI and automated verification checks rely on probabilistic machine learning models solely for personal productivity support.',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Accuracy & Hallucination Notice',
            detail:
                'AI-generated summaries, study notes, and feedback ratings may occasionally contain inaccuracies or omissions. Independently verify academic, technical, or critical facts.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'No Medical, Legal or Financial Advice',
            detail:
                'Nova AI is NOT a doctor, licensed therapist, attorney, or financial advisor. Always consult qualified professionals for medical, mental health, legal, or financial decisions.',
          ),
          _TermSubClause(
            code: 'c',
            heading: 'Inference-Only Prompt Processing',
            detail:
                'Prompts travel over encrypted HTTPS strictly to generate your requested output and are never sold to third-party data brokers.',
          ),
        ],
        icon: Icons.auto_awesome_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't7',
        title: '7. Habit Scores, Penalties, StudyBook & Wellness Disclaimers',
        content:
            'Streak counters, overdue score penalties, XP multipliers, focus sprints (TimePromo), and StudyBook tools are motivational self-discipline utilities — not clinical wellness programs or accredited academic certifications. Maintain healthy rest and balanced screen time.',
        icon: Icons.fitness_center_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't8',
        title: '8. Notifications, Wake Alarms & No Life-Safety Warranty',
        content:
            '$_appName supports scheduled reminders, exact alarms, voice announcements, and full-screen wake alerts. Delivery relies on hardware state, Android Doze/battery savers, OEM background limits, network availability, and OS permissions.',
        highlightNote:
            'CRITICAL SAFETY NOTICE: Do NOT rely on $_appName alarms or reminders for medication dosing, life-safety alerts, emergency response, or any mission-critical event.',
        icon: Icons.notifications_active_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't9',
        title: '9. Real-Time Calling (WebRTC), Chat & Audio/Media Features',
        content:
            'Real-time messaging, broadcast channels, and encrypted peer-to-peer WebRTC voice/video calls operate over HTTPS/WSS signaling.',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Participant Recording Consent',
            detail:
                'You are solely responsible for obtaining legally required consent from participants before recording any voice/video call or audio note.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Telecom & Data Compliance',
            detail:
                'Carrier network charges and lawful communication conduct remain your responsibility under applicable local regulations.',
          ),
        ],
        icon: Icons.video_call_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't10',
        title: '10. Gamification, Competitions, Leaderboards & Fair Play',
        content:
            'Competitions, mentorship visibility logs, and leaderboards reflect authentic recorded progress. Submitting falsified timestamps, manipulated media proofs, bots, or scripts to inflate XP or rankings is prohibited and may result in disqualification or metric reset.',
        icon: Icons.insights_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't11',
        title: '11. User-Generated Content (UGC), Moderation & Safe Community',
        content:
            '$_appName enforces strict community safety standards across posts, comments, chats, mentorship rooms, and calls. You must NEVER upload, share, or transmit:',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Abusive, Explicit or Hateful Content',
            detail:
                'Unlawful, defamatory, obscene, sexually explicit, hateful, violent, or harassing material.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Zero Child Exploitation (CSAE / CSAM)',
            detail:
                'Any child sexual abuse or exploitation content triggers an immediate permanent ban and statutory reporting.',
          ),
          _TermSubClause(
            code: 'c',
            heading: 'Impersonation, Phishing & Malware',
            detail:
                'Deceptive impersonation, phishing URLs, malicious files, or unauthorized commercial spam.',
          ),
          _TermSubClause(
            code: 'd',
            heading: 'Copyright & IP Infringement',
            detail:
                'Third-party copyrighted media, books, or proprietary material shared without proper permission.',
          ),
        ],
        highlightNote:
            'Moderation & Reporting: Block or report abusive accounts in-app or via $_supportEmail. Violating content is removed and offending accounts are terminated without refund.',
        icon: Icons.group_outlined,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't12',
        title: '12. Intellectual Property & Copyright Notice',
        content:
            'The $_appName name, logo, $_companyName brand marks, UI/UX design, source code, shaders, audio assets, and algorithms belong exclusively to $_companyName and its respective rights holders. Reverse engineering, cloning, reselling, or redistributing the App is prohibited except where expressly allowed by mandatory law.',
        icon: Icons.copyright_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't13',
        title: '13. Third-Party Cloud & Platform Dependencies',
        content:
            'Cloud sync, notifications, AI generation, calling relays, and payment checkouts rely on external providers including Supabase, PowerSync, Firebase, Razorpay, Google Play Services, and AI API hosts. While we select reliable partners, zero downtime or zero latency cannot be guaranteed.',
        icon: Icons.cloud_sync_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't14',
        title: '14. Force Majeure & Service Modifications',
        content:
            '$_companyName is not liable for delays or service interruptions caused by events beyond reasonable control, including telecom outages, cloud infrastructure disruptions, natural disasters, regulatory orders, or banking network downtime. Non-essential features may evolve with notice.',
        icon: Icons.sync_problem_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't15',
        title: '15. Disclaimer of Warranties ("AS IS" & "AS AVAILABLE")',
        content:
            'To the maximum extent permitted by law, the App, website, content, AI outputs, alarms, and sync services are provided strictly "AS IS" and "AS AVAILABLE" without express, implied, or statutory warranties of merchantability, fitness for a particular purpose, accuracy, or non-infringement.',
        icon: Icons.gavel_rounded,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't16',
        title: '16. Limitation of Liability',
        content:
            'To the fullest extent permitted by law, $_companyName, its founder, developers, and affiliates shall not be liable for indirect, incidental, special, consequential, or punitive damages (including data loss, lost profits, or missed deadlines/alarms).',
        highlightNote:
            'Total Aggregate Liability Cap: Shall not exceed the greater of INR ₹1,000 or total subscription fees actually paid by you to $_companyName in the preceding 12 months.',
        icon: Icons.shield_outlined,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't17',
        title: '17. Account Termination & Self-Service Deletion',
        content:
            'You remain in full control of your account lifecycle. $_companyName may also suspend or terminate accounts for material Terms violations, billing fraud, or community safety threats.',
        highlightNote:
            'Self-Service Path: Settings > Danger Zone > Delete Account inside $_appName, or write from your registered email to $_supportEmail.',
        icon: Icons.cancel_outlined,
        accentColor: _termsAccent,
      ),
      _TermSection(
        id: 't18',
        title: '18. Governing Law, Grievance Officer & Severability',
        content:
            'These Terms are governed under the laws of India, ensuring transparent dispute resolution and statutory compliance:',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Dispute Resolution & Jurisdiction',
            detail:
                'Both parties agree to attempt good-faith informal resolution for at least 30 days first. Any unresolved dispute is subject to the exclusive jurisdiction of competent courts in Haryana / Punjab, India.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Grievance Redressal Officer (IT Rules)',
            detail:
                'Officer: $_developerName ($_supportEmail). Statutory complaints are acknowledged within 48 hours and resolved within 15 days.',
          ),
          _TermSubClause(
            code: 'c',
            heading: 'Severability & Entire Agreement',
            detail:
                'If any provision is held invalid or unenforceable, remaining clauses remain in full force and constitute the entire agreement.',
          ),
        ],
        icon: Icons.balance_rounded,
        accentColor: _termsAccent,
      ),
    ];
  }

  // ---------------------------------------------------------------------
  // PART II: PRIVACY POLICY & DATA SAFETY (8 COMPREHENSIVE CLAUSES)
  // ---------------------------------------------------------------------

  List<_TermSection> _privacySectionsData() {
    return <_TermSection>[
      _TermSection(
        id: 'p1',
        title: '1. Data We Collect & Local-First Principles',
        content:
            'We collect only the minimum information needed to run $_appName reliably:',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Account & Profile Identity',
            detail:
                'Name, username, email address, and optional profile avatar photo.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'User Productivity Content',
            detail:
                'Tasks, goals, buckets, StudyBook notes and exported PDFs, reflective diary entries, and user-uploaded feedback photos, videos, or voice clips.',
          ),
          _TermSubClause(
            code: 'c',
            heading: 'Social & Messaging Metadata',
            detail:
                'Chat messages, channel activity, and shared competition or mentorship progress according to your chosen privacy controls.',
          ),
          _TermSubClause(
            code: 'd',
            heading: 'Payment Verification Records',
            detail:
                'Razorpay or Google Play order ID, transaction ID, and active tier status. $_companyName NEVER stores raw card numbers, CVV codes, or UPI PINs.',
          ),
        ],
        icon: Icons.folder_shared_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'p2',
        title: '2. App Permissions & Exact Purpose of Access',
        content:
            'Every Android runtime permission is requested just-in-time strictly for features you actively initiate:',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Camera & Microphone',
            detail:
                'Used solely for WebRTC voice/video calls, StudyBook voice memos, audio feedback, and task media capture — never accessed silently in background.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Storage, Photos & Media',
            detail:
                'Used solely to attach selected photos/videos or generate, preview, and share A4 Study Note PDFs.',
          ),
          _TermSubClause(
            code: 'c',
            heading: 'Location (Fine / Coarse — Optional)',
            detail:
                'Used strictly for optional location-tagged task reminders; never tracked continuously or shared with advertisers.',
          ),
          _TermSubClause(
            code: 'd',
            heading: 'Biometrics & Fingerprint Vault',
            detail:
                'Verified locally on-device by Android OS for Diary/App lock. Raw biometric templates never leave your hardware.',
          ),
          _TermSubClause(
            code: 'e',
            heading: 'Exact Alarms & Notifications',
            detail:
                'Used solely to fire scheduled task reminders, focus timers, wake alarms, and incoming call rings.',
          ),
        ],
        icon: Icons.admin_panel_settings_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'p3',
        title: '3. Service Providers & Third-Party Processing',
        content:
            'Data is processed exclusively by essential infrastructure subprocessors bound to encrypted transport:',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Supabase & PowerSync',
            detail:
                'Authentication, Row-Level Security (RLS) Postgres storage, private media buckets, and offline SQLite delta synchronization.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Google Firebase & Payment Gateways',
            detail:
                'Push notification routing tokens (Firebase) and secure payment settlement (Razorpay / Google Play Billing).',
          ),
          _TermSubClause(
            code: 'c',
            heading: 'WebRTC Relays & AI Inference Hosts',
            detail:
                'TURN/STUN media relays for live calls and HTTPS API hosts when you explicitly invoke Nova AI features.',
          ),
        ],
        icon: Icons.hub_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'p4',
        title: '4. Zero Ad Trackers & Zero Data Selling Policy',
        content:
            '$_companyName integrates ZERO third-party advertising SDKs, behavioral tracking pixels, or cross-app ad profiling networks. We never sell, rent, or trade your personal data, notes, photos, or contacts.',
        icon: Icons.verified_user_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'p5',
        title: '5. User Privacy Controls & Visibility Sharing',
        content:
            'Personal tasks, private diaries, and StudyBook notebooks stay isolated to your account unless you share a link, join a public challenge, or enable read-only mentorship visibility. Online presence, read receipts, and blocked users remain configurable anytime in App Settings.',
        icon: Icons.visibility_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'p6',
        title: '6. Storage Security, Encryption & Retention',
        content:
            'Cloud synchronization runs over HTTPS/TLS with PostgreSQL Row-Level Security (RLS) access rules and short-lived signed URLs for media buckets. Auth tokens stay inside OS sandbox storage, and records persist only while your account remains active (see Part III below for post-deletion timelines and statutory processor exceptions).',
        icon: Icons.enhanced_encryption_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'p7',
        title: '7. Data Rights & Account Deletion Procedure',
        content:
            'Under India’s Digital Personal Data Protection Act (DPDP Act) and Google Play Data Safety standards, you may access, correct, export (e.g., StudyBook A4 PDFs), clear app data (Settings > Storage & Data > Clear all data), or permanently erase your account.',
        highlightNote:
            'Delete Account Anytime: Open Settings > Danger Zone > Delete Account in-app for immediate purge, use the Web Account & Deletion Portal (https://abhiantal.github.io/timechart-web/#delete-account), or email $_supportEmail ("Account Deletion Request — Time Chart") for full erasure within 7–30 days.',
        icon: Icons.delete_forever_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'p8',
        title: '8. Children’s Privacy & Privacy Officer Contact',
        content:
            '$_appName does not knowingly collect personal information from children under 13 (or under the applicable statutory minimum age without verifiable parental consent). Parents/guardians may contact the $_companyName Privacy & Grievance Desk ($_supportEmail) for immediate record removal.',
        icon: Icons.policy_outlined,
        accentColor: _privacyAccent,
      ),
    ];
  }

  // ---------------------------------------------------------------------
  // PART III: ACCOUNT & DATA DELETION & RETENTION (3 SECTIONS)
  // ---------------------------------------------------------------------

  List<_TermSection> _deletionSectionsData() {
    return <_TermSection>[
      _TermSection(
        id: 'd1',
        title:
            '1. How to Request Account Deletion — $_appName by $_companyName',
        content:
            'This official deletion guide applies to $_appName (Android Package ID: com.timechart.app, Version $_appVersion), published and operated by $_companyName. You can permanently delete your account and associated data either directly inside the app, through the Web Account & Deletion Portal, or via email without reinstalling the app:',
        subClauses: const [
          _TermSubClause(
            code: 'Step 1',
            heading: 'In-App Instant Self-Service Deletion',
            detail:
                'Open $_appName -> go to Settings -> scroll to Danger Zone -> tap Delete Account -> confirm permanent deletion. Your authentication account, cloud database records, media files, and offline local SQLite cache are permanently purged immediately (0 days delay).',
          ),
          _TermSubClause(
            code: 'Step 2',
            heading: 'Web Portal or Email Request (If App Uninstalled)',
            detail:
                'Visit https://abhiantal.github.io/timechart-web/#delete-account to sign in and delete immediately online, or send an email from your registered email address to $_supportEmail with the subject "Account Deletion Request — $_appName" and include your registered email address or @username for verification.',
          ),
          _TermSubClause(
            code: 'Step 3',
            heading: 'Processing & Verification Timeline',
            detail:
                'Email requests are acknowledged within 48 hours and full permanent deletion of your account and associated user data is completed within 7–30 days after ownership verification.',
          ),
        ],
        icon: Icons.person_remove_outlined,
        accentColor: _deletionAccent,
      ),
      _TermSection(
        id: 'd2',
        title: '2. How to Clear App Data Without Deleting Your Account',
        content:
            'If you want to erase your productivity, social, or media data while keeping your $_appName login and profile active:',
        subClauses: const [
          _TermSubClause(
            code: 'a',
            heading: 'Clear All Data In-App or via Web Portal',
            detail:
                'Open $_appName -> Settings -> Storage & Data -> tap Clear all data (or use Clear App Data Only on the web portal). This permanently wipes cloud storage attachments, tasks, goals, bucket items, diary entries, StudyBook notes, social posts, chats, notifications, AI history, and analytics while resetting preferences and keeping your login account.',
          ),
          _TermSubClause(
            code: 'b',
            heading: 'Selective Item Deletion',
            detail:
                'You can delete individual tasks, diary entries, study notes, posts, comments, or media files directly inside the app anytime, or email $_supportEmail from your registered email to request selective content removal.',
          ),
        ],
        icon: Icons.cleaning_services_outlined,
        accentColor: _privacyAccent,
      ),
      _TermSection(
        id: 'd3',
        title:
            '3. Types of Data Deleted vs. Kept & Additional Retention Periods',
        content:
            'Transparency specification for $_appName accounts managed by $_companyName:',
        subClauses: const [
          _TermSubClause(
            code: 'Deleted',
            heading:
                'Account & Profile Credentials (Immediate in-app/web; 7–30 days via email)',
            detail:
                'Authentication account (auth.users), registered email address, full name, @username, bio, profile avatar, user settings, and Firebase Cloud Messaging (FCM) push tokens.',
          ),
          _TermSubClause(
            code: 'Deleted',
            heading:
                'Personal Productivity, StudyBook & AI Data (Immediate in-app/web; 7–30 days via email)',
            detail:
                'Day tasks (including optional location tags), weekly tasks, long-term goals, bucket list items, diary entries, categories, StudyBook subjects, notes, PDFs, sketches, audio memos, app feedback, analytics (performance_analytics), Nova AI prompt history (ai_history), and local SQLite/PowerSync cache.',
          ),
          _TermSubClause(
            code: 'Deleted',
            heading:
                'Social, Chat, Calls & Media Buckets (Immediate in-app/web; 7–30 days via email)',
            detail:
                'Community posts, comments, reactions, saves, reposts, follow & mentorship connections, challenge participation slots, chat messages/attachments, call session logs/signals, uploaded storage files, and app-linked payment_transactions rows.',
          ),
          _TermSubClause(
            code: 'Kept (30d)',
            heading: 'Encrypted Infrastructure Backups & Security Logs',
            detail:
                'Automated encrypted database snapshots and server diagnostic logs are retained strictly for disaster recovery and abuse prevention, and automatically expire within 30 days of account deletion.',
          ),
          _TermSubClause(
            code: 'Kept (Tax)',
            heading:
                'Payment Processor Statutory Records (Razorpay / Google Play Billing)',
            detail:
                'If you purchased a paid plan, crunch/sprint pass, or post boost, external payment order IDs, invoices, and tax settlement records held by Razorpay or Google Play Billing may be retained by those payment processors strictly as required for statutory tax/GST accounting, financial audit, and chargeback/fraud compliance (up to 7–8 years under applicable Indian tax law or Google Play policy). These records are not used for profiling or advertising.',
          ),
        ],
        icon: Icons.security_update_good_outlined,
        accentColor: _deletionAccent,
      ),
    ];
  }

  // ---------------------------------------------------------------------
  // CONTACT SECTION
  // ---------------------------------------------------------------------

  Widget _buildContactCard(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.35 : 0.6,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.business_rounded,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_companyName • Legal & Grievance Desk',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                        children: [
                          const TextSpan(text: 'Statutory Grievance Officer: '),
                          TextSpan(
                            text: _developerName,
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.35,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const TextSpan(text: ' (India)'),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildEmailCopyTile(
            theme: theme,
            isDark: isDark,
            label: 'Legal, Privacy, Billing & Grievance Support:',
            email: _supportEmail,
            accentColor: _termsAccent,
          ),
          const SizedBox(height: 8),
          _buildEmailCopyTile(
            theme: theme,
            isDark: isDark,
            label: 'Developer & Technical Contact:',
            email: _developerEmail,
            accentColor: AppTheme.brandPrimary,
          ),
        ],
      ),
    );
  }

  Widget _buildEmailCopyTile({
    required ThemeData theme,
    required bool isDark,
    required String label,
    required String email,
    required Color accentColor,
  }) {
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: email));
        HapticFeedback.lightImpact();
        AppSnackbar.success('Copied $email to clipboard');
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(
            alpha: isDark ? 0.45 : 0.85,
          ),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: accentColor.withValues(alpha: 0.24)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.copy_rounded, size: 12, color: accentColor),
                  const SizedBox(width: 4),
                  Text(
                    'COPY',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: accentColor,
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

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        Clipboard.setData(ClipboardData(text: url));
        HapticFeedback.lightImpact();
        AppSnackbar.success('Policy URL copied to clipboard');
      }
    } catch (_) {
      Clipboard.setData(ClipboardData(text: url));
      HapticFeedback.lightImpact();
      AppSnackbar.success('Policy URL copied to clipboard');
    }
  }
}

class _TermSubClause {
  final String code;
  final String heading;
  final String detail;

  const _TermSubClause({
    required this.code,
    required this.heading,
    required this.detail,
  });
}

class _TermSection {
  final String id;
  final String title;
  final String content;
  final IconData icon;
  final Color accentColor;
  final List<_TermSubClause> subClauses;
  final String? highlightNote;

  const _TermSection({
    required this.id,
    required this.title,
    required this.content,
    required this.icon,
    required this.accentColor,
    this.subClauses = const [],
    this.highlightNote,
  });
}

class _TermSectionCard extends StatelessWidget {
  final _TermSection section;
  final ThemeData theme;
  final bool isDark;
  final bool isExpanded;
  final VoidCallback onToggle;

  const _TermSectionCard({
    required this.section,
    required this.theme,
    required this.isDark,
    required this.isExpanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final accent = section.accentColor;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: isDark ? 0.28 : 0.45,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isExpanded
                  ? accent.withValues(alpha: isDark ? 0.30 : 0.25)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: onToggle,
                borderRadius: isExpanded
                    ? const BorderRadius.vertical(top: Radius.circular(16))
                    : BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(section.icon, color: accent, size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          section.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                            height: 1.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (isExpanded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Divider(
                        height: 1,
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.6,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        section.content,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.85,
                          ),
                          height: 1.5,
                          fontSize: 12.5,
                        ),
                      ),
                      if (section.subClauses.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withValues(
                              alpha: isDark ? 0.42 : 0.82,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.7),
                            ),
                          ),
                          child: Column(
                            children: [
                              for (
                                int i = 0;
                                i < section.subClauses.length;
                                i++
                              )
                                _SubClauseRow(
                                  sub: section.subClauses[i],
                                  accent: accent,
                                  theme: theme,
                                  isLast: i == section.subClauses.length - 1,
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (section.highlightNote != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(
                              alpha: isDark ? 0.14 : 0.08,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Icon(
                                  Icons.info_outline_rounded,
                                  size: 15,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  section.highlightNote!,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 11.5,
                                    height: 1.42,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubClauseRow extends StatelessWidget {
  final _TermSubClause sub;
  final Color accent;
  final ThemeData theme;
  final bool isLast;

  const _SubClauseRow({
    required this.sub,
    required this.accent,
    required this.theme,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 26, minHeight: 24),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: accent.withValues(alpha: 0.35)),
            ),
            child: Text(
              sub.code.length == 1 ? '(${sub.code})' : sub.code,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sub.heading,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                    fontSize: 12.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sub.detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11.8,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
