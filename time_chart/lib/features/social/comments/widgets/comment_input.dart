import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'dart:async';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import '../../../../../media_utility/media_picker.dart';
import '../../../../../media_utility/universal_media_service.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';

class CommentInput extends StatefulWidget {
  final String postId;
  final String currentUserId;
  final bool isPostAuthor;

  const CommentInput({
    super.key,
    required this.postId,
    required this.currentUserId,
    required this.isPostAuthor,
  });

  @override
  State<CommentInput> createState() => _CommentInputState();
}

class _CommentInputState extends State<CommentInput>
    with TickerProviderStateMixin {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final List<String> _mentionSuggestions = [];
  bool _isSubmitting = false;
  bool _showEmojiPicker = false;
  bool _isFocused = false;
  final List<CommentMedia> _selectedMediaList = [];

  CommentMedia? get _effectiveMedia {
    if (_selectedMediaList.isEmpty) return null;
    if (_selectedMediaList.length == 1) return _selectedMediaList.first;
    return CommentMedia(
      type: _selectedMediaList.first.type,
      url: _selectedMediaList.first.url,
      items: List.unmodifiable(_selectedMediaList),
    );
  }

  Timer? _typingTimer;
  String? _lastReplyId;
  String? _lastEditId;

  @override
  void initState() {
    super.initState();
    _textController.addListener(_onTextChanged);
    _focusNode.addListener(() {
      if (!mounted) return;
      setState(() => _isFocused = _focusNode.hasFocus);
      if (_focusNode.hasFocus) {
        setState(() {
          _showEmojiPicker = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _focusNode.dispose();
    _typingTimer?.cancel();
    super.dispose();
  }

  void _onTextChanged() {
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        _detectMentions();
      }
    });

    context.read<CommentProvider>().updateInputText(
      widget.postId,
      _textController.text,
    );
  }

  void _detectMentions() {
    final text = _textController.text;
    final mentionRegex = RegExp(r'@(\w+)$');
    final matches = mentionRegex.allMatches(text);

    if (matches.isNotEmpty) {
      // final lastMatch = matches.last;
      // final query = lastMatch.group(1)?.toLowerCase() ?? '';
      // Fetch mention suggestions from your user service
    }
  }

  void _toggleEmojiPicker() {
    if (_showEmojiPicker) {
      _focusNode.requestFocus();
    } else {
      _focusNode.unfocus();
      SystemChannels.textInput.invokeMethod('TextInput.hide');
    }
    setState(() {
      _showEmojiPicker = !_showEmojiPicker;
    });
  }

  Future<void> _pickMedia() async {
    final remainingSlots = 3 - _selectedMediaList.length;
    if (remainingSlots <= 0) {
      AppSnackbar.warning(
        'Media Limit Reached',
        description: 'You can attach up to 3 media files per comment.',
      );
      return;
    }

    try {
      final files = await EnhancedMediaPicker.pickMultipleMedia(
        context,
        config: const MediaPickerConfig(
          allowCamera: true,
          allowGallery: true,
          allowImage: true, // ✅ Image/photo
          allowVideo: true, // ✅ Short video
          allowAudio: true, // ✅ Audio/voice
          allowDocument: false, // ❌ Keep out of normal comments
          autoCompress: true, // ✅ Compress uploads
          maxVideoDuration: Duration(seconds: 45), // ✅ Short video limit
          maxFileSizeMB: 20, // ✅ Reasonable size limit
          bucket: MediaBucket.socialMedia,
        ),
        maxFiles: remainingSlots,
      );

      if (files.isNotEmpty && mounted) {
        setState(() {
          for (final f in files) {
            if (_selectedMediaList.length < 3) {
              final detectedType = EnhancedMediaCompressor.detectMediaType(
                f.path,
              );
              _selectedMediaList.add(
                CommentMedia(type: detectedType, url: f.path),
              );
            }
          }
        });
      }
    } catch (e, stack) {
      logE('Error picking media', error: e, stackTrace: stack);
      AppSnackbar.error('Failed to pick media');
    }
  }

  Future<void> _submitComment() async {
    final text = _textController.text.trim();
    if (text.isEmpty && _selectedMediaList.isEmpty) return;

    // 1. Spam protection: limit URL count
    final urlMatches = RegExp(
      r'https?://[^\s]+',
      caseSensitive: false,
    ).allMatches(text);
    if (urlMatches.length > 2) {
      AppSnackbar.warning(
        'Too Many Links',
        description:
            'For spam protection, maximum 2 links are allowed per comment.',
      );
      return;
    }

    // 2. Length validation
    if (text.length > 1500) {
      AppSnackbar.warning(
        'Comment Too Long',
        description: 'Comments cannot exceed 1,500 characters.',
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final inputState = context.read<CommentProvider>().getInputState(
        widget.postId,
      );
      final replyState = inputState.replyState;

      if (inputState.isEditing && inputState.editingComment != null) {
        final success = await context.read<CommentProvider>().editComment(
          commentId: inputState.editingComment!.id,
          postId: widget.postId,
          newContent: text,
        );

        if (success && mounted) {
          _textController.clear();
          setState(() {
            _selectedMediaList.clear();
            _showEmojiPicker = false;
          });
          _focusNode.unfocus();
          context.read<CommentProvider>().cancelEditing(widget.postId);
          HapticFeedback.lightImpact();
        }
      } else {
        final comment = await context.read<CommentProvider>().addComment(
          postId: widget.postId,
          content: text,
          parentCommentId: replyState.replyToCommentId,
          media: _effectiveMedia,
          mentions: inputState.detectedMentions,
        );

        if (comment != null && mounted) {
          _textController.clear();
          setState(() {
            _selectedMediaList.clear();
            _showEmojiPicker = false;
          });
          _focusNode.unfocus();

          HapticFeedback.lightImpact();

          try {
            final commentList = context.read<CommentProvider>().getCommentsList(
              widget.postId,
            );
            context.read<PostProvider>().syncPostCommentCount(
              postId: widget.postId,
              commentsCount: commentList.totalCount,
            );
          } catch (_) {}
        }
      }
    } catch (e, stack) {
      logE('Error submitting comment', error: e, stackTrace: stack);
      AppSnackbar.error('Failed to post comment');
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inputState = context.watch<CommentProvider>().getInputState(
      widget.postId,
    );
    final replyState = inputState.replyState;
    final isReplying = replyState.isReplying;
    final isEditing = inputState.isEditing;

    if (replyState.replyToCommentId != _lastReplyId) {
      _lastReplyId = replyState.replyToCommentId;
      if (isReplying) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_focusNode.hasFocus) {
            _focusNode.requestFocus();
          }
        });
      }
    }

    if (inputState.editingComment?.id != _lastEditId) {
      _lastEditId = inputState.editingComment?.id;
      if (isEditing) {
        _textController.text = inputState.editingComment!.content;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_focusNode.hasFocus) {
            _focusNode.requestFocus();
          }
        });
      }
    }

    final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;
    final showPicker = _showEmojiPicker && !keyboardVisible;

    return PopScope(
      canPop: !_showEmojiPicker,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _showEmojiPicker) {
          setState(() {
            _showEmojiPicker = false;
          });
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              offset: const Offset(0, -4),
              blurRadius: 10,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isReplying) _buildReplyBar(context, theme, replyState),
            if (isEditing) _buildEditBar(context, theme),

            _buildMediaPreview(theme),

            Padding(
              padding: EdgeInsets.fromLTRB(
                4,
                8,
                4,
                _mentionSuggestions.isNotEmpty ? 4 : 8,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Attach button
                  IconButton(
                    icon: Icon(
                      Icons.add_photo_alternate_outlined,
                      color: theme.colorScheme.onSurfaceVariant,
                      size: 22,
                    ),
                    onPressed: _pickMedia,
                  ),

                  // Input box
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: _isFocused
                              ? theme.colorScheme.primary.withValues(alpha: 0.5)
                              : theme.colorScheme.outlineVariant.withValues(
                                  alpha: 0.3,
                                ),
                          width: 1,
                        ),
                        boxShadow: _isFocused
                            ? [
                                BoxShadow(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: 0.1,
                                  ),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ]
                            : [],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // Emoji button
                          IconButton(
                            icon: Icon(
                              showPicker
                                  ? Icons.keyboard_rounded
                                  : Icons.emoji_emotions_outlined,
                              color: theme.colorScheme.onSurfaceVariant,
                              size: 22,
                            ),
                            onPressed: _toggleEmojiPicker,
                          ),

                          // Text field
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              focusNode: _focusNode,
                              maxLines: 4,
                              minLines: 1,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                hintText: isReplying
                                    ? replyState.placeholderText
                                    : 'Add a comment...',
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onSubmitted: (_) => _submitComment(),
                            ),
                          ),

                          // Send button
                          AnimatedBuilder(
                            animation: _textController,
                            builder: (context, _) {
                              final hasText =
                                  _textController.text.trim().isNotEmpty ||
                                  _selectedMediaList.isNotEmpty;

                              if (_isSubmitting) {
                                return const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: FuturisticLoadingIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                );
                              }

                              return IconButton(
                                icon: Icon(
                                  Icons.send_rounded,
                                  color: hasText
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.onSurfaceVariant
                                            .withValues(alpha: 0.38),
                                  size: 22,
                                ),
                                onPressed: hasText ? _submitComment : null,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              child: showPicker
                  ? SafeArea(
                      top: false,
                      bottom: true,
                      child: SizedBox(
                        height: 250,
                        child: EmojiPicker(
                          onEmojiSelected: (category, emoji) {
                            _textController.text += emoji.emoji;
                          },
                          config: Config(
                            height: 250,
                            emojiViewConfig: EmojiViewConfig(
                              columns: 7,
                              emojiSizeMax: 32 * (Platform.isIOS ? 1.30 : 1.0),
                              backgroundColor: theme.scaffoldBackgroundColor,
                              loadingIndicator: const SizedBox.shrink(),
                              noRecents: Text(
                                'No recent emojis',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                            categoryViewConfig: CategoryViewConfig(
                              initCategory: Category.SMILEYS,
                              backgroundColor: theme.scaffoldBackgroundColor,
                              indicatorColor: theme.colorScheme.primary,
                              iconColor: theme.colorScheme.onSurfaceVariant,
                              iconColorSelected: theme.colorScheme.primary,
                              backspaceColor: theme.colorScheme.primary,
                            ),
                            skinToneConfig: SkinToneConfig(
                              dialogBackgroundColor:
                                  theme.scaffoldBackgroundColor,
                              indicatorColor:
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                            bottomActionBarConfig: const BottomActionBarConfig(
                              enabled: false,
                            ),
                            checkPlatformCompatibility: true,
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            if (_mentionSuggestions.isNotEmpty)
              _buildMentionSuggestions(context, theme),

            if (!showPicker && !keyboardVisible)
              SizedBox(height: MediaQuery.of(context).padding.bottom),
          ],
        ),
      ),
    );
  }

  Widget _buildEditBar(BuildContext context, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.1),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.edit_outlined, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "Editing comment...",
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () {
              _textController.clear();
              context.read<CommentProvider>().cancelEditing(widget.postId);
            },
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }

  Widget _buildReplyBar(
    BuildContext context,
    ThemeData theme,
    ({bool isReplying, String placeholderText, String? replyToCommentId}) state,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.1),
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.reply_rounded, size: 16, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              "Replying...",
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
                fontWeight: FontWeight.bold,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          GestureDetector(
            onTap: () {
              context.read<CommentProvider>().cancelReply(widget.postId);
              HapticFeedback.lightImpact();
            },
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: const Icon(Icons.close_rounded, size: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMentionSuggestions(BuildContext context, ThemeData theme) {
    return Container(
      height: 60,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _mentionSuggestions.length,
        itemBuilder: (context, index) {
          final username = _mentionSuggestions[index];
          return GestureDetector(
            onTap: () {
              final currentText = _textController.text;
              final lastAtPos = currentText.lastIndexOf('@');
              if (lastAtPos != -1) {
                _textController.text =
                    '${currentText.substring(0, lastAtPos)}@$username ';
                _textController.selection = TextSelection.collapsed(
                  offset: _textController.text.length,
                );
              }
              setState(() => _mentionSuggestions.clear());
            },
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: theme.colorScheme.primaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '@$username',
                    style: theme.textScheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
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

  Widget _buildMediaPreview(ThemeData theme) {
    if (_selectedMediaList.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.attachment_rounded,
                size: 14,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                '${_selectedMediaList.length}/3 media attached',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () => setState(() => _selectedMediaList.clear()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Text(
                    'Clear All',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ..._selectedMediaList.asMap().entries.map((entry) {
                  final index = entry.key;
                  final media = entry.value;
                  return Container(
                    width: 74,
                    height: 74,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.dividerColor.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: media.isVideo
                              ? Container(
                                  color: Colors.black87,
                                  child: const Center(
                                    child: Icon(
                                      Icons.videocam_rounded,
                                      color: Colors.white,
                                      size: 26,
                                    ),
                                  ),
                                )
                              : media.isAudio
                              ? Container(
                                  color: Colors.deepPurple.shade900,
                                  child: const Center(
                                    child: Icon(
                                      Icons.mic_rounded,
                                      color: Colors.white,
                                      size: 26,
                                    ),
                                  ),
                                )
                              : Image.file(
                                  File(media.url),
                                  width: 74,
                                  height: 74,
                                  fit: BoxFit.cover,
                                  errorBuilder: (ctx, err, stack) =>
                                      const Center(
                                        child: Icon(
                                          Icons.broken_image_rounded,
                                          size: 24,
                                        ),
                                      ),
                                ),
                        ),
                        // Type badge
                        Positioned(
                          bottom: 3,
                          left: 3,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              media.isVideo
                                  ? 'VIDEO'
                                  : media.isAudio
                                  ? 'AUDIO'
                                  : media.isGif
                                  ? 'GIF'
                                  : 'IMAGE',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        // Remove button
                        Positioned(
                          top: -6,
                          right: -6,
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedMediaList.removeAt(index);
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.error,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                if (_selectedMediaList.length < 3)
                  GestureDetector(
                    onTap: _pickMedia,
                    child: Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.4,
                          ),
                          style: BorderStyle.solid,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            color: theme.colorScheme.primary,
                            size: 22,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Add',
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension _ThemeTextScheme on ThemeData {
  TextTheme get textScheme => textTheme;
}
