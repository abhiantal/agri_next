// ============================================================
// FILE: lib/features/social/stories/bottom_sheets/story_high_five_bottom_sheet.dart
// PURPOSE: Dedicated modal bottom sheet for Quantum High-Five & Story Whisper
// Conforms to app-standard DraggableScrollableSheet design with single border input
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/features/social/comments/repositories/comment_repository.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../models/action_story_model.dart';

class StoryHighFiveBottomSheet extends StatefulWidget {
  final ActionStoryItem story;
  final UserStoryGroup group;
  final void Function(String emoji) onSendCheer;

  const StoryHighFiveBottomSheet({
    super.key,
    required this.story,
    required this.group,
    required this.onSendCheer,
  });

  /// Static helper to display the bottom sheet
  static Future<void> show(
    BuildContext context, {
    required ActionStoryItem story,
    required UserStoryGroup group,
    required void Function(String emoji) onSendCheer,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetContext) => StoryHighFiveBottomSheet(
        story: story,
        group: group,
        onSendCheer: onSendCheer,
      ),
    );
  }

  @override
  State<StoryHighFiveBottomSheet> createState() =>
      _StoryHighFiveBottomSheetState();
}

class _StoryHighFiveBottomSheetState extends State<StoryHighFiveBottomSheet> {
  final TextEditingController _textController = TextEditingController();
  int _highFiveCount = 0;
  bool _isSending = false;

  final List<String> _quickInspirations = const [
    '🔥 Pure Dedication!',
    '⚡ Locked in!',
    '🚀 Leveling Up!',
    '🙌 Massive High-Five!',
    '💯 Unstoppable Grind!',
    '👑 Legend Work!',
  ];

  void _tapHighFive() {
    setState(() {
      _highFiveCount++;
    });
    HapticFeedback.heavyImpact();
    widget.onSendCheer('👏');
  }

  Future<void> _sendComment(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
    });

    try {
      HapticFeedback.mediumImpact();
      widget.onSendCheer('🔥');

      await CommentRepository().addComment(
        postId: widget.story.id,
        content: trimmed,
      );

      if (mounted) {
        AppSnackbar.success(
          '🚀 High-five & whisper beamed to @${widget.group.username}!',
        );
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      logW('Failed to send story whisper: $e');
      if (mounted) {
        AppSnackbar.error('Could not beam whisper');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.58,
      minChildSize: 0.32,
      maxChildSize: 0.94,
      expand: false,
      snap: true,
      snapSizes: const [0.58, 0.94],
      builder: (sheetContext, sheetScrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(bottom: bottomInset),
                child: Column(
                  children: [
                    // Standard Header
                    StandardBottomSheetHeader(
                      title: 'High-Five & Resonance',
                      subtitle:
                          'Beam cheers & whispers to @${widget.group.username}',
                      icon: Icons.front_hand_rounded,
                      showDragHandle: true,
                      showDivider: true,
                    ),

                    // Scrollable content linked to sheetScrollController
                    Expanded(
                      child: SingleChildScrollView(
                        controller: sheetScrollController,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Target Creator Card
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  UserAvatarCached(
                                    imageUrl: widget.group.avatarUrl,
                                    name: widget.group.displayName,
                                    size: 40,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.group.displayName,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                        ),
                                        Text(
                                          '@${widget.group.username}',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colorScheme.primary,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 11,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colorScheme.secondaryContainer,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.bolt_rounded,
                                          color:
                                              colorScheme.onSecondaryContainer,
                                          size: 14,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'QUANTUM VIBE',
                                          style: TextStyle(
                                            color: colorScheme
                                                .onSecondaryContainer,
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // High-Five Energy Reactor Button
                            GestureDetector(
                              onTap: _tapHighFive,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                  horizontal: 16,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: _highFiveCount == 0
                                        ? [
                                            colorScheme.primary,
                                            colorScheme.tertiary,
                                          ]
                                        : [
                                            const Color(0xFFEC4899),
                                            const Color(0xFFF59E0B),
                                          ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          (_highFiveCount == 0
                                                  ? colorScheme.primary
                                                  : const Color(0xFFEC4899))
                                              .withValues(alpha: 0.35),
                                      blurRadius: 16,
                                      spreadRadius: 1,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text(
                                      '🖐️',
                                      style: TextStyle(fontSize: 26),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _highFiveCount == 0
                                                ? 'TAP TO SEND HIGH-FIVE!'
                                                : 'HIGH-FIVE ENERGY: x$_highFiveCount 🔥',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 14,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                          Text(
                                            _highFiveCount == 0
                                                ? 'Multi-tap to charge energy resonance'
                                                : 'Overcharging quantum vibes!',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: Colors.white.withValues(
                                                alpha: 0.85,
                                              ),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Quick Cyber Praise Chips
                            SizedBox(
                              height: 36,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _quickInspirations.length,
                                separatorBuilder: (_, index) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, idx) {
                                  final text = _quickInspirations[idx];
                                  return InkWell(
                                    onTap: () => _sendComment(text),
                                    borderRadius: BorderRadius.circular(18),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme
                                            .surfaceContainerHighest
                                            .withValues(alpha: 0.6),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: colorScheme.outlineVariant
                                              .withValues(alpha: 0.6),
                                          width: 1,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        text,
                                        style: TextStyle(
                                          color: colorScheme.onSurface,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 14),

                            // Direct Story Whisper Input Field (Single Clean Border)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: colorScheme.outlineVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    color: colorScheme.primary,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _textController,
                                      style: TextStyle(
                                        color: colorScheme.onSurface,
                                        fontSize: 13.5,
                                      ),
                                      cursorColor: colorScheme.primary,
                                      decoration: InputDecoration(
                                        hintText: 'Whisper a message...',
                                        hintStyle: TextStyle(
                                          color: colorScheme.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        errorBorder: InputBorder.none,
                                        disabledBorder: InputBorder.none,
                                        isDense: true,
                                        filled: false,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              vertical: 14,
                                            ),
                                      ),
                                      onSubmitted: _sendComment,
                                    ),
                                  ),
                                  IconButton(
                                    icon: _isSending
                                        ? SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: colorScheme.primary,
                                            ),
                                          )
                                        : Icon(
                                            Icons.send_rounded,
                                            color: colorScheme.primary,
                                            size: 20,
                                          ),
                                    onPressed: () =>
                                        _sendComment(_textController.text),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
