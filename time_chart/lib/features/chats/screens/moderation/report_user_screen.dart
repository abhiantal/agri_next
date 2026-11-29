import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import '../../../../widgets/futuristic_loading_indicator.dart';
import '../../providers/chat_provider.dart';
import '../../widgets/common/user_avatar_cached.dart';

class ReportUserScreen extends StatefulWidget {
  final String userId;
  final String? userName;
  final String? userAvatar;
  final String? chatId;
  final String? reportedContent;
  final String? messageId;
  final String? reportType; // 'message', 'user', 'community'

  const ReportUserScreen({
    super.key,
    required this.userId,
    this.userName,
    this.userAvatar,
    this.chatId,
    this.reportedContent,
    this.messageId,
    this.reportType,
  });

  @override
  State<ReportUserScreen> createState() => _ReportUserScreenState();
}

class _ReportReasonItem {
  final String id;
  final String title;
  final String description;
  final IconData icon;

  const _ReportReasonItem(this.id, this.title, this.description, this.icon);
}

class _ReportUserScreenState extends State<ReportUserScreen> {
  String? _selectedReason;
  final TextEditingController _detailsController = TextEditingController();
  bool _blockUser = false;
  bool _isSubmitting = false;

  bool get _isMessageReport =>
      widget.reportType == 'message' ||
      (widget.reportedContent != null && widget.reportedContent!.isNotEmpty);

  List<_ReportReasonItem> get _reasons {
    if (_isMessageReport) {
      return const [
        _ReportReasonItem(
          'spam',
          'Spam & Unsolicited Links',
          'Repetitive promotion, ads, or phishing links',
          Icons.mark_email_unread_rounded,
        ),
        _ReportReasonItem(
          'harassment',
          'Harassment & Bullying',
          'Targeted attacks, threats, or abusive language',
          Icons.gavel_rounded,
        ),
        _ReportReasonItem(
          'hate_speech',
          'Hate Speech & Discrimination',
          'Promoting hatred based on identity or beliefs',
          Icons.warning_amber_rounded,
        ),
        _ReportReasonItem(
          'scam',
          'Scam or Fraudulent Activity',
          'Attempting to deceive users or steal funds/data',
          Icons.security_rounded,
        ),
        _ReportReasonItem(
          'inappropriate',
          'Inappropriate or Explicit Media',
          'NSFW, offensive, or policy-violating media',
          Icons.visibility_off_rounded,
        ),
        _ReportReasonItem(
          'other',
          'Other Violation',
          'Issue not covered in the categories above',
          Icons.help_outline_rounded,
        ),
      ];
    } else {
      return const [
        _ReportReasonItem(
          'harassment',
          'Harassment & Bullying',
          'Bullying, intimidation, or targeted attacks',
          Icons.gavel_rounded,
        ),
        _ReportReasonItem(
          'fake',
          'Impersonation or Fake Account',
          'Pretending to be someone else or cloning identity',
          Icons.person_off_rounded,
        ),
        _ReportReasonItem(
          'spam',
          'Spammer or Automated Bot',
          'Mass sending spam or automated bot activity',
          Icons.smart_toy_rounded,
        ),
        _ReportReasonItem(
          'scam',
          'Scam or Fraud',
          'Attempting to defraud members of this community',
          Icons.security_rounded,
        ),
        _ReportReasonItem(
          'hate_speech',
          'Hate Speech & Hostility',
          'Hostile behavior and community rule violations',
          Icons.warning_amber_rounded,
        ),
        _ReportReasonItem(
          'other',
          'Other Community Violation',
          'Behavior contrary to community safety standards',
          Icons.help_outline_rounded,
        ),
      ];
    }
  }

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submitReport() async {
    if (_selectedReason == null) {
      HapticFeedback.heavyImpact();
      AppSnackbar.warning(
        'Select a Reason',
        description: 'Please choose the violation category.',
      );
      return;
    }

    try {
      setState(() => _isSubmitting = true);
      HapticFeedback.mediumImpact();

      await context.read<ChatProvider>().submitCommunityReport(
        chatId: widget.chatId,
        targetUserId: widget.userId,
        targetUserName: widget.userName,
        reportedContent: widget.reportedContent,
        reason: _selectedReason!,
        details: _detailsController.text.trim().isNotEmpty
            ? _detailsController.text.trim()
            : null,
        alsoBlock: _blockUser,
      );

      if (mounted) {
        setState(() => _isSubmitting = false);
        AppSnackbar.success(
          _blockUser
              ? 'Report Submitted & User Blocked'
              : 'Report Submitted to Sentinel',
          description:
              'Community moderators and AI sentinel are reviewing this incident.',
        );
        Navigator.pop(context);
      }
    } catch (e, st) {
      logE('ReportUserScreen.submitReport error', error: e, stackTrace: st);
      if (mounted) {
        setState(() => _isSubmitting = false);
        AppSnackbar.error('Failed to submit report. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final targetName =
        widget.userName ??
        'User ${widget.userId.length > 6 ? widget.userId.substring(0, 6) : widget.userId}';

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          _isMessageReport ? 'REPORT MESSAGE' : 'REPORT USER',
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
            letterSpacing: 1.2,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          // Ambient Glow
          Positioned(
            top: -60,
            right: -60,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(
                      0xFFFF5252,
                    ).withValues(alpha: isDark ? 0.12 : 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Targeted Item Snapshot Card
                  _buildTargetSnapshotCard(targetName, isDark, theme),
                  const SizedBox(height: 24),

                  // Section Title
                  Row(
                    children: [
                      Container(
                        width: 4,
                        height: 18,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF5252),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Select Reason for Report',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Reason Options
                  ..._reasons.map(
                    (reason) => _buildReasonTile(reason, isDark, theme),
                  ),

                  const SizedBox(height: 20),

                  // Additional Details Input
                  const Text(
                    'Additional Context (Optional)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF141722)
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.5,
                            ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isDark ? Colors.white12 : Colors.black12,
                      ),
                    ),
                    child: TextField(
                      controller: _detailsController,
                      maxLines: 3,
                      maxLength: 300,
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText:
                            'Provide any helpful context for the moderation team...',
                        hintStyle: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.7,
                          ),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.all(16),
                        counterStyle: TextStyle(
                          fontSize: 10,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Block User Toggle
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF151824)
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.4,
                            ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _blockUser
                            ? const Color(0xFFFF5252).withValues(alpha: 0.4)
                            : (isDark ? Colors.white10 : Colors.black12),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFFF5252,
                            ).withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.block_rounded,
                            color: Color(0xFFFF5252),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Also Block $targetName',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'You will no longer receive direct messages or invites.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: _blockUser,
                          activeTrackColor: const Color(0xFFFF5252),
                          onChanged: (val) {
                            HapticFeedback.selectionClick();
                            setState(() => _blockUser = val);
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Submit Report Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submitReport,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF5252),
                        foregroundColor: Colors.white,
                        elevation: 6,
                        shadowColor: const Color(
                          0xFFFF5252,
                        ).withValues(alpha: 0.4),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isSubmitting
                          ? const Center(child: FuturisticLoadingIndicator())
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.shield_outlined, size: 20),
                                SizedBox(width: 8),
                                Text(
                                  'SUBMIT REPORT',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTargetSnapshotCard(
    String targetName,
    bool isDark,
    ThemeData theme,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF161A26)
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF00E5FF).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatarCached(
                imageUrl: widget.userAvatar,
                name: targetName,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      targetName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Target ID: ${widget.userId.length > 12 ? '${widget.userId.substring(0, 12)}...' : widget.userId}',
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF5252).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFFFF5252).withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  _isMessageReport ? 'MESSAGE' : 'USER',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFF5252),
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          if (_isMessageReport && widget.reportedContent != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F121C) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black12,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.format_quote_rounded,
                    size: 18,
                    color: Color(0xFF00E5FF),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.reportedContent!,
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.9,
                        ),
                        height: 1.35,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReasonTile(
    _ReportReasonItem reason,
    bool isDark,
    ThemeData theme,
  ) {
    final isSelected = _selectedReason == reason.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _selectedReason = reason.id);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isSelected
                  ? const Color(
                      0xFFFF5252,
                    ).withValues(alpha: isDark ? 0.15 : 0.1)
                  : (isDark
                        ? const Color(0xFF141722)
                        : theme.colorScheme.surfaceContainerHighest.withValues(
                            alpha: 0.4,
                          )),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? const Color(0xFFFF5252)
                    : (isDark ? Colors.white10 : Colors.black12),
                width: isSelected ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFFFF5252).withValues(alpha: 0.2)
                        : (isDark ? Colors.white10 : Colors.black12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    reason.icon,
                    size: 16,
                    color: isSelected
                        ? const Color(0xFFFF5252)
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reason.title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: isSelected
                              ? const Color(0xFFFF5252)
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        reason.description,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                RadioGroup<String>(
                  groupValue: _selectedReason,
                  onChanged: (val) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedReason = val);
                  },
                  child: Radio<String>(
                    value: reason.id,
                    activeColor: const Color(0xFFFF5252),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
