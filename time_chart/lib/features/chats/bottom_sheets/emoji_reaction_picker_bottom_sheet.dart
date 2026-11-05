import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Standalone bottom sheet for picking an emoji reaction.
class EmojiReactionPickerBottomSheet extends StatelessWidget {
  final ValueChanged<String> onEmojiSelected;

  const EmojiReactionPickerBottomSheet({
    super.key,
    required this.onEmojiSelected,
  });

  static Future<void> show({
    required BuildContext context,
    required ValueChanged<String> onEmojiSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) =>
          EmojiReactionPickerBottomSheet(onEmojiSelected: onEmojiSelected),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      height: 380 + bottomPadding,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        bottom: true,
        child: Column(
          children: [
            StandardBottomSheetHeader(
              title: 'React with Emoji',
              icon: Icons.add_reaction_rounded,
              showDragHandle: true,
              showCloseButton: true,
              onClose: () => Navigator.pop(context),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                child: EmojiPicker(
                  onEmojiSelected: (_, emoji) {
                    HapticFeedback.lightImpact();
                    Navigator.pop(context);
                    onEmojiSelected(emoji.emoji);
                  },
                  config: Config(
                    height: 280,
                    checkPlatformCompatibility: true,
                    emojiViewConfig: EmojiViewConfig(
                      backgroundColor: isDark
                          ? const Color(0xFF1E1E1E)
                          : colorScheme.surface,
                      columns: 7,
                      emojiSizeMax: 28,
                      noRecents: Text(
                        'No recent emojis',
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white38 : Colors.black38,
                        ),
                      ),
                    ),
                    categoryViewConfig: CategoryViewConfig(
                      initCategory: Category.SMILEYS,
                      backgroundColor: isDark
                          ? const Color(0xFF252525)
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.5,
                            ),
                      iconColor: isDark ? Colors.white54 : Colors.black45,
                      iconColorSelected: colorScheme.primary,
                      indicatorColor: colorScheme.primary,
                    ),
                    bottomActionBarConfig: const BottomActionBarConfig(
                      enabled: false,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
