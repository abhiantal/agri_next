// lib/ai_services/features/ai_chat/widgets/ai_chat_bubble.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/ai_services/utils/ai_markdown_cleaner.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/widgets/app_snackbar.dart';

MediaFileType _resolveFileType(String? type, String path) {
  if (type == 'video') return MediaFileType.video;
  if (type == 'audio') return MediaFileType.audio;
  if (type == 'document') return MediaFileType.document;
  if (type == 'image') return MediaFileType.image;
  return EnhancedMediaFile.detectMediaType(path);
}

bool _isValidMedia(String? path) {
  if (path == null || path.trim().isEmpty) return false;
  if (path.startsWith('http://') || path.startsWith('https://')) return true;
  try {
    return File(path).existsSync();
  } catch (_) {
    return false;
  }
}

class AiChatMessageTile extends StatefulWidget {
  final AiChatMessage message;
  final bool isDark;
  final void Function(String messageId, bool? isLiked)? onReaction;
  final void Function(String promptText)? onEditPrompt;
  final void Function(String messageId, String newText)? onSaveEdit;
  final void Function(AiChatMessage message)? onReply;
  final void Function(AiChatMessage message)? onRegenerate;

  const AiChatMessageTile({
    super.key,
    required this.message,
    required this.isDark,
    this.onReaction,
    this.onEditPrompt,
    this.onSaveEdit,
    this.onReply,
    this.onRegenerate,
  });

  @override
  State<AiChatMessageTile> createState() => _AiChatMessageTileState();
}

class _AiChatMessageTileState extends State<AiChatMessageTile> {
  bool _isEditing = false;
  late TextEditingController _editController;
  final FocusNode _editFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _editController = TextEditingController(text: widget.message.text);
  }

  @override
  void didUpdateWidget(covariant AiChatMessageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.text != widget.message.text && !_isEditing) {
      _editController.text = widget.message.text;
    }
  }

  @override
  void dispose() {
    _editController.dispose();
    _editFocusNode.dispose();
    super.dispose();
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '$hour:$min $period';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final message = widget.message;
    final isDark = widget.isDark;

    if (message.isUser) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Flexible(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  gradient: isDark
                      ? const LinearGradient(
                          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : LinearGradient(
                          colors: [
                            colorScheme.primary,
                            colorScheme.primary.withValues(alpha: 0.88),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(4),
                  ),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155).withValues(alpha: 0.8)
                        : colorScheme.outlineVariant.withValues(alpha: 0.3),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.3 : 0.08,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Quoted reply snippet if this prompt is replying to an AI answer
                    if (message.replyToText != null &&
                        message.replyToText!.isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: const Border(
                            left: BorderSide(
                              color: Color(0xFF00F2FE),
                              width: 3,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Replying to NOVA AI',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF00F2FE),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              message.replyToText!,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Media Attachment preview
                    if (_isValidMedia(message.mediaPath)) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            constraints: const BoxConstraints(
                              maxWidth: 260,
                              maxHeight: 200,
                            ),
                            child: EnhancedMediaDisplay(
                              mediaFiles: [
                                EnhancedMediaFile(
                                  id: message.id,
                                  url: message.mediaPath!,
                                  type: _resolveFileType(
                                    message.mediaType,
                                    message.mediaPath!,
                                  ),
                                  isLocal: true,
                                  fileName: message.mediaPath!
                                      .split(RegExp(r'[\\/]'))
                                      .last,
                                ),
                              ],
                              config: const MediaDisplayConfig(
                                layoutMode: MediaLayoutMode.single,
                                borderRadius: 12,
                                allowFullScreen: true,
                                showDetails: false,
                                showFileName: true,
                                allowDelete: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],

                    // ChatGPT-Style Inline Query Editor or Normal Read View
                    if (_isEditing) ...[
                      Container(
                        constraints: const BoxConstraints(minWidth: 240),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _editController,
                              focusNode: _editFocusNode,
                              maxLines: null,
                              minLines: 1,
                              autofocus: true,
                              style: const TextStyle(
                                color: Color(0xFFF8FAFC),
                                fontSize: 14.5,
                                height: 1.45,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: true,
                                fillColor: Colors.black.withValues(alpha: 0.25),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                hintText: 'Edit your prompt...',
                                hintStyle: TextStyle(
                                  color: const Color(
                                    0xFF94A3B8,
                                  ).withValues(alpha: 0.6),
                                  fontSize: 14,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                    color: const Color(
                                      0xFF00F2FE,
                                    ).withValues(alpha: 0.4),
                                    width: 1,
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                    color: const Color(
                                      0xFF00F2FE,
                                    ).withValues(alpha: 0.4),
                                    width: 1,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: const BorderSide(
                                    color: Color(0xFF00F2FE),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                // Cancel Button
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    setState(() {
                                      _isEditing = false;
                                      _editController.text = message.text;
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      'Cancel',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                // Save & Submit Button
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    final newText = _editController.text.trim();
                                    if (newText.isNotEmpty) {
                                      setState(() => _isEditing = false);
                                      if (widget.onSaveEdit != null) {
                                        widget.onSaveEdit!(message.id, newText);
                                      } else {
                                        widget.onEditPrompt?.call(newText);
                                      }
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color(0xFF00F2FE),
                                          Color(0xFF4FACFE),
                                        ],
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(
                                            0xFF00F2FE,
                                          ).withValues(alpha: 0.35),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.send_rounded,
                                          size: 13,
                                          color: Colors.black,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'Save & Submit',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      // Main Query Text - High Contrast & Crisp
                      SelectableText(
                        message.text,
                        style: const TextStyle(
                          color: Color(0xFFF8FAFC),
                          fontSize: 14.5,
                          height: 1.45,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0.1,
                        ),
                      ),

                      const SizedBox(height: 8),

                      // User Query Action Footer (Time + Copy + Edit)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _formatTime(message.timestamp),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: const Color(
                                0xFF94A3B8,
                              ).withValues(alpha: 0.75),
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Copy Query
                          InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () {
                              Clipboard.setData(
                                ClipboardData(text: message.text),
                              );
                              AppSnackbar.success('Query copied to clipboard');
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Icon(
                                Icons.copy_rounded,
                                size: 13,
                                color: const Color(
                                  0xFF94A3B8,
                                ).withValues(alpha: 0.75),
                              ),
                            ),
                          ),
                          // Edit Query Prompt (Enter ChatGPT-style inline edit)
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () {
                              setState(() {
                                _isEditing = true;
                                _editController.text = message.text;
                              });
                              _editFocusNode.requestFocus();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Icon(
                                Icons.edit_rounded,
                                size: 13,
                                color: const Color(
                                  0xFF94A3B8,
                                ).withValues(alpha: 0.75),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // AI Message Tile (Clean, Full-Width Left-Aligned)
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      )
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.7,
                      ),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(4),
                  topRight: Radius.circular(18),
                  bottomLeft: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                ),
                border: Border.all(
                  color: message.isError
                      ? colorScheme.error.withValues(alpha: 0.5)
                      : colorScheme.outlineVariant.withValues(alpha: 0.3),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Meta Header (Clean with embedded sparkle icon)
                  Row(
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 14,
                        color: Color(0xFF00F2FE),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'NOVA AI',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (message.provider != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: 0.3,
                              ),
                              width: 0.5,
                            ),
                          ),
                          child: Text(
                            message.provider!,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (message.fromMemPalace) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.psychology_rounded,
                          size: 14,
                          color: AppTheme.mintAccent,
                        ),
                        const SizedBox(width: 2),
                        const Text(
                          'MemPalace',
                          style: TextStyle(
                            fontSize: 9.5,
                            color: AppTheme.mintAccent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      const Spacer(),
                    ],
                  ),
                  Divider(
                    height: 16,
                    thickness: 0.5,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                  ),

                  // Rich Formatted Message Text
                  _FormattedMarkdownText(
                    text: message.text,
                    colorScheme: colorScheme,
                  ),

                  const SizedBox(height: 10),
                  Divider(
                    height: 10,
                    thickness: 0.4,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                  ),
                  const SizedBox(height: 4),

                  // ── Interactive Action Bar: Like, Dislike, Copy, Reply, Regenerate ──
                  Row(
                    children: [
                      // Thumbs Up / Like
                      _BubbleActionIcon(
                        icon: message.isLiked == true
                            ? Icons.thumb_up_rounded
                            : Icons.thumb_up_outlined,
                        color: message.isLiked == true
                            ? AppTheme.mintAccent
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                        tooltip: 'Helpful',
                        onTap: () {
                          widget.onReaction?.call(
                            message.id,
                            message.isLiked == true ? null : true,
                          );
                        },
                      ),
                      const SizedBox(width: 6),

                      // Thumbs Down / Dislike
                      _BubbleActionIcon(
                        icon: message.isLiked == false
                            ? Icons.thumb_down_rounded
                            : Icons.thumb_down_outlined,
                        color: message.isLiked == false
                            ? AppTheme.roseAccent
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                        tooltip: 'Not helpful',
                        onTap: () {
                          widget.onReaction?.call(
                            message.id,
                            message.isLiked == false ? null : false,
                          );
                        },
                      ),
                      const SizedBox(width: 6),

                      // Copy Response cleanly formatted (ChatGPT style)
                      _BubbleActionIcon(
                        icon: Icons.copy_rounded,
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.65,
                        ),
                        tooltip: 'Copy clean text',
                        onTap: () {
                          final clean = AiMarkdownCleaner.formatForClipboard(
                            message.text,
                          );
                          Clipboard.setData(ClipboardData(text: clean));
                          AppSnackbar.success(
                            'Clean response copied to clipboard',
                          );
                        },
                      ),

                      // Reply to this AI answer
                      if (widget.onReply != null) ...[
                        const SizedBox(width: 6),
                        _BubbleActionIcon(
                          icon: Icons.reply_rounded,
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.65,
                          ),
                          tooltip: 'Reply to this message',
                          onTap: () => widget.onReply?.call(message),
                        ),
                      ],

                      // Regenerate Answer
                      if (widget.onRegenerate != null) ...[
                        const SizedBox(width: 6),
                        _BubbleActionIcon(
                          icon: Icons.refresh_rounded,
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.65,
                          ),
                          tooltip: 'Regenerate answer',
                          onTap: () => widget.onRegenerate?.call(message),
                        ),
                      ],

                      const Spacer(),

                      // Timestamp
                      Text(
                        _formatTime(message.timestamp),
                        style: TextStyle(
                          fontSize: 10.5,
                          color: colorScheme.onSurfaceVariant.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                    ],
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

class _BubbleActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _BubbleActionIcon({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(icon, size: 15, color: color),
          ),
        ),
      ),
    );
  }
}

/// Rich Markdown Text Renderer that parses bold, bullet points, headers, and code
class _FormattedMarkdownText extends StatelessWidget {
  final String text;
  final ColorScheme colorScheme;

  const _FormattedMarkdownText({required this.text, required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    final baseColor = colorScheme.onSurface;
    final boldColor = colorScheme.primary;

    // Sanitize and format structured text cleanly (converts tables, stray HTML & <br>)
    final cleanText = AiMarkdownCleaner.formatForClipboard(text);

    // Split text into lines
    final lines = cleanText.split('\n');
    final widgets = <Widget>[];

    for (final line in lines) {
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      // Headers (e.g. # Title, ## Subtitle)
      if (trimmed.startsWith('# ') ||
          trimmed.startsWith('## ') ||
          trimmed.startsWith('### ')) {
        final headerText = trimmed.replaceFirst(RegExp(r'^#+\s*'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              headerText,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: boldColor,
                letterSpacing: -0.2,
              ),
            ),
          ),
        );
        continue;
      }

      // Blockquotes (e.g. > Quote)
      if (trimmed.startsWith('>')) {
        final quoteText = trimmed.replaceFirst(RegExp(r'^>\s*'), '');
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
              border: Border(
                left: BorderSide(color: colorScheme.primary, width: 3),
              ),
              borderRadius: const BorderRadius.horizontal(
                right: Radius.circular(6),
              ),
            ),
            child: Text(
              quoteText,
              style: TextStyle(
                fontSize: 13.5,
                fontStyle: FontStyle.italic,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
        continue;
      }

      // Indented sub-bullets and standard text lines
      final indentCount = line.length - line.trimLeft().length;
      final leftPadding = (indentCount * 5.0).clamp(0.0, 28.0);

      widgets.add(
        Padding(
          padding: EdgeInsets.only(left: leftPadding, top: 1.5, bottom: 1.5),
          child: SelectableText.rich(
            TextSpan(
              children: _parseInlineMarkdown(
                line.trimLeft(),
                baseColor,
                boldColor,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  List<TextSpan> _parseInlineMarkdown(
    String line,
    Color baseColor,
    Color boldColor,
  ) {
    final spans = <TextSpan>[];
    final regExp = RegExp(r'\*\*(.*?)\*\*|\*(.*?)\*|`(.*?)`');
    int lastIndex = 0;

    for (final match in regExp.allMatches(line)) {
      if (match.start > lastIndex) {
        spans.add(
          TextSpan(
            text: line.substring(lastIndex, match.start),
            style: TextStyle(fontSize: 14, height: 1.45, color: baseColor),
          ),
        );
      }

      if (match.group(1) != null) {
        // **bold**
        spans.add(
          TextSpan(
            text: match.group(1),
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              fontWeight: FontWeight.bold,
              color: boldColor,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        // *italic*
        spans.add(
          TextSpan(
            text: match.group(2),
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              fontStyle: FontStyle.italic,
              color: baseColor,
            ),
          ),
        );
      } else if (match.group(3) != null) {
        // `code`
        spans.add(
          TextSpan(
            text: ' ${match.group(3)} ',
            style: TextStyle(
              fontSize: 13,
              fontFamily: 'monospace',
              color: colorScheme.primary,
              backgroundColor: colorScheme.surfaceContainerHighest,
            ),
          ),
        );
      }
      lastIndex = match.end;
    }

    if (lastIndex < line.length) {
      spans.add(
        TextSpan(
          text: line.substring(lastIndex),
          style: TextStyle(fontSize: 14, height: 1.45, color: baseColor),
        ),
      );
    }

    return spans;
  }
}
