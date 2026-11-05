import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';

class PostCaption extends StatefulWidget {
  final String text;
  final List<String>? hashtags;
  final List<String>? mentions;
  final bool isExpanded;
  final VoidCallback onExpandToggle;
  final int? maxLines;
  final TextStyle? textStyle;
  final TextStyle? mentionStyle;
  final TextStyle? hashtagStyle;

  const PostCaption({
    super.key,
    required this.text,
    this.hashtags,
    this.mentions,
    required this.isExpanded,
    required this.onExpandToggle,
    this.maxLines = 2,
    this.textStyle,
    this.mentionStyle,
    this.hashtagStyle,
  });

  @override
  State<PostCaption> createState() => _PostCaptionState();
}

class _PostCaptionState extends State<PostCaption> {
  @override
  void initState() {
    super.initState();
    _checkIfNeedsMore();
  }

  void _checkIfNeedsMore() {
    // Simple check - if text length > 200 chars, show "more" button
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final defaultTextStyle =
        widget.textStyle ??
        theme.textScheme.bodyMedium?.copyWith(
          fontSize: 15,
          height: 1.4,
          letterSpacing: 0.2,
        ) ??
        const TextStyle(fontSize: 15, height: 1.4, letterSpacing: 0.2);

    final defaultHashtagStyle =
        widget.hashtagStyle ??
        defaultTextStyle.copyWith(
          color: theme.colorScheme.secondary,
          fontWeight: FontWeight.w600,
        );

    final textSpan = _buildTextSpans(context, defaultTextStyle);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, size) {
              final textPainter = TextPainter(
                text: textSpan,
                maxLines: widget.maxLines,
                textDirection: Directionality.of(context),
              );
              textPainter.layout(maxWidth: size.maxWidth);

              final isOverflowing = textPainter.didExceedMaxLines;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: textSpan,
                    maxLines: widget.isExpanded ? null : widget.maxLines,
                    overflow: widget.isExpanded
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    textScaler: MediaQuery.textScalerOf(context),
                  ),
                  if (isOverflowing || widget.isExpanded)
                    GestureDetector(
                      onTap: widget.onExpandToggle,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          widget.isExpanded ? 'Read less' : 'Read more',
                          style: theme.textScheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),

          if (widget.hashtags != null &&
              widget.hashtags!.isNotEmpty &&
              !_hasHashtagsInText())
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: widget.hashtags!.map((tag) {
                  return GestureDetector(
                    onTap: () => _navigateToHashtag(context, tag),
                    child: Text(
                      tag.startsWith('#') ? tag : '#$tag',
                      style: defaultHashtagStyle,
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  TextSpan _buildTextSpans(BuildContext context, TextStyle defaultTextStyle) {
    final theme = Theme.of(context);
    final List<TextSpan> spans = [];
    final RegExp mentionRegex = RegExp(r'@(\w+)');
    final RegExp hashtagRegex = RegExp(r'#(\w+)');

    final mentionStyle =
        widget.mentionStyle ??
        defaultTextStyle.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        );

    final hashtagStyle =
        widget.hashtagStyle ??
        defaultTextStyle.copyWith(
          color: theme.colorScheme.secondary,
          fontWeight: FontWeight.w600,
        );

    String text = widget.text.trim();
    if (!widget.isExpanded) {
      text = text.replaceAll(RegExp(r'[\r\n]+'), ' ');
      text = text.replaceAll(RegExp(r'\s{2,}'), ' ');
    }
    int currentIndex = 0;

    // Combine all matches
    final matches = <RegExpMatch>[
      ...mentionRegex.allMatches(text),
      ...hashtagRegex.allMatches(text),
    ]..sort((a, b) => a.start.compareTo(b.start));

    for (final match in matches) {
      // Add text before match
      if (match.start > currentIndex) {
        spans.add(
          TextSpan(
            text: text.substring(currentIndex, match.start),
            style: defaultTextStyle,
          ),
        );
      }

      // Add clickable mention/hashtag
      final isMention = match.group(0)!.startsWith('@');
      spans.add(
        TextSpan(
          text: match.group(0),
          style: isMention ? mentionStyle : hashtagStyle,
          recognizer: TapGestureRecognizer()
            ..onTap = () {
              if (isMention) {
                _navigateToProfile(context, match.group(1)!);
              } else {
                _navigateToHashtag(context, match.group(1)!);
              }
            },
        ),
      );

      currentIndex = match.end;
    }

    // Add remaining text
    if (currentIndex < text.length) {
      spans.add(
        TextSpan(
          text: widget.isExpanded
              ? text.substring(currentIndex)
              : text.substring(currentIndex),
          style: defaultTextStyle,
        ),
      );
    }

    return TextSpan(children: spans);
  }

  bool _hasHashtagsInText() {
    if (widget.hashtags == null) return false;
    final hashtagRegex = RegExp(r'#(\w+)');
    final matches = hashtagRegex.allMatches(widget.text);
    return matches.isNotEmpty;
  }

  void _navigateToProfile(BuildContext context, String username) {
    // Navigate to profile by username
    // This would need a method to get user ID from username
  }

  void _navigateToHashtag(BuildContext context, String tag) {
    context.pushNamed('hashtagFeed', pathParameters: {'tag': tag});
  }
}

extension _ThemeTextScheme on ThemeData {
  TextTheme get textScheme => textTheme;
}
