import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

/// Professional, clean Terms and Conditions (Terms of Service) for Time Chart.
class TermsAndConditionsScreen extends StatelessWidget {
  const TermsAndConditionsScreen({super.key});

  static const String _lastUpdated = 'September 2026';
  static const String _appName = 'Time Chart';
  static const String _companyName = 'NextGen';
  static const String _developerName = 'Abhi Kumar';
  static const String _supportEmail = 'timechart011@gmail.com';
  static const String _developerEmail = 'akantal011@gmail.com';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Terms & Conditions', style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeroHeader(theme, isDark),
            const SizedBox(height: 24),
            _buildSectionLabel(theme, 'TERMS OF SERVICE (16 SECTIONS)'),
            const SizedBox(height: 12),
            ..._buildTermsSections(theme, isDark),
            const SizedBox(height: 24),
            _buildContactCard(context, theme, isDark),
            const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // HERO HEADER
  // ---------------------------------------------------------------------

  Widget _buildHeroHeader(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  const Color(0xFF4FACFE).withValues(alpha: 0.15),
                  const Color(0xFF00F2FE).withValues(alpha: 0.05),
                ]
              : [
                  const Color(0xFF4FACFE).withValues(alpha: 0.10),
                  const Color(0xFF00F2FE).withValues(alpha: 0.03),
                ],
        ),
        border: Border.all(
          color: const Color(0xFF4FACFE).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF4FACFE).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'LEGAL AGREEMENT',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: Color(0xFF4FACFE),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Updated: $_lastUpdated',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '$_appName Terms of Service',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Published by $_companyName • Owner & Developer: $_developerName',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Welcome to $_appName. These Terms govern your access to and use of our application, synchronization services, AI features, and related productivity tools developed by $_companyName. Please read them carefully.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isDark ? Colors.white70 : Colors.black87,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(ThemeData theme, String text) {
    return Text(
      text,
      style: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.bold,
        letterSpacing: 1.0,
        color: theme.colorScheme.primary,
      ),
    );
  }

  // ---------------------------------------------------------------------
  // TERMS SECTIONS (16 COMPREHENSIVE LEGAL CLAUSES)
  // ---------------------------------------------------------------------

  List<Widget> _buildTermsSections(ThemeData theme, bool isDark) {
    final sections = <_TermSection>[
      _TermSection(
        title: '1. Acceptance of Terms & Publisher Identity',
        content:
            'By downloading, installing, accessing, or using $_appName ("the App"), a software application created by $_developerName and published by $_companyName ("we", "us", or "our"), you agree to be bound by these Terms of Service and our Privacy Policy. If you do not agree to these Terms, you must not access or use the App or related web services.',
        icon: Icons.check_circle_outline_rounded,
      ),
      _TermSection(
        title: '2. Eligibility & Age Restrictions',
        content:
            'You must be at least 13 years old (or the minimum digital consent age in your jurisdiction) to create an account. If you are under the legal age of majority (typically 18), you represent that your parent or legal guardian has reviewed and agreed to these Terms on your behalf. You are responsible for maintaining the confidentiality of your account credentials and security PIN.',
        icon: Icons.person_outline_rounded,
      ),
      _TermSection(
        title: '3. User Content & Intellectual Property Ownership',
        content:
            'You retain 100% intellectual property ownership of all tasks, habits, diary entries, vision milestones, uploaded media, and notes you create within $_appName. You grant $_companyName a limited, non-exclusive, revocable license strictly to host, process, and sync your content to deliver core application features.',
        icon: Icons.cloud_done_outlined,
      ),
      _TermSection(
        title: '4. Data Privacy, Local Storage & Security Architecture',
        content:
            'Your personal data and diary entries are strictly confidential. $_appName is built on a local-first storage philosophy; your entries reside directly on your device and are optionally synchronized via standard secure transport protocols (HTTPS/TLS). Personal PIN lock options provide local on-device interface protection. We maintain an absolute zero-data-selling policy. Public interactions, leaderboard displays, and shared community posts are visible only according to your selected privacy preferences.',
        icon: Icons.lock_outline_rounded,
      ),
      _TermSection(
        title: '5. Subscriptions, In-App Billing, Refunds & Token Quotas',
        content:
            'Premium tier memberships (Pro, Ultra, Studio) and token top-ups are billed through official in-app billing services (e.g., Google Play Billing). Paid subscriptions renew automatically at the end of each billing cycle unless canceled at least 24 hours prior via your Google Play or App Store account settings. Refunds and cancellations are governed strictly by the respective store\'s refund policies. Daily Nova AI token quotas reset daily at 00:00 UTC and do not roll over. Automated scraping, script-based usage, or reverse engineering of token quotas is prohibited.',
        icon: Icons.credit_card_rounded,
      ),
      _TermSection(
        title: '6. Nova AI & Automated Services Disclaimer',
        content:
            'AI-assisted features (Nova AI) utilize advanced third-party machine learning APIs. Summaries, schedules, habit coaching, voice briefings, and productivity insights are generated algorithmically for informational and personal guidance only. (a) Hallucinations: Generative AI may occasionally produce inaccurate, outdated, or unexpected outputs; we do not warrant the absolute accuracy of AI advice. (b) Emergency & Mental Health Notice: Nova AI is an automated productivity assistant, NOT a medical doctor, clinical psychologist, crisis counselor, or financial advisor. If you are experiencing a medical or mental health emergency, seek professional healthcare assistance immediately. (c) Third-Party Processing: Your prompts are transmitted securely via API solely for inference and are not used to publicly train third-party foundation models without consent.',
        icon: Icons.auto_awesome_rounded,
      ),
      _TermSection(
        title: '7. Habit Tracking, Wellness & Productivity Disclaimer',
        content:
            '$_appName provides habit streak counters, score multipliers, focus timers, and wellness routines to encourage healthy personal discipline. These tools are educational and motivational self-tracking utilities, not clinical health or fitness prescriptions. Users are solely responsible for exercising good judgment regarding their sleep, study, and physical exercise routines.',
        icon: Icons.fitness_center_rounded,
      ),
      _TermSection(
        title: '8. Notifications, Reminders & Life-Safety Alarms',
        content:
            '$_appName includes scheduled task reminders, voice alerts, and full-screen wake alarms. While engineered for high reliability, notifications and alarms depend on device power management, operating system power-saving policies (such as Android Doze mode), OEM battery optimization, and active system permissions. $_appName is a productivity utility and must NOT be relied upon as an emergency or life-critical alert system (e.g., critical medical administration or time-critical hazardous procedures).',
        icon: Icons.notifications_active_rounded,
      ),
      _TermSection(
        title: '9. Gamification, Leaderboards & Fair Play',
        content:
            'XP calculations, consistency streaks, productivity metrics, and community leaderboards are automated based on your recorded activity. You agree not to submit manipulated, falsified, or automated data designed to artificially distort rankings or leaderboard standings. $_companyName reserves the right to reset unverified scores or disqualify accounts engaging in artificial metric manipulation.',
        icon: Icons.insights_rounded,
      ),
      _TermSection(
        title: '10. User-Generated Content & Community Conduct',
        content:
            '$_appName maintains zero tolerance for abusive, unlawful, or objectionable conduct. When using community chat, shared schedules, or collaborative modules, you agree not to: (a) post defamatory, obscene, hateful, or harassing material; (b) impersonate others; (c) distribute spam or commercial solicitations; or (d) violate any applicable law. $_companyName reserves the unilateral right to moderate, remove offending content, or immediately suspend accounts violating these standards without refund.',
        icon: Icons.group_outlined,
      ),
      _TermSection(
        title: '11. Intellectual Property of NextGen',
        content:
            'The $_appName application name, $_companyName brand identity, UI/UX designs, animations, 3D graphics, sound assets, custom code, and proprietary scheduling algorithms are the exclusive intellectual property of $_companyName and $_developerName. You may not decompile, reverse engineer, copy, modify, distribute, or create derivative works without prior written authorization.',
        icon: Icons.copyright_rounded,
      ),
      _TermSection(
        title: '12. Third-Party Infrastructure & Cloud Services',
        content:
            '$_appName utilizes reputable third-party cloud infrastructure (e.g., Supabase, Google Cloud, AI inference APIs) for identity authentication, data sync, and AI features. While we select high-availability industry leaders, $_companyName is not liable for temporary service interruptions, network downtime, or API latency originating beyond our direct control.',
        icon: Icons.cloud_sync_rounded,
      ),
      _TermSection(
        title: '13. Disclaimer of Warranties ("AS IS")',
        content:
            'TO THE MAXIMUM EXTENT PERMITTED BY APPLICABLE LAW, THE APP, CONTENT, AND ALL ASSOCIATED SERVICES ARE PROVIDED ON AN "AS IS" AND "AS AVAILABLE" BASIS, WITHOUT WARRANTIES OF ANY KIND, EITHER EXPRESS OR IMPLIED. WE EXPRESSLY DISCLAIM ALL WARRANTIES, INCLUDING IMPLIED WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, TITLE, AND NON-INFRINGEMENT.',
        icon: Icons.gavel_rounded,
      ),
      _TermSection(
        title: '14. Limitation of Liability',
        content:
            'TO THE FULLEST EXTENT PERMITTED BY LAW, IN NO EVENT SHALL $_companyName, $_developerName, OR AFFILIATES BE LIABLE FOR ANY INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, CONSEQUENTIAL, OR PUNITIVE DAMAGES (INCLUDING LOSS OF PROFITS, DATA, USE, OR GOODWILL) ARISING OUT OF OR IN CONNECTION WITH YOUR USE OF THE APP. OUR TOTAL AGGREGATE LIABILITY SHALL NOT EXCEED THE GREATER OF \$50 USD OR THE TOTAL AMOUNT PAID BY YOU TO $_companyName IN THE PRECEDING TWELVE MONTHS.',
        icon: Icons.shield_outlined,
      ),
      _TermSection(
        title: '15. Account Termination & Data Deletion',
        content:
            'You may terminate your account at any time and permanently delete your profile, synchronized entries, and cloud backups directly via App Settings > Storage & Account. $_companyName reserves the right to suspend or terminate your account at our discretion if you violate these Terms or engage in conduct harmful to the platform or other users.',
        icon: Icons.cancel_outlined,
      ),
      _TermSection(
        title: '16. Governing Law, Dispute Resolution & Severability',
        content:
            'These Terms shall be governed by and construed in accordance with the laws of India, without regard to its conflict of law provisions. You and $_companyName agree to first attempt to resolve any dispute or claim informally through good-faith negotiation for at least 30 days before initiating formal legal proceedings. Any unresolved dispute shall be subject to the exclusive jurisdiction of the competent courts located in Haryana / Punjab, India. If any provision of these Terms is held to be invalid or unenforceable, the remaining provisions shall remain in full force and effect.',
        icon: Icons.balance_rounded,
      ),
    ];

    return sections
        .map((sec) => _TermSectionCard(section: sec, theme: theme, isDark: isDark))
        .toList();
  }

  // ---------------------------------------------------------------------
  // CONTACT SECTION
  // ---------------------------------------------------------------------

  Widget _buildContactCard(BuildContext context, ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.3 : 0.4),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.business_rounded, color: theme.colorScheme.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_companyName • Legal & Support',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Created by $_developerName',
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
          const SizedBox(height: 14),
          _buildEmailCopyTile(
            theme: theme,
            isDark: isDark,
            label: 'App Support & Inquiries:',
            email: _supportEmail,
            accentColor: const Color(0xFF4FACFE),
          ),
          const SizedBox(height: 8),
          _buildEmailCopyTile(
            theme: theme,
            isDark: isDark,
            label: 'Owner & Lead Developer ($_developerName):',
            email: _developerEmail,
            accentColor: const Color(0xFF667EEA),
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
          color: isDark ? Colors.black26 : Colors.white60,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.2),
          ),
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
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 1),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  Icon(Icons.copy_rounded, size: 12, color: accentColor),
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
      ),
    );
  }
}

// ---------------------------------------------------------------------
// SECTION CARD WIDGET
// ---------------------------------------------------------------------

class _TermSection {
  final String title;
  final String content;
  final IconData icon;

  const _TermSection({
    required this.title,
    required this.content,
    required this.icon,
  });
}

class _TermSectionCard extends StatelessWidget {
  final _TermSection section;
  final ThemeData theme;
  final bool isDark;

  const _TermSectionCard({
    required this.section,
    required this.theme,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: isDark ? 0.2 : 0.3,
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: theme.dividerColor.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(section.icon, color: theme.colorScheme.primary, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    section.content,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark ? Colors.white70 : Colors.black87,
                      height: 1.45,
                      fontSize: 11.5,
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
