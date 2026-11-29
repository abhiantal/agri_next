import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/features/social/reels/widgets/reel_post_card.dart';

class ReelsFeed extends StatefulWidget {
  final String currentUserId;
  final List<FeedPost>? initialReels;
  final int initialIndex;

  const ReelsFeed({
    super.key,
    required this.currentUserId,
    this.initialReels,
    this.initialIndex = 0,
  });

  @override
  State<ReelsFeed> createState() => _ReelsFeedState();
}

class _ReelsFeedState extends State<ReelsFeed> {
  late PageController _pageController;
  List<FeedPost> _reels = [];
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;

    if (widget.initialReels != null) {
      _reels = widget.initialReels!;
      if (_reels.isNotEmpty && _currentIndex >= _reels.length) {
        _currentIndex = _reels.length - 1;
      } else if (_reels.isEmpty) {
        _currentIndex = 0;
      }
    } else {
      _loadReels();
    }
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void didUpdateWidget(covariant ReelsFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialReels != null &&
        widget.initialReels != oldWidget.initialReels) {
      setState(() {
        _reels = widget.initialReels!;
        // Ensure index is still valid
        if (_currentIndex >= _reels.length) {
          _currentIndex = _reels.isEmpty ? 0 : _reels.length - 1;
        }
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _loadReels() async {
    final provider = context.read<PostProvider>();

    if (provider.feedPosts.isEmpty) {
      await provider.loadHomeFeed(refresh: true);
    }

    if (!mounted) return;

    setState(() {
      _reels = provider.feedPosts
          .where(
            (f) =>
                f.post.postType != PostType.story &&
                !f.post.isStory &&
                (f.post.hasMedia ||
                    f.post.postType == PostType.video ||
                    f.post.postType == PostType.image ||
                    f.post.postType == PostType.reel),
          )
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_reels.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.video_library,
              size: 64,
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              'No reels yet',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    return PageView.builder(
      controller: _pageController,
      scrollDirection: Axis.vertical,
      itemCount: _reels.length,
      onPageChanged: (index) {
        setState(() => _currentIndex = index);
      },
      itemBuilder: (context, index) {
        final reel = _reels[index];
        return ReelPostCard(
          post: reel,
          currentUserId: widget.currentUserId,
          onNextReel: index < _reels.length - 1
              ? () {
                  _pageController.nextPage(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                  );
                }
              : null,
          onPreviousReel: index > 0
              ? () {
                  _pageController.previousPage(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                  );
                }
              : null,
        );
      },
    );
  }
}
