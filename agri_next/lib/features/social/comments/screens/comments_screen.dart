import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:agri_next/features/social/post/providers/post_provider.dart';
import '../widgets/comment_section.dart';

class CommentsScreen extends StatefulWidget {
  final String targetType; // 'post' or 'story' or 'reel'
  final String targetId;
  final String? currentUserId;
  final bool isBottomSheet;

  const CommentsScreen({
    super.key,
    required this.targetType,
    required this.targetId,
    required this.currentUserId,
    this.isBottomSheet = false,
  });

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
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
                top: Radius.circular(20),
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
