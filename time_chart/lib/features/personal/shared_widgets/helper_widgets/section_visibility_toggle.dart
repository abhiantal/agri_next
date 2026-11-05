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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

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
                  size: 18,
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
                      'Configure what viewers can see and do on this post',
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

          // Viewer Permissions Matrix (What Viewers DO)
          Column(
            children: [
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
                title: 'Allow Comments & Replies',
                subtitle: 'Let the widgets discuss and encourage your journey',
                icon: Icons.forum_rounded,
                value: _currentSettings.allowComments,
                accent: widget.accent,
                onChanged: (v) => _handleSettingsChanged(
                  _currentSettings.copyWith(allowComments: v),
                ),
              ),
              const SizedBox(height: 8),
              _PermissionRow(
                title: 'Allow Sharing & Resharing',
                subtitle:
                    'Allow viewers to copy direct links and share externally',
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
                subtitle:
                    'Let viewers clone this goal/task template into their schedule',
                icon: Icons.content_copy_rounded,
                value: _currentSettings.allowForking,
                accent: widget.accent,
                onChanged: (v) => _handleSettingsChanged(
                  _currentSettings.copyWith(allowForking: v),
                ),
              ),
            ],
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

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
