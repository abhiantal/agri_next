// ============================================================
// JOIN SQUAD CARD
// ============================================================
// PURPOSE: Dedicated, ultra-premium Card component for entering
//          a 6-digit Squad invite code with individual
//          interactive character boxes, clipboard paste detection,
//          instant feedback, and seamless Ultimate access activation.
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/futuristic_loading_indicator.dart';
import '../services/squad_service.dart';

class JoinSquadCard extends StatefulWidget {
  final VoidCallback onJoined;
  final String? initialCode;
  final VoidCallback? onCancel;

  const JoinSquadCard({
    super.key,
    required this.onJoined,
    this.initialCode,
    this.onCancel,
  });

  /// Displays the JoinSquadCard inside a sleek modern dialog
  static Future<void> show(
    BuildContext context, {
    required VoidCallback onJoined,
    String? initialCode,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.75),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: SingleChildScrollView(
          child: JoinSquadCard(
            initialCode: initialCode,
            onJoined: () {
              Navigator.of(ctx).pop();
              onJoined();
            },
            onCancel: () => Navigator.of(ctx).pop(),
          ),
        ),
      ),
    );
  }

  @override
  State<JoinSquadCard> createState() => _JoinSquadCardState();
}

// Backward-compatibility alias
typedef JoinStudySquadCard = JoinSquadCard;

class _JoinSquadCardState extends State<JoinSquadCard> {
  static const int _codeLength = 6;
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  bool _isSubmitting = false;
  String? _errorMessage;

  static const Color _purple = Color(0xFF7C3AED);
  static const Color _purpleLight = Color(0xFFA78BFA);
  static const Color _emerald = Color(0xFF10B981);

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null && widget.initialCode!.trim().isNotEmpty) {
      _controller.text = _cleanCode(widget.initialCode!);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _cleanCode(String raw) {
    return raw.replaceAll(' ', '').replaceAll('-', '').toUpperCase().trim();
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text ?? '';
    final cleaned = _cleanCode(text);

    if (cleaned.isNotEmpty) {
      final truncated = cleaned.length > _codeLength
          ? cleaned.substring(0, _codeLength)
          : cleaned;
      setState(() {
        _controller.text = truncated;
        _errorMessage = null;
      });
      if (truncated.length == _codeLength) {
        _submitCode();
      }
    } else {
      AppSnackbar.warning("No code found on clipboard");
    }
  }

  Future<void> _submitCode() async {
    final code = _cleanCode(_controller.text);
    if (code.length < _codeLength) {
      setState(() {
        _errorMessage = 'Please enter all 6 characters of the Squad Code.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final profile =
        context.read<ProfileProvider>().currentProfile ??
        context.read<ProfileProvider>().myProfile;

    final userId = profile?.id ?? '';
    final name = profile?.displayName.isNotEmpty == true
        ? profile!.displayName
        : (profile?.username ?? 'Member');
    final username = profile?.username ?? 'user';
    final avatarUrl = profile?.profileUrl;

    final res = await SquadService().joinSquadWithCode(
      inviteCode: code,
      userId: userId,
      name: name,
      username: username,
      avatarUrl: avatarUrl,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res.success) {
      AppSnackbar.success('Welcome to the Squad!', description: res.message);
      widget.onJoined();
    } else {
      setState(() {
        _errorMessage = res.message;
      });
      AppSnackbar.error('Cannot Join Squad', description: res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final code = _controller.text;
    final isComplete = code.length == _codeLength;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF1E1B4B),
                  Color(0xFF13172A),
                  Color(0xFF0F172A),
                ],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  colorScheme.surface,
                  colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  colorScheme.surface,
                ],
              ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark
              ? _purple.withValues(alpha: 0.35)
              : colorScheme.outlineVariant,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: _purple.withValues(alpha: isDark ? 0.15 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.4)
                : Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top row: Badge and optional cancel button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _purple.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: (isDark ? _purpleLight : _purple).withValues(
                      alpha: 0.4,
                    ),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bolt_rounded,
                      size: 14,
                      color: isDark ? _purpleLight : _purple,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'SQUAD INVITE',
                      style: TextStyle(
                        color: isDark ? _purpleLight : _purple,
                        fontWeight: FontWeight.w900,
                        fontSize: 10.5,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onCancel != null)
                IconButton(
                  onPressed: widget.onCancel,
                  icon: Icon(
                    Icons.close_rounded,
                    color: isDark
                        ? Colors.white60
                        : colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Close',
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Title & Description
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [_purple, Color(0xFF9333EA)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: _purple.withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.vpn_key_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Join a Squad',
                      style: TextStyle(
                        color: isDark ? Colors.white : colorScheme.onSurface,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Enter the 6-digit squad code from your leader to unlock full Ultimate Elite access for free.',
                      style: TextStyle(
                        color: isDark
                            ? Colors.white70
                            : colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 22),

          // Interactive 6-Digit Character Input Boxes
          GestureDetector(
            onTap: () => _focusNode.requestFocus(),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Hidden underlying text input to capture soft & hardware keyboards
                Opacity(
                  opacity: 0.0,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(_codeLength),
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _errorMessage = null;
                      });
                      if (val.length == _codeLength) {
                        _submitCode();
                      }
                    },
                  ),
                ),

                // Rendered 6 Neon Character Boxes (Adaptive & Responsive)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final boxWidth =
                        ((constraints.maxWidth - (_codeLength - 1) * 6) /
                                _codeLength)
                            .clamp(32.0, 48.0);
                    final boxHeight = boxWidth * 1.18;

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(_codeLength, (index) {
                        final isFilled = index < code.length;
                        final isCurrent =
                            index == code.length && _focusNode.hasFocus;
                        final char = isFilled ? code[index].toUpperCase() : '';

                        return AnimatedContainer(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          width: boxWidth,
                          height: boxHeight,
                          decoration: BoxDecoration(
                            color: isFilled
                                ? _purple.withValues(
                                    alpha: isDark ? 0.22 : 0.12,
                                  )
                                : (isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : colorScheme.surfaceContainerHighest
                                            .withValues(alpha: 0.6)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isCurrent
                                  ? (isDark ? _purpleLight : _purple)
                                  : isFilled
                                  ? _purple.withValues(
                                      alpha: isDark ? 0.7 : 0.5,
                                    )
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.12)
                                        : colorScheme.outlineVariant),
                              width: isCurrent ? 2 : 1.2,
                            ),
                            boxShadow: isCurrent
                                ? [
                                    BoxShadow(
                                      color: _purple.withValues(alpha: 0.5),
                                      blurRadius: 10,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                char.isNotEmpty
                                    ? char
                                    : (isCurrent ? '|' : '•'),
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  color: char.isNotEmpty
                                      ? (isDark
                                            ? Colors.white
                                            : colorScheme.onSurface)
                                      : (isCurrent
                                            ? (isDark ? _purpleLight : _purple)
                                            : (isDark
                                                  ? Colors.white24
                                                  : colorScheme.onSurfaceVariant
                                                        .withValues(
                                                          alpha: 0.3,
                                                        ))),
                                  fontWeight: FontWeight.w900,
                                  fontSize: 20,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Helper row: Paste button and Clear button
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: _pasteFromClipboard,
                icon: Icon(
                  Icons.content_paste_rounded,
                  size: 14,
                  color: isDark ? _purpleLight : _purple,
                ),
                label: Text(
                  'Paste Code',
                  style: TextStyle(
                    color: isDark ? _purpleLight : _purple,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              if (code.isNotEmpty)
                TextButton(
                  onPressed: () {
                    _controller.clear();
                    setState(() => _errorMessage = null);
                  },
                  child: Text(
                    'Clear',
                    style: TextStyle(
                      color: isDark
                          ? Colors.white54
                          : colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),

          // Inline Error Message if any
          if (_errorMessage != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.redAccent.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Colors.redAccent,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 14),

          // Feature Inclusions Preview
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.04)
                  : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.verified_rounded, size: 16, color: _emerald),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Unlocks unlimited tasks, personal diary, deep analytics, and squad rank board.',
                    style: TextStyle(
                      color: isDark
                          ? Colors.white70
                          : colorScheme.onSurfaceVariant,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // Submit Action Button
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: (_isSubmitting || !isComplete) ? null : _submitCode,
              style: ElevatedButton.styleFrom(
                backgroundColor: isComplete
                    ? _purple
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : colorScheme.surfaceContainerHighest),
                foregroundColor: Colors.white,
                disabledBackgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : colorScheme.surfaceContainerHighest,
                disabledForegroundColor: isDark
                    ? Colors.white38
                    : colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                elevation: isComplete ? 6 : 0,
                shadowColor: _purple.withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: FuturisticLoadingIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isComplete
                              ? Icons.check_circle_rounded
                              : Icons.login_rounded,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isComplete
                              ? 'Join Squad Now (Free)'
                              : 'Enter 6-Digit Code',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
