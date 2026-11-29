import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:time_chart/features/chats/model/chat_member_model.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';

/// Highly polished 3-dot bouncing wave animation.
/// Uses a single continuous controller with staggered phase offsets for 60fps performance.
class TypingDotsAnimation extends StatefulWidget {
  final double dotSize;
  final double dotSpacing;
  final Color? color;
  final Gradient? gradient;

  const TypingDotsAnimation({
    super.key,
    this.dotSize = 6.0,
    this.dotSpacing = 3.5,
    this.color,
    this.gradient,
  });

  @override
  State<TypingDotsAnimation> createState() => _TypingDotsAnimationState();
}

class _TypingDotsAnimationState extends State<TypingDotsAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        widget.color ?? Theme.of(context).colorScheme.primary;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: List.generate(3, (index) {
            // Staggered sine phase offset for wave effect
            final phase = (_controller.value * 2 * math.pi) - (index * 0.7);
            final sineVal = math.sin(phase);
            // Height translation range: -4px to +1px
            final translateY = (sineVal < 0) ? sineVal * 4.0 : sineVal * 1.0;
            // Scale range: 0.85 to 1.25
            final scale = 0.95 + (0.25 * ((sineVal + 1) / 2));
            // Opacity range: 0.45 to 1.0
            final opacity = 0.45 + (0.55 * ((sineVal + 1) / 2));

            return Container(
              margin: EdgeInsets.symmetric(horizontal: widget.dotSpacing / 2),
              child: Transform.translate(
                offset: Offset(0, translateY),
                child: Transform.scale(
                  scale: scale,
                  child: Container(
                    width: widget.dotSize,
                    height: widget.dotSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: widget.gradient,
                      color: widget.gradient == null
                          ? effectiveColor.withValues(alpha: opacity)
                          : null,
                      boxShadow: [
                        BoxShadow(
                          color: effectiveColor.withValues(
                            alpha: 0.25 * opacity,
                          ),
                          blurRadius: 4,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Floating in-chat typing bubble shown above the message input bar.
/// Displays avatars, rich formatted text, and smooth wave animation.
class ChatTypingBubble extends StatelessWidget {
  final List<ChatMemberModel> typingMembers;
  final String statusText;
  final bool isOneOnOne;

  const ChatTypingBubble({
    super.key,
    required this.typingMembers,
    required this.statusText,
    this.isOneOnOne = false,
  });

  @override
  Widget build(BuildContext context) {
    final isVisible = typingMembers.isNotEmpty;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        return FadeTransition(
          opacity: animation,
          child: SizeTransition(
            sizeFactor: animation,
            alignment: Alignment.topCenter,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.0, 0.4),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
        );
      },
      child: !isVisible
          ? const SizedBox.shrink()
          : Padding(
              key: const ValueKey('chat_typing_active_bubble'),
              padding: const EdgeInsets.only(
                left: 16,
                right: 16,
                bottom: 8,
                top: 4,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? colorScheme.surfaceContainerHighest.withValues(
                                alpha: 0.65,
                              )
                            : colorScheme.surface.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.22),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(
                              alpha: isDark ? 0.35 : 0.08,
                            ),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // User Avatar(s)
                          _buildAvatarStack(typingMembers, colorScheme),
                          const SizedBox(width: 8),

                          // Text Info
                          Flexible(
                            child: _buildTextContent(context, colorScheme),
                          ),
                          const SizedBox(width: 10),

                          // Bouncing Wave Dots
                          TypingDotsAnimation(
                            dotSize: 6.5,
                            dotSpacing: 3.5,
                            color: colorScheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildAvatarStack(
    List<ChatMemberModel> members,
    ColorScheme colorScheme,
  ) {
    if (members.isEmpty) return const SizedBox.shrink();

    if (members.length == 1) {
      final user = members.first;
      return UserAvatarCached(
        imageUrl: user.avatarUrl,
        name: user.fullName ?? user.username ?? 'U',
        size: 22,
        borderRadius: 11,
      );
    }

    // Two avatars overlapping
    return SizedBox(
      width: 34,
      height: 22,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            child: UserAvatarCached(
              imageUrl: members[0].avatarUrl,
              name: members[0].fullName ?? members[0].username ?? '1',
              size: 20,
              borderRadius: 10,
            ),
          ),
          Positioned(
            left: 14,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: colorScheme.surface, width: 1.5),
              ),
              child: UserAvatarCached(
                imageUrl: members[1].avatarUrl,
                name: members[1].fullName ?? members[1].username ?? '2',
                size: 20,
                borderRadius: 10,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextContent(BuildContext context, ColorScheme colorScheme) {
    if (isOneOnOne) {
      return Text(
        'typing...',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurfaceVariant,
        ),
      );
    }

    if (typingMembers.length == 1) {
      final name =
          typingMembers[0].fullName ?? typingMembers[0].username ?? 'Someone';
      return RichText(
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
          children: [
            TextSpan(
              text: name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(
              text: ' is typing',
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      );
    }

    if (typingMembers.length == 2) {
      final name1 =
          typingMembers[0].fullName ?? typingMembers[0].username ?? 'User 1';
      final name2 =
          typingMembers[1].fullName ?? typingMembers[1].username ?? 'User 2';
      return RichText(
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        text: TextSpan(
          style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
          children: [
            TextSpan(
              text: name1,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const TextSpan(text: ' & '),
            TextSpan(
              text: name2,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(
              text: ' are typing',
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      );
    }

    // 3 or more users
    final name1 =
        typingMembers[0].fullName ?? typingMembers[0].username ?? 'User';
    final remaining = typingMembers.length - 1;
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: TextStyle(fontSize: 13, color: colorScheme.onSurface),
        children: [
          TextSpan(
            text: name1,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(
            text: ' and $remaining others are typing',
            style: TextStyle(
              color: colorScheme.onSurfaceVariant,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact animated indicator for the AppBar subtitle.
class CompactTypingHeader extends StatelessWidget {
  final String text;
  final Color? color;

  const CompactTypingHeader({super.key, required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final themeColor = color ?? Theme.of(context).colorScheme.primary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        TypingDotsAnimation(dotSize: 4.0, dotSpacing: 2.5, color: themeColor),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text.isEmpty ? 'Typing...' : text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: themeColor,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
