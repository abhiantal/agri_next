import 'dart:async';
import 'package:flutter/material.dart';
import 'package:agri_next/features/social/post/providers/post_provider.dart';
import '../screens/feed_screen.dart';

class FeedController {
  final PostProvider postProvider;
  final ScrollController scrollController = ScrollController();

  FeedController({
    required this.postProvider,
    required String currentUserId,
  });

  FeedType _currentFeedType = FeedType.home;
  Timer? _debounceTimer;
  bool _isLoadingMore = false;

  Future<void> loadInitialPosts() async {
    await postProvider.loadHomeFeed(refresh: true);
  }

  Future<void> refreshFeed() async {
    switch (_currentFeedType) {
      case FeedType.trending:
        await postProvider.loadExploreFeed(refresh: true);
        break;
      default:
        await postProvider.loadHomeFeed(refresh: true);
        break;
    }
  }

  Future<void> loadMorePosts() async {
    if (_isLoadingMore) return;
    if (_debounceTimer?.isActive ?? false) return;

    _debounceTimer = Timer(const Duration(milliseconds: 300), () async {
      _isLoadingMore = true;
      try {
        switch (_currentFeedType) {
          case FeedType.trending:
            if (postProvider.hasMoreExplore &&
                !postProvider.isLoadingExplore) {
              await postProvider.loadExploreFeed();
            }
            break;
          default:
            if (postProvider.hasMoreFeed && !postProvider.isLoadingFeed) {
              await postProvider.loadHomeFeed();
            }
            break;
        }
      } finally {
        _isLoadingMore = false;
      }
    });
  }

  void changeFeedType(FeedType type) {
    if (_currentFeedType == type) return;
    _currentFeedType = type;
    refreshFeed();
  }

  void dispose() {
    _debounceTimer?.cancel();
    scrollController.dispose();
  }
}
