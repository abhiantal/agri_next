import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import '../widgets/comment_section.dart';

/// Modal bottom sheet & screen for viewing, adding, and replying to comments.
class CommentsBottomSheet extends StatefulWidget {
  final String targetType; // 'post', 'story', or 'reel'
  final String targetId;
  final String? currentUserId;
  final bool isBottomSheet;

  const CommentsBottomSheet({
    super.key,
    required this.targetType,
    required this.targetId,
    this.currentUserId,
    this.isBottomSheet = true,
  });

  /// Dedicated modal bottom sheet entry point for Comments.
  static Future<void> show({
    required BuildContext context,
    required String targetType,
    required String targetId,
    String? currentUserId,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) {
        return CommentsBottomSheet(
          targetType: targetType,
          targetId: targetId,
          currentUserId: currentUserId,
          isBottomSheet: true,
        );
      },
    );
  }

  @override
  State<CommentsBottomSheet> createState() => _CommentsBottomSheetState();
}

class _CommentsBottomSheetState extends State<CommentsBottomSheet> {
  bool _isPostAuthor = false;

  String get _effectiveUserId =>
      (widget.currentUserId != null && widget.currentUserId!.isNotEmpty)
      ? widget.currentUserId!
      : (Supabase.instance.client.auth.currentUser?.id ?? '');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkIfPostAuthor());
  }

  Future<void> _checkIfPostAuthor() async {
    try {
      final postProvider = context.read<PostProvider>();
      var post = postProvider.getPostById(widget.targetId);
      post ??= await postProvider.fetchPostById(widget.targetId);
      if (post != null && mounted) {
        setState(() {
          _isPostAuthor = post!.userId == _effectiveUserId;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isBottomSheet) {
      return DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, sheetController) {
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: CommentSection(
                postId: widget.targetId,
                currentUserId: _effectiveUserId,
                isPostAuthor: _isPostAuthor,
                onClose: () => Navigator.pop(context),
                sheetController: sheetController,
              ),
            ),
          );
        },
      );
    }

    return CommentSection(
      postId: widget.targetId,
      currentUserId: _effectiveUserId,
      isPostAuthor: _isPostAuthor,
      onClose: () => Navigator.pop(context),
    );
  }
}
