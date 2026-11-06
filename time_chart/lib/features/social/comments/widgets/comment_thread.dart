import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/comments/models/comments_model.dart';
import 'package:time_chart/features/social/comments/providers/comment_provider.dart';
import 'comment_tile.dart';

// ============================================================
// COMMENT THREAD WIDGET
// ============================================================

class CommentThreadWidget extends StatelessWidget {
  final CommentModel comment;
  final String currentUserId;
  final bool isPostAuthor;
  final String postId;
  final int index;
  final bool isLast;

  // The depth of the next comment in the flattened list (used for thread lines)
  final int nextDepth;

  // This helps recursively figure out if it's the last item in a deep chain
  final bool hideBottomDivider;

  const CommentThreadWidget({
    super.key,
    required this.comment,
    required this.currentUserId,
    required this.isPostAuthor,
    required this.postId,
    this.index = 0,
    this.isLast = false,
    this.nextDepth = 0,
    this.hideBottomDivider = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isRoot = comment.isRoot;

    const bgColor = Colors.transparent;

    Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isRoot && (comment.hasReplies || comment.replies.isNotEmpty))
          CustomPaint(
            painter: RootAvatarLinePainter(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              strokeWidth: 2.0,
            ),
            child: CommentTile(
              comment: comment,
              currentUserId: currentUserId,
              isPostAuthor: isPostAuthor,
              postId: postId,
              index: index,
              isReply: !isRoot,
            ),
          )
        else
          CommentTile(
            comment: comment,
            currentUserId: currentUserId,
            isPostAuthor: isPostAuthor,
            postId: postId,
            index: index,
            isReply: !isRoot,
          ),
        if (isRoot && (comment.hasReplies || comment.replies.isNotEmpty))
          CommentReplies(
            parentComment: comment,
            currentUserId: currentUserId,
            isPostAuthor: isPostAuthor,
            postId: postId,
          ),
      ],
    );

    // If it's a nested reply, wrap it in the painter
    if (!isRoot) {
      content = IntrinsicHeight(
        child: CustomPaint(
          painter: ThreadLinePainter(
            depth: comment.threadDepth,
            nextDepth: nextDepth,
            hasNext: !isLast,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            strokeWidth: 2.0,
            indentWidth: 56.0, // Where the horizontal line ends
            startX:
                46.0, // Vertical line is perfectly aligned with root avatar center
          ),
          child: Padding(
            padding: const EdgeInsets.only(left: 56.0),
            child: content,
          ),
        ),
      );
    }

    return Container(
      color: bgColor,
      padding: EdgeInsets.only(top: isRoot ? 8 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          content,
          if (isRoot && !hideBottomDivider) ...[
            const SizedBox(height: 8),
            const Divider(height: 1, thickness: 0.5),
          ],
        ],
      ),
    );
  }
}

// ============================================================
// COMMENT REPLIES LIST
// ============================================================

class CommentReplies extends StatefulWidget {
  final CommentModel parentComment;
  final String currentUserId;
  final bool isPostAuthor;
  final String postId;

  const CommentReplies({
    super.key,
    required this.parentComment,
    required this.currentUserId,
    required this.isPostAuthor,
    required this.postId,
  });

  @override
  State<CommentReplies> createState() => _CommentRepliesState();
}

class _CommentRepliesState extends State<CommentReplies>
    with SingleTickerProviderStateMixin {
  late AnimationController _expandController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _expandAnimation = CurvedAnimation(
      parent: _expandController,
      curve: Curves.easeInOut,
    );

    if (widget.parentComment.isExpanded) {
      _expandController.value = 1.0;
      _loadReplies();
    }
  }

  @override
  void didUpdateWidget(CommentReplies oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.parentComment.isExpanded != oldWidget.parentComment.isExpanded) {
      if (widget.parentComment.isExpanded) {
        _expandController.forward();
        _loadReplies();
      } else {
        _expandController.reverse();
      }
    } else if (widget.parentComment.isExpanded &&
        _expandController.value < 1.0) {
      _expandController.value = 1.0;
    }
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  Future<void> _loadReplies() async {
    if (widget.parentComment.isRepliesLoaded) return;

    await context.read<CommentProvider>().loadReplies(
      postId: widget.postId,
      commentId: widget.parentComment.id,
    );
  }

  Future<void> _loadMoreReplies() async {
    await context.read<CommentProvider>().loadMoreReplies(
      postId: widget.postId,
      commentId: widget.parentComment.id,
    );
  }

  @override
  Widget build(BuildContext context) {
    final commentProvider = context.watch<CommentProvider>();
    final allReplies = widget.parentComment.replies;

    // Deduplicate replies by ID and filter based on whether their parent/ancestors are expanded
    final seenReplyIds = <String>{};
    final replies = allReplies.where((reply) {
      return seenReplyIds.add(reply.id) &&
          commentProvider.isAncestorsExpanded(widget.postId, reply);
    }).toList();

    final totalReplies = widget.parentComment.repliesCount;
    final remainingReplies = totalReplies > replies.length
        ? totalReplies - replies.length
        : 0;
    final isLoading = commentProvider.isRepliesLoading(widget.parentComment.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Replies list (animated)
        SizeTransition(
          sizeFactor: _expandAnimation,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              // Reply tiles
              ...replies.asMap().entries.map((entry) {
                final index = entry.key;
                final reply = entry.value;
                final isLast = index == replies.length - 1;
                final nextDepth = isLast ? 0 : replies[index + 1].threadDepth;

                return CommentThreadWidget(
                  key: ValueKey(reply.id),
                  comment: reply,
                  currentUserId: widget.currentUserId,
                  isPostAuthor: widget.isPostAuthor,
                  postId: widget.postId,
                  index: index,
                  isLast: isLast,
                  nextDepth: nextDepth,
                  hideBottomDivider: true,
                );
              }),

              // Loading indicator
              if (isLoading)
                Padding(
                  padding: const EdgeInsets.only(left: 48, top: 8, bottom: 8),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: FuturisticLoadingIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),

              // Load more button
              if (remainingReplies > 0 && !isLoading)
                Padding(
                  padding: const EdgeInsets.only(left: 48, top: 8),
                  child: GestureDetector(
                    onTap: _loadMoreReplies,
                    child: Text(
                      'View $remainingReplies more ${remainingReplies == 1 ? 'reply' : 'replies'}',
                      style: Theme.of(context).textScheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

extension _ThemeTextScheme on ThemeData {
  TextTheme get textScheme => textTheme;
}

// ============================================================
// THREAD LINE PAINTER
// ============================================================

class ThreadLinePainter extends CustomPainter {
  final int depth;
  final int nextDepth;
  final bool hasNext;
  final Color color;
  final double strokeWidth;
  final double indentWidth;
  final double startX;

  ThreadLinePainter({
    required this.depth,
    required this.nextDepth,
    required this.hasNext,
    required this.color,
    this.strokeWidth = 1.5,
    this.indentWidth = 32.0,
    this.startX = 16.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const startY = 0.0;
    const avatarCenterY = 28.0;

    // X-coordinate for the vertical line passing through deep replies.
    final deepLineX = 86.0;

    // Draw the Root line (at X=34) continuing down if there are ANY more replies
    if (hasNext) {
      canvas.drawLine(
        Offset(startX, startY),
        Offset(startX, size.height),
        paint,
      );
    } else if (depth == 1) {
      // If it's the very last reply, Root line only goes down to the hook
      canvas.drawLine(
        Offset(startX, startY),
        Offset(startX, avatarCenterY - 12),
        paint,
      );
    }

    if (depth == 1) {
      // Draw hook from Root line to this depth 1 reply
      final path = Path();
      path.moveTo(startX, avatarCenterY - 12);
      path.quadraticBezierTo(startX, avatarCenterY, startX + 12, avatarCenterY);
      path.lineTo(indentWidth, avatarCenterY);
      canvas.drawPath(path, paint);
    }

    if (depth > 1) {
      // Incoming vertical line from parent to top of this avatar
      canvas.drawLine(
        Offset(deepLineX, startY),
        Offset(deepLineX, avatarCenterY - 18),
        paint,
      );
    }

    if (nextDepth > 1) {
      // Outgoing vertical line from bottom of this avatar to next child
      canvas.drawLine(
        Offset(deepLineX, avatarCenterY + 18),
        Offset(deepLineX, size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ThreadLinePainter oldDelegate) {
    return oldDelegate.depth != depth ||
        oldDelegate.nextDepth != nextDepth ||
        oldDelegate.hasNext != hasNext ||
        oldDelegate.color != color ||
        oldDelegate.indentWidth != indentWidth;
  }
}

class RootAvatarLinePainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  RootAvatarLinePainter({required this.color, this.strokeWidth = 1.5});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Start drawing slightly below the center of the root avatar.
    const startX = 46.0;
    const startY = 28.0 + 18.0 + 4.0;

    canvas.drawLine(Offset(startX, startY), Offset(startX, size.height), paint);
  }

  @override
  bool shouldRepaint(covariant RootAvatarLinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
