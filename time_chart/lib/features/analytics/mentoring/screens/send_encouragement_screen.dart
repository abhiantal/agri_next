// ============================================================
// FILE: lib/features/analytics/mentoring/screens/send_encouragement_screen.dart
// Full screen for sending motivation and encouragement to a mentee
// Styled identically to AccessSettingsScreen
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../user_profile/create_edit_profile/profile_widgets.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import '../models/mentorship_model.dart';
import '../providers/mentorship_provider.dart';
import '../widgets/mentoring_utils.dart';

class SendEncouragementScreen extends StatefulWidget {
  final MentorshipConnection connection;
  final String? menteeName;
  final String? menteeAvatar;
  final Future<bool> Function(String type, String? message)? onSend;

  const SendEncouragementScreen({
    super.key,
    required this.connection,
    this.menteeName,
    this.menteeAvatar,
    this.onSend,
  });

  /// Navigate to this screen with smooth routing
  static Future<bool?> navigateTo(
    BuildContext context, {
    required MentorshipConnection connection,
    String? menteeName,
    String? menteeAvatar,
    Future<bool> Function(String type, String? message)? onSend,
  }) {
    if (!EntitlementGuard.canSendMentorshipBoosts(context: context)) {
      return Future.value(null);
    }
    return Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => SendEncouragementScreen(
          connection: connection,
          menteeName: menteeName,
          menteeAvatar: menteeAvatar,
          onSend: onSend,
        ),
      ),
    );
  }

  @override
  State<SendEncouragementScreen> createState() =>
      _SendEncouragementScreenState();
}

class _SendEncouragementScreenState extends State<SendEncouragementScreen>
    with TickerProviderStateMixin {
  late AnimationController _emojiController;
  late AnimationController _sendController;
  final TextEditingController _messageController = TextEditingController();

  String? _selectedEmoji;
  String? _selectedQuickMessage;
  bool _showCustomMessage = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _emojiController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _sendController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    // Preload mentee profile if available
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MentorshipProvider>().loadProfilesForUsers([
        widget.connection.ownerId,
      ]);
    });
  }

  @override
  void dispose() {
    _emojiController.dispose();
    _sendController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  String _resolveMenteeName(MentorshipProvider provider) {
    final profile = provider.getUserProfile(widget.connection.ownerId);
    if (profile?.displayName.isNotEmpty == true) {
      return profile!.displayName;
    }
    return widget.menteeName ?? 'Mentee';
  }

  String? _resolveMenteeAvatar(MentorshipProvider provider) {
    final profile = provider.getUserProfile(widget.connection.ownerId);
    return profile?.profileUrl ?? widget.menteeAvatar;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDarkMode = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: _buildAppBar(theme, colorScheme),
      body: Consumer<MentorshipProvider>(
        builder: (context, provider, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Card matching AccessSettingsScreen style
                _buildHeaderCard(theme, colorScheme, provider),

                const SizedBox(height: 14),

                // Section 1: Pick an Emoji
                _buildSectionTitle(
                  theme,
                  'PICK AN EMOJI',
                  Icons.emoji_emotions_outlined,
                ),
                const SizedBox(height: 8),
                _buildEmojiSection(theme, colorScheme),

                const SizedBox(height: 14),

                // Section 2: Quick Messages / Custom Toggle
                _buildSectionTitle(
                  theme,
                  _showCustomMessage ? 'PERSONAL MESSAGE' : 'QUICK MESSAGES',
                  _showCustomMessage
                      ? Icons.edit_note_rounded
                      : Icons.chat_bubble_outline_rounded,
                  trailing: TextButton.icon(
                    onPressed: () {
                      setState(() {
                        _showCustomMessage = !_showCustomMessage;
                        if (_showCustomMessage) {
                          _selectedQuickMessage = null;
                        }
                      });
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: Icon(
                      _showCustomMessage
                          ? Icons.dashboard_customize_rounded
                          : Icons.edit_note_rounded,
                      size: 16,
                    ),
                    label: Text(
                      _showCustomMessage ? 'Presets' : 'Custom',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_showCustomMessage)
                  _buildCustomMessageSection(theme, colorScheme)
                else
                  _buildQuickMessagesSection(theme, colorScheme),

                const SizedBox(height: 8),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: _buildBottomBar(theme, colorScheme, isDarkMode),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme, ColorScheme colorScheme) {
    return AppBar(
      title: const Text('Send Encouragement'),
      centerTitle: false,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        Container(
          margin: const EdgeInsets.only(right: 16),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.pink.shade400, Colors.orange.shade400],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.favorite, color: Colors.white, size: 18),
        ),
      ],
    );
  }

  Widget _buildHeaderCard(
    ThemeData theme,
    ColorScheme colorScheme,
    MentorshipProvider provider,
  ) {
    final menteeName = _resolveMenteeName(provider);
    final menteeAvatar = _resolveMenteeAvatar(provider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: MentoringHelpers.getCardDecoration(
        context: context,
        type: 'mentee',
        elevation: 4,
      ),
      child: Row(
        children: [
          ProfileAvatar(
            imageUrl: menteeAvatar,
            fallbackText: menteeName,
            size: 48,
            borderColor: Colors.white.withAlpha((255 * 0.3).toInt()),
            borderWidth: 2,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Motivating Mentee',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white.withAlpha((255 * 0.8).toInt()),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  menteeName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha((255 * 0.2).toInt()),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          widget.connection.relationshipLabel ??
                              widget.connection.relationshipType.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (widget.connection.encouragementCount > 0) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${widget.connection.encouragementCount} sent',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withAlpha((255 * 0.8).toInt()),
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Active status badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  MentoringHelpers.getStatusIcon(
                    widget.connection.accessStatus,
                  ),
                  size: 14,
                  color: MentoringColors.getStatusColor(
                    widget.connection.accessStatus,
                    false,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  widget.connection.accessStatus.label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: MentoringColors.getStatusColor(
                      widget.connection.accessStatus,
                      false,
                    ),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(
    ThemeData theme,
    String title,
    IconData icon, {
    Widget? trailing,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) ...[
          const Spacer(),
          trailing,
        ] else ...[
          const Expanded(child: Divider(indent: 12)),
        ],
      ],
    );
  }

  Widget _buildEmojiSection(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.15)),
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: MentoringConstants.encouragementEmojis.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 6,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: context.responsive(
            standard: 1.0,
            compact: 0.95,
            tablet: 1.15,
          ),
        ),
        itemBuilder: (context, index) {
          final emoji = MentoringConstants.encouragementEmojis[index];
          final isSelected = _selectedEmoji == emoji;

          return InkWell(
            onTap: () {
              setState(() {
                _selectedEmoji = isSelected ? null : emoji;
              });
              HapticFeedback.lightImpact();
              if (_selectedEmoji != null) {
                _emojiController.forward(from: 0);
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primaryContainer
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? colorScheme.primary : Colors.transparent,
                  width: 2,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.35),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: AnimatedScale(
                  scale: isSelected ? 1.2 : 1.0,
                  duration: const Duration(milliseconds: 200),
                  child: Text(emoji, style: const TextStyle(fontSize: 22)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickMessagesSection(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.15)),
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: MentoringConstants.quickEncouragementMessages.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          childAspectRatio: context.responsive(
            standard: 2.2,
            compact: 1.9,
            tablet: 2.6,
          ),
        ),
        itemBuilder: (context, index) {
          final message = MentoringConstants.quickEncouragementMessages[index];
          final isSelected = _selectedQuickMessage == message;

          return InkWell(
            onTap: () {
              setState(() {
                _selectedQuickMessage = isSelected ? null : message;
                if (!isSelected) {
                  _showCustomMessage = false;
                  _messageController.clear();
                }
              });
              HapticFeedback.selectionClick();
            },
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primary.withValues(alpha: 0.15)
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.outline.withValues(alpha: 0.12),
                  width: isSelected ? 2 : 1,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: colorScheme.primary.withValues(alpha: 0.25),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Center(
                    child: Text(
                      message,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurface,
                        height: 1.25,
                      ),
                    ),
                  ),
                  if (isSelected)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 14,
                        color: colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCustomMessageSection(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _messageController,
            maxLines: 3,
            maxLength: 150,
            style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Write a personal motivating message...',
              hintStyle: TextStyle(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                fontSize: 13,
              ),
              filled: true,
              fillColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.4,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
            onChanged: (_) {
              setState(() {
                _selectedQuickMessage = null;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDarkMode,
  ) {
    final hasEmoji = _selectedEmoji != null;
    final hasMessage =
        _selectedQuickMessage != null ||
        _messageController.text.trim().isNotEmpty;
    final hasContent = hasEmoji || hasMessage;

    String buttonLabel;
    if (_isLoading) {
      buttonLabel = 'Sending...';
    } else if (hasContent) {
      if (hasEmoji && hasMessage) {
        final text = _selectedQuickMessage ?? _messageController.text.trim();
        buttonLabel = 'Send: $_selectedEmoji $text';
      } else if (hasEmoji) {
        buttonLabel = 'Send: $_selectedEmoji';
      } else {
        final text = _selectedQuickMessage ?? _messageController.text.trim();
        buttonLabel = 'Send: $text';
      }
    } else {
      buttonLabel = 'Select an emoji or message to send';
    }

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          border: Border(
            top: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.2),
            ),
          ),
        ),
        child: FilledButton.icon(
          onPressed: (hasContent && !_isLoading) ? _handleSend : null,
          icon: _isLoading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    color: colorScheme.onPrimary,
                  ),
                )
              : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    hasContent
                        ? Icons.send_rounded
                        : Icons.favorite_border_rounded,
                    key: ValueKey(hasContent),
                    size: 18,
                  ),
                ),
          label: Text(
            buttonLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
          ),
          style: FilledButton.styleFrom(
            minimumSize: const Size(double.infinity, 50),
            backgroundColor: hasContent
                ? Colors.pink.shade500
                : colorScheme.surfaceContainerHighest,
            foregroundColor: hasContent
                ? Colors.white
                : colorScheme.onSurfaceVariant,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleSend() async {
    if (!EntitlementGuard.canSendMentorshipBoosts(context: context)) {
      return;
    }

    if (_selectedEmoji == null &&
        _selectedQuickMessage == null &&
        _messageController.text.trim().isEmpty) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      HapticFeedback.mediumImpact();
      final provider = context.read<MentorshipProvider>();
      final menteeName = _resolveMenteeName(provider);
      final navigator = Navigator.of(context);

      String type = 'emoji';
      String? message;

      if (_selectedQuickMessage != null) {
        type = 'quick_message';
        message = _selectedQuickMessage;
      } else if (_messageController.text.trim().isNotEmpty) {
        type = 'custom_message';
        message = _messageController.text.trim();
      }

      if (_selectedEmoji != null) {
        message = '${_selectedEmoji!} ${message ?? ''}'.trim();
      }

      bool success;
      if (widget.onSend != null) {
        success = await widget.onSend!(type, message);
      } else {
        success = await provider.sendEncouragement(
          widget.connection.id,
          type: type,
          message: message,
        );
      }

      if (success && mounted) {
        await _sendController.forward();
        HapticFeedback.heavyImpact();
        AppSnackbar.success('Encouragement sent to $menteeName! 🎉');
        navigator.pop(true);
      } else if (mounted) {
        AppSnackbar.error('Failed to send encouragement. Please try again.');
      }
    } catch (e, s) {
      logE('Error sending encouragement', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Failed to send encouragement',
          description: 'Could not send message. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }
}
