// ============================================================
// FILE: lib/features/mentoring/widgets/dialogs/mentoring_dialogs.dart
// All Dialogs for Mentoring Feature
// ============================================================

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/mentorship_model.dart';
import 'mentoring_utils.dart';

export '../bottom_sheet/accept_request_bottom_sheet.dart';
export '../bottom_sheet/extend_duration_bottom_sheet.dart';

// ============================================================
// PART 2: DECLINE REQUEST DIALOG
// ============================================================

/// Dialog for declining a mentorship request
class DeclineRequestDialog extends StatefulWidget {
  final MentorshipConnection request;
  final String? requesterName;
  final Future<bool> Function(String? reason) onDecline;

  const DeclineRequestDialog({
    super.key,
    required this.request,
    this.requesterName,
    required this.onDecline,
  });

  static Future<bool?> show(
    BuildContext context, {
    required MentorshipConnection request,
    String? requesterName,
    required Future<bool> Function(String? reason) onDecline,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) => DeclineRequestDialog(
        request: request,
        requesterName: requesterName,
        onDecline: onDecline,
      ),
    );
  }

  @override
  State<DeclineRequestDialog> createState() => _DeclineRequestDialogState();
}

class _DeclineRequestDialogState extends State<DeclineRequestDialog> {
  final TextEditingController _reasonController = TextEditingController();
  String? _selectedReason;
  bool _isLoading = false;

  static const List<String> _quickReasons = [
    'Not interested at this time',
    'I don\'t know this person',
    'Privacy concerns',
    'Already have enough mentors',
    'Other reason',
  ];

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.red.withAlpha((255 * 0.1).toInt()),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.close, color: Colors.red, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Decline Request'),
                Text(
                  'From ${widget.requesterName ?? 'Unknown User'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to decline this request? '
              'They won\'t be able to view your progress.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),

            const SizedBox(height: 20),

            Text(
              'Reason (Optional)',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),

            const SizedBox(height: 12),

            // Quick Reason Chips
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickReasons.map((reason) {
                final isSelected = _selectedReason == reason;
                return FilterChip(
                  label: Text(
                    reason,
                    style: TextStyle(
                      fontSize: 12,
                      color: isSelected
                          ? colorScheme.onSecondaryContainer
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      _selectedReason = selected ? reason : null;
                      if (selected && reason != 'Other reason') {
                        _reasonController.clear();
                      }
                    });
                  },
                  selectedColor: colorScheme.secondaryContainer,
                  showCheckmark: false,
                );
              }).toList(),
            ),

            // Custom Reason Field
            if (_selectedReason == 'Other reason') ...[
              const SizedBox(height: 16),
              TextField(
                controller: _reasonController,
                maxLines: 2,
                maxLength: 200,
                decoration: InputDecoration(
                  hintText: 'Enter your reason...',
                  filled: true,
                  fillColor: colorScheme.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isLoading ? null : _handleDecline,
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Decline'),
        ),
      ],
    );
  }

  Future<void> _handleDecline() async {
    setState(() => _isLoading = true);

    try {
      String? reason;
      if (_selectedReason == 'Other reason') {
        reason = _reasonController.text.isNotEmpty
            ? _reasonController.text
            : null;
      } else {
        reason = _selectedReason;
      }

      final success = await widget.onDecline(reason);

      if (mounted) {
        Navigator.pop(context, success);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}

// ============================================================
// PART 3: REVOKE ACCESS DIALOG
// ============================================================

/// Dialog for revoking/ending a mentorship
class RevokeAccessDialog extends StatefulWidget {
  final MentorshipConnection connection;
  final String? userName;
  final bool
  isMentor; // true if revoking mentor's access, false if ending mentee
  final Future<bool> Function() onRevoke;

  const RevokeAccessDialog({
    super.key,
    required this.connection,
    this.userName,
    required this.isMentor,
    required this.onRevoke,
  });

  static Future<bool?> show(
    BuildContext context, {
    required MentorshipConnection connection,
    String? userName,
    required bool isMentor,
    required Future<bool> Function() onRevoke,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) => RevokeAccessDialog(
        connection: connection,
        userName: userName,
        isMentor: isMentor,
        onRevoke: onRevoke,
      ),
    );
  }

  @override
  State<RevokeAccessDialog> createState() => _RevokeAccessDialogState();
}

class _RevokeAccessDialogState extends State<RevokeAccessDialog>
    with SingleTickerProviderStateMixin {
  late AnimationController _shakeController;
  bool _isLoading = false;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDarkMode = theme.brightness == Brightness.dark;

    final title = widget.isMentor ? 'Revoke Access' : 'End Monitoring';
    final description = widget.isMentor
        ? '${widget.userName ?? 'This user'} will no longer be able to view your progress.'
        : 'You will no longer be able to view ${widget.userName ?? 'this user'}\'s progress.';

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: AnimatedBuilder(
        animation: _shakeController,
        builder: (context, child) {
          final shake = _shakeController.value;
          return Transform.translate(
            offset: Offset(
              10 *
                  (0.5 - (shake * 2 - 1).abs()) *
                  (shake < 0.5 ? 1 : -1) *
                  (_shakeController.isAnimating ? 1 : 0),
              0,
            ),
            child: child,
          );
        },
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.red.shade400, Colors.red.shade600],
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.remove_circle,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(title)),
          ],
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Warning Box
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.withAlpha(
                (255 * (isDarkMode ? 0.2 : 0.1)).toInt(),
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.red.withAlpha((255 * 0.3).toInt()),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.red.shade400,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'This action cannot be undone!',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.red.shade400,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          Text(
            description,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),

          const SizedBox(height: 16),

          // Stats Summary
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withAlpha(
                (255 * 0.5).toInt(),
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                _buildStatRow(
                  theme,
                  colorScheme,
                  icon: Icons.access_time,
                  label: 'Active Since',
                  value: MentoringHelpers.formatDate(
                    widget.connection.startsAt,
                  ),
                ),
                const SizedBox(height: 8),
                _buildStatRow(
                  theme,
                  colorScheme,
                  icon: Icons.visibility,
                  label: 'Total Views',
                  value: '${widget.connection.viewCount}',
                ),
                if (widget.connection.encouragementCount > 0) ...[
                  const SizedBox(height: 8),
                  _buildStatRow(
                    theme,
                    colorScheme,
                    icon: Icons.favorite,
                    label: 'Encouragements Sent',
                    value: '${widget.connection.encouragementCount}',
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Confirmation Checkbox
          InkWell(
            onTap: () => setState(() => _confirmed = !_confirmed),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Checkbox(
                    value: _confirmed,
                    onChanged: (v) => setState(() => _confirmed = v ?? false),
                    activeColor: Colors.red,
                  ),
                  Expanded(
                    child: Text(
                      'I understand this will permanently end this connection',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: (_isLoading || !_confirmed) ? null : _handleRevoke,
          style: FilledButton.styleFrom(
            backgroundColor: _confirmed ? Colors.red : Colors.grey,
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(widget.isMentor ? 'Revoke Access' : 'End Monitoring'),
        ),
      ],
    );
  }

  Widget _buildStatRow(
    ThemeData theme,
    ColorScheme colorScheme, {
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Future<void> _handleRevoke() async {
    if (!_confirmed) {
      _shakeController.forward(from: 0);
      HapticFeedback.heavyImpact();
      return;
    }

    setState(() => _isLoading = true);

    try {
      HapticFeedback.mediumImpact();
      final success = await widget.onRevoke();

      if (mounted) {
        Navigator.pop(context, success);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}

// ============================================================
// PART 5: ADDITIONAL DIALOGS
// ============================================================

/// Simple confirmation dialog
class MentoringConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final Color? confirmColor;
  final IconData? icon;
  final bool isDangerous;

  const MentoringConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.confirmColor,
    this.icon,
    this.isDangerous = false,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    Color? confirmColor,
    IconData? icon,
    bool isDangerous = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) => MentoringConfirmDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        confirmColor: confirmColor,
        icon: icon,
        isDangerous: isDangerous,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final buttonColor =
        confirmColor ?? (isDangerous ? Colors.red : colorScheme.primary);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          if (icon != null) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: buttonColor.withAlpha((255 * 0.1).toInt()),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: buttonColor, size: 24),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(child: Text(title)),
        ],
      ),
      content: Text(
        message,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(backgroundColor: buttonColor),
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}

/// Pause/Resume confirmation dialog
class PauseAccessDialog extends StatelessWidget {
  final bool isPaused;
  final String? userName;

  const PauseAccessDialog({super.key, required this.isPaused, this.userName});

  static Future<bool?> show(
    BuildContext context, {
    required bool isPaused,
    String? userName,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (context) =>
          PauseAccessDialog(isPaused: isPaused, userName: userName),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final title = isPaused ? 'Resume Access' : 'Pause Access';
    final message = isPaused
        ? '${userName ?? 'This user'} will be able to view your progress again.'
        : '${userName ?? 'This user'} won\'t be able to view your progress until you resume.';
    final icon = isPaused ? Icons.play_arrow : Icons.pause;
    final color = isPaused ? Colors.green : Colors.orange;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withAlpha((255 * 0.1).toInt()),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: Text(
        message,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          style: FilledButton.styleFrom(backgroundColor: color),
          child: Text(isPaused ? 'Resume' : 'Pause'),
        ),
      ],
    );
  }
}
