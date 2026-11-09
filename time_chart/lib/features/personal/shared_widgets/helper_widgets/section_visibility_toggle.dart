// FILE: lib/features/personal/shared_widgets/helper_widgets/section_visibility_toggle.dart

import 'package:flutter/material.dart';
import 'section_view_data.dart';

/// Owner-only control card that lets the author decide:
/// 1. Which sections other users are allowed to see (Content Visibility Matrix).
/// 2. What actions viewers are allowed to perform (Permissions: Do's & Don'ts).
class SectionVisibilityBar extends StatefulWidget {
  final bool isOwner;
  final SectionVisibilitySettings settings;
  final ValueChanged<SectionVisibilitySettings> onChanged;
  final Color accent;
  final String? postType;

  const SectionVisibilityBar({
    super.key,
    required this.isOwner,
    required this.settings,
    required this.onChanged,
    required this.accent,
    this.postType,
  });

  @override
  State<SectionVisibilityBar> createState() => _SectionVisibilityBarState();
}

class _SectionVisibilityBarState extends State<SectionVisibilityBar> {
  late SectionVisibilitySettings _currentSettings;
  int _activeTabIndex = 0; // 0: Content Visibility, 1: Viewer Permissions

  @override
  void initState() {
    super.initState();
    _currentSettings = widget.settings;
  }

  @override
  void didUpdateWidget(covariant SectionVisibilityBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settings != oldWidget.settings) {
      _currentSettings = widget.settings;
    }
  }

  void _handleSettingsChanged(SectionVisibilitySettings newSettings) {
    setState(() => _currentSettings = newSettings);
    widget.onChanged(newSettings);
  }

  void _toggleAllContent(bool visible) {
    final updated = _currentSettings.copyWith(
      showOverview: visible,
      showWeeklyInfo: visible,
      showFeedback: visible,
      showMetadata: visible,
      showRewards: visible,
      showAiInsights: visible,
      showMediaProof: visible,
      showSocialInfo: visible,
    );
    _handleSettingsChanged(updated);
  }

  void _toggleAllPermissions(bool allowed) {
    final updated = _currentSettings.copyWith(
      allowReactions: allowed,
      allowComments: allowed,
      allowSharing: allowed,
      allowForking: allowed,
    );
    _handleSettingsChanged(updated);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isOwner) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final visibleContentCount = [
      _currentSettings.showOverview,
      _currentSettings.showWeeklyInfo,
      _currentSettings.showFeedback,
      _currentSettings.showMetadata,
      _currentSettings.showRewards,
      _currentSettings.showAiInsights,
      _currentSettings.showMediaProof,
      _currentSettings.showSocialInfo,
    ].where((b) => b).length;

    final allowedPermissionsCount = [
      _currentSettings.allowReactions,
      _currentSettings.allowComments,
      _currentSettings.allowSharing,
      _currentSettings.allowForking,
    ].where((b) => b).length;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: widget.accent.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: widget.accent.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header ───────────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: widget.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.admin_panel_settings_rounded,
                  size: 20,
                  color: widget.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'POST VISIBILITY & PERMISSIONS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: widget.accent,
                      ),
                    ),
                    Text(
                      'Manage what public viewers can see and do on this post',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Tab Switcher: Content Visibility vs Viewer Permissions ──
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TabButton(
                    title: 'What Viewers See ($visibleContentCount/8)',
                    icon: Icons.visibility_rounded,
                    isSelected: _activeTabIndex == 0,
                    accent: widget.accent,
                    onTap: () => setState(() => _activeTabIndex = 0),
                  ),
                ),
                Expanded(
                  child: _TabButton(
                    title: 'What Viewers Do ($allowedPermissionsCount/4)',
                    icon: Icons.touch_app_rounded,
                    isSelected: _activeTabIndex == 1,
                    accent: widget.accent,
                    onTap: () => setState(() => _activeTabIndex = 1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── Quick Action Strip ────────────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _activeTabIndex == 0
                    ? 'CONTENT SECTIONS'
                    : 'INTERACTION PERMISSIONS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => _activeTabIndex == 0
                        ? _toggleAllContent(true)
                        : _toggleAllPermissions(true),
                    child: Text(
                      _activeTabIndex == 0 ? 'Show All' : 'Allow All',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: widget.accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: () => _activeTabIndex == 0
                        ? _toggleAllContent(false)
                        : _toggleAllPermissions(false),
                    child: Text(
                      _activeTabIndex == 0 ? 'Hide All' : 'Restrict All',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),

          // ── Tab 0: Content Visibility Matrix ──────────────────────
          if (_activeTabIndex == 0) ...[
            _PermissionRow(
              title: 'Overview & Details',
              subtitle: 'Show title, description, category, tags and primary targets',
              icon: Icons.info_outline_rounded,
              value: _currentSettings.showOverview,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showOverview: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Timeline & Schedule',
              subtitle: 'Show duration dates, weekly days, daily time slot and calendar',
              icon: Icons.calendar_month_rounded,
              value: _currentSettings.showWeeklyInfo,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showWeeklyInfo: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Feedback & Check-in Journal',
              subtitle: 'Show personal notes, session logs and completed check-ins',
              icon: Icons.rate_review_rounded,
              value: _currentSettings.showFeedback,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showFeedback: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Indicators & Metrics',
              subtitle: 'Show progress percentage, priority and tracking metrics',
              icon: Icons.insights_rounded,
              value: _currentSettings.showMetadata,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showMetadata: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Rewards & Gamification',
              subtitle: 'Show earned score points, trophies and scratch cards',
              icon: Icons.military_tech_rounded,
              value: _currentSettings.showRewards,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showRewards: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'AI Insights & Verification',
              subtitle: 'Show automated AI quality analysis and recommendations',
              icon: Icons.auto_awesome_rounded,
              value: _currentSettings.showAiInsights,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showAiInsights: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Media Proof & Attachments',
              subtitle: 'Show uploaded verification photos, videos and attachments',
              icon: Icons.photo_library_rounded,
              value: _currentSettings.showMediaProof,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showMediaProof: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Community & Social Info',
              subtitle: 'Show community reactions, discussion thread and stats card',
              icon: Icons.public_rounded,
              value: _currentSettings.showSocialInfo,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(showSocialInfo: v),
              ),
            ),
          ],

          // ── Tab 1: Viewer Permissions Matrix ──────────────────────
          if (_activeTabIndex == 1) ...[
            _PermissionRow(
              title: 'Allow Emoji Reactions',
              subtitle: 'Let viewers react with Love, Fire, Clapping & more',
              icon: Icons.favorite_rounded,
              value: _currentSettings.allowReactions,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(allowReactions: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Allow Comments & Discussion',
              subtitle: 'Let the community leave comments and words of encouragement',
              icon: Icons.forum_rounded,
              value: _currentSettings.allowComments,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(allowComments: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Allow External Sharing',
              subtitle: 'Allow viewers to copy links and share this item outside',
              icon: Icons.share_rounded,
              value: _currentSettings.allowSharing,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(allowSharing: v),
              ),
            ),
            const SizedBox(height: 8),
            _PermissionRow(
              title: 'Allow Template Forking',
              subtitle: 'Let viewers clone this goal/task template into their schedule',
              icon: Icons.content_copy_rounded,
              value: _currentSettings.allowForking,
              accent: widget.accent,
              onChanged: (v) => _handleSettingsChanged(
                _currentSettings.copyWith(allowForking: v),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isSelected;
  final Color accent;
  final VoidCallback onTap;

  const _TabButton({
    required this.title,
    required this.icon,
    required this.isSelected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF1E293B) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? accent
                  : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? (isDark ? Colors.white : const Color(0xFF0F172A))
                      : (isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool value;
  final Color accent;
  final ValueChanged<bool> onChanged;

  const _PermissionRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: (value ? accent : Colors.grey).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: value ? accent : Colors.grey),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF1E293B),
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeTrackColor: accent,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

/// Shown to non-owner viewers in place of a section the owner switched off.
class LockedSectionPlaceholder extends StatelessWidget {
  final String sectionName;
  final IconData icon;
  final Color accent;

  const LockedSectionPlaceholder({
    super.key,
    required this.sectionName,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(36),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.2)
                    : Colors.blueGrey.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_outline_rounded,
                  size: 38,
                  color: accent,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '$sectionName is Private',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark
                      ? const Color(0xFFF1F5F9)
                      : const Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'The author has designated this section as private for this post.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
