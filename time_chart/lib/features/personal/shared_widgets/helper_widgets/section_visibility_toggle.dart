// ============================================================
// FILE: lib/features/personal/shared_widgets/helper_widgets/section_visibility_toggle.dart
// Owner-only visibility control card.
// Streamlined strictly to: Content, Media, and Feedback.
// ============================================================

import 'package:flutter/material.dart';
import 'section_view_data.dart';

/// Owner-only control card that lets the author decide:
/// Which sections other users are allowed to see:
/// 1. Content (Overview & Details)
/// 2. Media (Uploaded proof & attachments)
/// 3. Feedback (Personal check-in notes & journal reflections)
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

  @override
  Widget build(BuildContext context) {
    if (!widget.isOwner) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final visibleCount = [
      _currentSettings.showOverview,
      _currentSettings.showMediaProof,
      _currentSettings.showFeedback,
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
                  Icons.shield_outlined,
                  size: 20,
                  color: widget.accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'POST VISIBILITY',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: widget.accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          flex: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: widget.accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '$visibleCount/3 Visible',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: widget.accent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Control what viewers can see: Content, Media, and Feedback',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Toggle 1: Content (Overview & Details) ─────────────────
          _PermissionRow(
            title: 'Content & Details',
            subtitle:
                'Allow viewers to see description, targets, and parameters',
            icon: Icons.article_outlined,
            value: _currentSettings.showOverview,
            accent: widget.accent,
            onChanged: (v) => _handleSettingsChanged(
              _currentSettings.copyWith(showOverview: v),
            ),
          ),
          const SizedBox(height: 8),

          // ── Toggle 2: Media (Attachments & Proof) ──────────────────
          _PermissionRow(
            title: 'Media Proof & Attachments',
            subtitle:
                'Allow viewers to see uploaded verification photos & videos',
            icon: Icons.photo_library_outlined,
            value: _currentSettings.showMediaProof,
            accent: widget.accent,
            onChanged: (v) => _handleSettingsChanged(
              _currentSettings.copyWith(showMediaProof: v),
            ),
          ),
          const SizedBox(height: 8),

          // ── Toggle 3: Feedback (Check-ins & Notes) ─────────────────
          _PermissionRow(
            title: 'Feedback & Check-in Journal',
            subtitle: 'Allow viewers to see personal notes & daily reflections',
            icon: Icons.rate_review_outlined,
            value: _currentSettings.showFeedback,
            accent: widget.accent,
            onChanged: (v) => _handleSettingsChanged(
              _currentSettings.copyWith(showFeedback: v),
            ),
          ),
        ],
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
          const SizedBox(width: 8),
          Transform.scale(
            scale: 0.8,
            child: Switch(
              value: value,
              activeThumbColor: accent,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

/// Placeholder widget shown when a section is kept private by the author.
class LockedSectionPlaceholder extends StatelessWidget {
  final String sectionName;
  final IconData icon;
  final Color accent;
  final String? customMessage;

  const LockedSectionPlaceholder({
    super.key,
    required this.sectionName,
    required this.icon,
    required this.accent,
    this.customMessage,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0F172A).withValues(alpha: 0.6)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF334155).withValues(alpha: 0.5)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.lock_outline_rounded,
                size: 24,
                color: accent.withValues(alpha: 0.8),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '$sectionName is Private',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: isDark
                    ? const Color(0xFFF1F5F9)
                    : const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              customMessage ??
                  'The author has chosen to keep this section private.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
