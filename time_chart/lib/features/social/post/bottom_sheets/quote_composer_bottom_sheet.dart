import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../models/post_model.dart';
import '../providers/post_provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Modal bottom sheet for composing and publishing a quote repost.
class QuoteComposerBottomSheet extends StatefulWidget {
  final FeedPost feedPost;
  final String? initialQuote;

  const QuoteComposerBottomSheet({
    super.key,
    required this.feedPost,
    this.initialQuote,
  });

  static Future<void> show({
    required BuildContext context,
    required FeedPost feedPost,
    String? initialQuote,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => QuoteComposerBottomSheet(
        feedPost: feedPost,
        initialQuote: initialQuote,
      ),
    );
  }

  @override
  State<QuoteComposerBottomSheet> createState() =>
      _QuoteComposerBottomSheetState();
}

class _QuoteComposerBottomSheetState extends State<QuoteComposerBottomSheet> {
  late final TextEditingController _controller;
  bool _isPosting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuote ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submitQuote() async {
    final text = _controller.text.trim();
    if (text.isEmpty && widget.initialQuote == null) return;

    setState(() => _isPosting = true);
    HapticFeedback.mediumImpact();

    try {
      final postProvider = context.read<PostProvider>();
      final ok = await postProvider.toggleRepost(
        widget.feedPost.post.id,
        quote: text.isNotEmpty ? text : null,
      );
      if (mounted) {
        if (ok) {
          if (Navigator.canPop(context)) Navigator.pop(context);
          AppSnackbar.success(
            'Quote Repost Published',
            description:
                'Your commentary was published to your Action Timeline.',
          );
        } else {
          AppSnackbar.error(
            'Failed to Quote Repost',
            description: 'Could not publish quote repost. Please try again.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          'Failed to Quote Repost',
          description: 'An unexpected error occurred while posting your quote.',
        );
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final post = widget.feedPost.post;
    final authorName =
        widget.feedPost.displayName ?? widget.feedPost.username ?? 'Creator';
    final handle = widget.feedPost.username != null
        ? '@${widget.feedPost.username}'
        : '';

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Material(
        color: colorScheme.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StandardBottomSheetHeader(
                  title: 'Quote Repost',
                  subtitle: 'Add your commentary to this post',
                  icon: Icons.format_quote_rounded,
                  showDivider: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        onPressed: _isPosting ? null : _submitQuote,
                        style: FilledButton.styleFrom(
                          backgroundColor: colorScheme.primary,
                          foregroundColor: colorScheme.onPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        child: _isPosting
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.onPrimary,
                                ),
                              )
                            : const Text(
                                'Repost',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: Icon(
                          Icons.close,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      // User commentary input
                      TextField(
                        controller: _controller,
                        autofocus: true,
                        maxLines: 4,
                        maxLength: 280,
                        style: theme.textTheme.bodyLarge,
                        decoration: InputDecoration(
                          hintText:
                              'Add your thoughts, insights, or reaction...',
                          hintStyle: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant.withAlpha(
                              (255 * 0.6).toInt(),
                            ),
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Quoted Original Post Preview Card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerHighest.withAlpha(
                            (255 * 0.5).toInt(),
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withAlpha(
                              (255 * 0.6).toInt(),
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Author row
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 12,
                                  backgroundColor: colorScheme.primaryContainer,
                                  child: Text(
                                    authorName.isNotEmpty
                                        ? authorName[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onPrimaryContainer,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    authorName,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (handle.isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      handle,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (post.caption != null &&
                                post.caption!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                post.caption!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurface.withAlpha(
                                    (255 * 0.8).toInt(),
                                  ),
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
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
