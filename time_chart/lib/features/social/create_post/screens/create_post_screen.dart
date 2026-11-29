import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import '../../../../media_utility/universal_media_service.dart';
import '../../../../media_utility/media_picker.dart';
import '../../../../media_utility/media_display.dart';
import 'package:uuid/uuid.dart';
import '../../post/models/post_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../widgets/custom_text_field.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../subscription/models/subscription_models.dart';
import '../../../../subscription/screens/post_advertisement_plan_screen.dart';
import '../../../../media_utility/media_studio/screens/media_studio_screen.dart';
import '../../../../media_utility/enhanced_audio_recorder.dart';
import '../bottom_sheets/post_visibility_bottom_sheet.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme/app_theme.dart';
import '../../stories/models/action_story_model.dart';
import '../../stories/repositories/action_story_repository.dart';
import '../../../chats/widgets/common/user_avatar_cached.dart';

enum CreatePostType { media, article, poll, advertisement }

enum SocialFormatMode { post, story, reel, repost }

class CreatePostScreen extends StatefulWidget {
  final String currentUserId;
  final PostModel? editPost;
  final PostModel? repostPost;
  final VoidCallback? onPostSuccess;
  final SocialFormatMode initialFormatMode;
  final CreatePostType? initialType;

  const CreatePostScreen({
    super.key,
    required this.currentUserId,
    this.editPost,
    this.repostPost,
    this.onPostSuccess,
    this.initialFormatMode = SocialFormatMode.post,
    this.initialType,
  });

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen>
    with SingleTickerProviderStateMixin {
  late TextEditingController _captionController;
  final FocusNode _captionFocusNode = FocusNode();
  List<EnhancedMediaFile> _selectedMedia = [];
  bool _isUploading = false;
  PostVisibility _visibility = PostVisibility.public;
  late AnimationController _progressController;
  bool _isPoll = false;
  bool _isArticle = false;
  final TextEditingController _pollQuestionController = TextEditingController();
  CreatePostType _selectedType = CreatePostType.media;
  SocialFormatMode _formatMode = SocialFormatMode.post;
  final TextEditingController _repostQuoteController = TextEditingController();
  final TextEditingController _articleBodyController = TextEditingController();
  final List<TextEditingController> _pollOptionControllers = [
    TextEditingController(),
    TextEditingController(),
  ];
  final TextEditingController _adAdvertiserController = TextEditingController();
  final TextEditingController _adCtaTextController = TextEditingController();
  final TextEditingController _adCtaUrlController = TextEditingController();
  String? _selectedBoostPackageId;
  DateTime? _boostExpiresAt;
  bool _isRemixMode = false;

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController();
    _progressController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    if (widget.initialType != null) {
      _selectedType = widget.initialType!;
      _isPoll = widget.initialType == CreatePostType.poll;
      _isArticle = widget.initialType == CreatePostType.article;
    }
    if (widget.repostPost != null) {
      _formatMode = SocialFormatMode.repost;
      // Quote commentary starts empty so user can add their own thoughts
      // without duplicating the original post's caption!
      _captionController.text = '';
      _isRemixMode = false;
      // Media is not loaded initially in standard Repost mode to prevent accidental tampering
    } else if (widget.initialFormatMode != SocialFormatMode.post) {
      _formatMode = widget.initialFormatMode;
    }
    _initEditMode();
  }

  void _activateRemixMode() {
    final repost = widget.repostPost;
    if (repost == null) return;
    setState(() {
      _isRemixMode = true;
      _formatMode = SocialFormatMode.post;
      // Pre-fill media files from original post so user can edit/customize them
      if (repost.hasMedia && _selectedMedia.isEmpty) {
        _selectedMedia = repost.media.items.map((media) {
          final MediaFileType fileType;
          if (media.isVideo) {
            fileType = MediaFileType.video;
          } else if (media.isAudio) {
            fileType = MediaFileType.audio;
          } else {
            fileType = MediaFileType.image;
          }
          return EnhancedMediaFile.fromUrl(
            id: media.id.isNotEmpty ? media.id : const Uuid().v4(),
            url: media.url,
            thumbnailUrl: media.thumbnail,
            type: fileType,
          );
        }).toList();
      }

      // Pre-fill article if present
      if (repost.isArticle && repost.articleData != null) {
        _isArticle = true;
        _articleBodyController.text = repost.articleData!.content;
      }
    });
  }

  @override
  void dispose() {
    _captionController.dispose();
    _captionFocusNode.dispose();
    _progressController.dispose();
    _pollQuestionController.dispose();
    _articleBodyController.dispose();
    _repostQuoteController.dispose();
    for (final c in _pollOptionControllers) {
      c.dispose();
    }
    _adAdvertiserController.dispose();
    _adCtaTextController.dispose();
    _adCtaUrlController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CreatePostScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editPost != oldWidget.editPost && widget.editPost != null) {
      _initEditMode();
    }
  }

  void _initEditMode() {
    final edit = widget.editPost;
    if (edit == null) return;

    _captionController.text = edit.caption ?? '';
    _visibility = edit.visibility;

    if (edit.hasMedia) {
      _selectedMedia = edit.media.items.map((media) {
        final MediaFileType fileType;
        if (media.isVideo) {
          fileType = MediaFileType.video;
        } else if (media.isAudio) {
          fileType = MediaFileType.audio;
        } else {
          fileType = MediaFileType.image;
        }
        return EnhancedMediaFile.fromUrl(
          id: media.id.isNotEmpty ? media.id : const Uuid().v4(),
          url: media.url,
          thumbnailUrl: media.thumbnail,
          type: fileType,
        );
      }).toList();
    }

    if (edit.isStory || edit.postType == PostType.story) {
      _formatMode = SocialFormatMode.story;
    } else if (edit.isReel || edit.postType == PostType.reel) {
      _formatMode = SocialFormatMode.reel;
    } else if (edit.repostQuote != null) {
      _formatMode = SocialFormatMode.repost;
      _repostQuoteController.text = edit.repostQuote!;
    } else {
      _formatMode = SocialFormatMode.post;
    }

    if (edit.postType == PostType.advertisement && edit.adData != null) {
      _selectedType = CreatePostType.advertisement;
      _selectedBoostPackageId = edit.adData!.boostPackageId;
      _boostExpiresAt = edit.adData!.expiresAt;
      _adAdvertiserController.text = edit.adData!.advertiserName ?? '';
      _adCtaTextController.text = edit.adData!.ctaText ?? '';
      _adCtaUrlController.text = edit.adData!.ctaUrl ?? '';
    }

    if (edit.pollData != null || edit.postType == PostType.poll) {
      _isPoll = true;
      _selectedType = CreatePostType.poll;
      if (edit.pollData != null) {
        _pollQuestionController.text = edit.pollData!.question;
        for (final ctrl in _pollOptionControllers) {
          ctrl.dispose();
        }
        _pollOptionControllers.clear();
        for (final opt in edit.pollData!.options) {
          _pollOptionControllers.add(TextEditingController(text: opt.text));
        }
      }
      while (_pollOptionControllers.length < 2) {
        _pollOptionControllers.add(TextEditingController());
      }
    }

    if (edit.articleData != null || edit.postType == PostType.article) {
      _isArticle = true;
      _selectedType = CreatePostType.article;
      final content = edit.articleData?.content;
      _articleBodyController.text = (content != null && content.isNotEmpty)
          ? content
          : (edit.caption ?? '');
    }
  }

  Future<void> _handleGallery() async {
    const maxAllowed = 10;
    if (_selectedMedia.length >= maxAllowed) {
      AppSnackbar.warning('Maximum $maxAllowed media items allowed');
      return;
    }

    final isReel = _formatMode == SocialFormatMode.reel;

    final pickedFiles = await EnhancedMediaPicker.pickMultipleMedia(
      context,
      config: MediaPickerConfig(
        bucket: MediaBucket.socialMedia,
        allowCamera: true,
        allowGallery: true,
        allowImage: !isReel,
        allowVideo: true,
        allowAudio: _formatMode == SocialFormatMode.post,
        allowDocument: false,
        autoCompress: true,
        imageQuality: 70,
      ),
      maxFiles: maxAllowed - _selectedMedia.length,
    );

    if (pickedFiles.isNotEmpty && mounted) {
      setState(() {
        for (final x in pickedFiles) {
          final file = File(x.path);
          final detectedType = EnhancedMediaFile.detectMediaType(x.path);
          if (_selectedMedia.length < maxAllowed) {
            _selectedMedia.add(
              EnhancedMediaFile.fromFile(file: file, type: detectedType),
            );
          }
        }
      });
    }
  }

  Future<void> _handleAudioRecord() async {
    final file = await EnhancedAudioRecorder.show(context);

    if (file != null && mounted) {
      setState(() {
        _selectedMedia.add(
          EnhancedMediaFile.fromFile(
            file: File(file.path),
            type: MediaFileType.audio,
          ),
        );
      });
      AppSnackbar.success('Voice recording attached to post');
    }
  }

  void _togglePoll() {
    HapticFeedback.selectionClick();
    setState(() {
      _isPoll = !_isPoll;
      if (_isPoll) {
        while (_pollOptionControllers.length < 2) {
          _pollOptionControllers.add(TextEditingController());
        }
      }
    });
  }

  void _toggleArticle() {
    HapticFeedback.selectionClick();
    setState(() {
      _isArticle = !_isArticle;
    });
  }

  Future<void> _toggleAdvertisement() async {
    HapticFeedback.selectionClick();
    if (_selectedType == CreatePostType.advertisement ||
        _selectedBoostPackageId != null) {
      setState(() {
        _selectedType = CreatePostType.media;
        _selectedBoostPackageId = null;
      });
      AppSnackbar.info(
        title: 'Promotion Removed',
        message: 'Post converted back to standard social post.',
      );
    } else {
      final boostId = await PostAdvertisementBottomSheet.show(
        context,
        targetTitle: _captionController.text.trim().isNotEmpty
            ? _captionController.text.trim()
            : 'Sponsored Advertisement',
      );
      if (boostId != null && mounted) {
        final pkg = BoostPackage.values.firstWhere(
          (b) => b.id == boostId,
          orElse: () => BoostPackage.weeklyBoost7d,
        );
        setState(() {
          _selectedType = CreatePostType.advertisement;
          _selectedBoostPackageId = boostId;
          _boostExpiresAt = DateTime.now().add(pkg.duration);
        });
      }
    }
  }

  Future<void> _openMediaStudio() async {
    HapticFeedback.mediumImpact();
    if (_selectedMedia.isEmpty) {
      AppSnackbar.info(
        title: 'Media Studio',
        message: 'Please add photos or videos first to refine in the studio.',
      );
      return;
    }
    final result = await MediaStudioScreen.open(
      context,
      enhancedFiles: _selectedMedia,
    );
    if (result != null && mounted) {
      setState(() {
        _selectedMedia = result.mediaFiles.take(10).toList();
        if (result.voiceoverFile != null &&
            result.voiceoverFile!.existsSync()) {
          _selectedMedia.add(
            EnhancedMediaFile.fromFile(
              file: result.voiceoverFile!,
              type: MediaFileType.audio,
            ),
          );
        }
      });
      AppSnackbar.success(
        'Studio Updates Applied',
        description: 'Your edited media is ready for post.',
      );
    }
  }

  void _removeMedia(String mediaId) {
    setState(() {
      _selectedMedia.removeWhere((m) => m.id == mediaId);
    });
  }

  Future<void> _showVisibilityPicker() async {
    final result = await PostVisibilityBottomSheet.show(
      context,
      selectedVisibility: _visibility,
    );
    if (result != null && mounted) {
      setState(() => _visibility = result);
    }
  }

  Future<void> _createPost() async {
    // ⭐ SPECIAL BRANCH: If Reposting an existing post (and NOT in remix mode), execute toggleRepost with quote commentary
    if (widget.repostPost != null && !_isRemixMode) {
      setState(() => _isUploading = true);
      try {
        final quoteText = _captionController.text.trim();
        final postProvider = context.read<PostProvider>();
        final success = await postProvider.toggleRepost(
          widget.repostPost!.id,
          quote: quoteText.isNotEmpty ? quoteText : null,
        );

        if (mounted) {
          if (success) {
            AppSnackbar.success('Post reposted successfully to your timeline!');
            if (widget.onPostSuccess != null) {
              widget.onPostSuccess!();
            } else if (Navigator.canPop(context)) {
              Navigator.of(context).pop();
            }
          } else {
            AppSnackbar.error('Failed to repost. Please try again.');
          }
        }
      } finally {
        if (mounted) setState(() => _isUploading = false);
      }
      return;
    }

    // 1. Entitlement check: Daily Social Post quota (for new posts)
    // NOTE: Stories (_formatMode == SocialFormatMode.story) are 24-hour ephemeral updates
    // and are completely exempt from post quotas.
    if (widget.editPost == null && _formatMode != SocialFormatMode.story) {
      final postProvider = context.read<PostProvider>();
      final uid =
          Supabase.instance.client.auth.currentUser?.id ?? widget.currentUserId;
      final postsToday = postProvider.getMyPostsCreatedTodayCount(uid);
      if (!EntitlementGuard.canCreateSocialPost(
        context: context,
        postsCreatedToday: postsToday,
      )) {
        return;
      }
    }

    final caption = _captionController.text.trim();

    // 2. Post Advertisement boost purchase check
    if (_selectedType == CreatePostType.advertisement &&
        _selectedBoostPackageId == null) {
      final boostId = await PostAdvertisementBottomSheet.show(
        context,
        targetTitle: caption.isNotEmpty ? caption : 'Sponsored Advertisement',
      );
      if (boostId == null || !mounted) {
        return; // User cancelled boost package selection / payment
      }
      final pkg = BoostPackage.values.firstWhere(
        (b) => b.id == boostId,
        orElse: () => BoostPackage.weeklyBoost7d,
      );
      _selectedBoostPackageId = boostId;
      _boostExpiresAt = DateTime.now().add(pkg.duration);
    }

    // Automatic & Contextual Validation
    if (_formatMode == SocialFormatMode.story && _selectedMedia.isEmpty) {
      AppSnackbar.error('Please attach an image or video for your story');
      return;
    }
    if (_formatMode == SocialFormatMode.reel) {
      final hasVideo = _selectedMedia.any((m) => m.type == MediaFileType.video);
      if (!hasVideo) {
        AppSnackbar.error('Please attach a vertical video for your reel');
        return;
      }
    }
    if (_isPoll) {
      final question = _pollQuestionController.text.trim();
      final validOptions = _pollOptionControllers
          .map((c) => c.text.trim())
          .where((t) => t.isNotEmpty)
          .toList();
      if (question.isEmpty) {
        AppSnackbar.error('Please add a question to your poll');
        return;
      }
      if (validOptions.length < 2) {
        AppSnackbar.error('Please provide at least 2 options for your poll');
        return;
      }
    }
    if (_isArticle) {
      if (_articleBodyController.text.trim().isEmpty && caption.isEmpty) {
        AppSnackbar.error('Please write content for your article or post');
        return;
      }
    }
    if (_selectedType == CreatePostType.advertisement) {
      if (_selectedMedia.isEmpty) {
        AppSnackbar.error('Please add an image or video for the advertisement');
        return;
      }
      if (_adAdvertiserController.text.trim().isEmpty) {
        AppSnackbar.error('Please enter the advertiser name');
        return;
      }
      if (caption.isEmpty) {
        AppSnackbar.error(
          'Please write a headline/caption for the advertisement',
        );
        return;
      }
    }

    if (_formatMode == SocialFormatMode.post &&
        _selectedMedia.isEmpty &&
        caption.isEmpty &&
        !_isPoll &&
        !_isArticle) {
      AppSnackbar.error('Please write a caption or attach media to post');
      return;
    }

    setState(() => _isUploading = true);
    try {
      final newPostId = widget.editPost?.id ?? const Uuid().v4();
      final List<String> mediaUrls = [];
      final List<MapEntry<File, String>> uploadPairs = [];

      if (_selectedMedia.isNotEmpty) {
        final localFiles = _selectedMedia
            .where((m) => m.isLocal)
            .map((m) => File(m.url))
            .toList();
        if (localFiles.isNotEmpty) {
          final predictions = await Future.wait(
            localFiles.map((file) async {
              final storagePath = await UniversalMediaService()
                  .predictStoragePath(
                    file: file,
                    bucket: MediaBucket.socialMedia,
                    customPath: '$newPostId/social',
                  );
              UniversalMediaService().primeLocalCache(storagePath, file.path);
              return MapEntry(file, storagePath);
            }),
          );
          for (final pair in predictions) {
            uploadPairs.add(pair);
            mediaUrls.add(pair.value);
          }
        }
        mediaUrls.addAll(
          _selectedMedia.where((m) => !m.isLocal).map((m) => m.url),
        );
      }

      if (!mounted) return;
      final currentUserId =
          Supabase.instance.client.auth.currentUser?.id ?? widget.currentUserId;

      // ⭐ SPECIAL BRANCH: If creating a 24-Hour Story, save to action_stories table!
      if (_formatMode == SocialFormatMode.story) {
        final storyRepo = ActionStoryRepository();
        final captionText = _captionController.text.trim();

        if (mediaUrls.isEmpty) {
          AppSnackbar.error('Please attach an image or video for your story');
          return;
        }

        // 🛡️ CRITICAL FIX: Upload media files FIRST before saving story rows to the DB.
        // This eliminates the race condition where users open the story before media finishes uploading,
        // which previously caused 404s and "Failed to load" errors!
        if (uploadPairs.isNotEmpty) {
          try {
            await Future.wait(
              uploadPairs.map(
                (pair) => UniversalMediaService().uploadSingle(
                  file: pair.key,
                  bucket: MediaBucket.socialMedia,
                  exactStoragePath: pair.value,
                ),
              ),
            );
          } catch (uploadErr) {
            logE('Story upload failure: $uploadErr');
            AppSnackbar.error(
              'Failed to upload story media. Please check your internet connection.',
            );
            return;
          }
        }

        for (int i = 0; i < mediaUrls.length; i++) {
          final mediaUrl = mediaUrls[i];
          final isVideo = _getMediaTypeFromUrl(mediaUrl) == 'video';
          final storyItem = ActionStoryItem(
            id: i == 0 ? newPostId : const Uuid().v4(),
            userId: currentUserId,
            type: StoryType.quickMoment,
            mediaUrl: mediaUrl,
            caption: captionText.isNotEmpty ? captionText : null,
            durationSeconds: isVideo ? 15 : 5,
            createdAt: DateTime.now().toUtc(),
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 24)),
          );
          await storyRepo.createStory(storyItem);
        }

        if (mounted) {
          AppSnackbar.success('Story published successfully!');
          if (widget.onPostSuccess != null) {
            widget.onPostSuccess!();
          } else if (Navigator.canPop(context)) {
            Navigator.of(context).pop();
          }
        }
        return;
      }

      final postProvider = context.read<PostProvider>();

      // Upload new media BEFORE publishing/updating the post so viewers never hit 404s
      if (uploadPairs.isNotEmpty) {
        try {
          await Future.wait(
            uploadPairs.map(
              (pair) => UniversalMediaService().uploadSingle(
                file: pair.key,
                bucket: MediaBucket.socialMedia,
                exactStoragePath: pair.value,
              ),
            ),
          );
        } catch (uploadErr) {
          logE('Post media upload failure: $uploadErr');
          if (mounted) {
            AppSnackbar.error(
              'Failed to upload media. Please check your internet connection.',
            );
          }
          return;
        }
      }

      if (!mounted) return;
      final List<PostMedia> mediaItems = mediaUrls.map((url) {
        final matched = _selectedMedia.where((m) => m.url == url).firstOrNull;
        String type;
        if (matched != null) {
          switch (matched.type) {
            case MediaFileType.audio:
              type = 'audio';
              break;
            case MediaFileType.video:
              type = (_formatMode == SocialFormatMode.reel) ? 'reel' : 'video';
              break;
            case MediaFileType.image:
              type = 'image';
              break;
            default:
              type = _getMediaTypeFromUrl(url);
          }
        } else {
          type = _getMediaTypeFromUrl(url);
        }
        return PostMedia(url: url, type: type);
      }).toList();

      // Auto-determine post type matching DB check constraint:
      // ('day_task', 'weekly_task', 'long_goal', 'bucket_model', 'diary_entry',
      //  'advertisement', 'article', 'video', 'image', 'poll', 'audio', 'reel', 'story')
      PostType finalPostType;
      if (_formatMode == SocialFormatMode.story) {
        finalPostType = PostType.story;
      } else if (_selectedType == CreatePostType.advertisement ||
          _selectedBoostPackageId != null) {
        finalPostType = PostType.advertisement;
      } else if (_selectedMedia.isNotEmpty) {
        if (_selectedMedia.any((m) => m.type == MediaFileType.video)) {
          finalPostType = (_formatMode == SocialFormatMode.reel)
              ? PostType.reel
              : PostType.video;
        } else if (_selectedMedia.any((m) => m.type == MediaFileType.audio)) {
          finalPostType = PostType.audio;
        } else {
          finalPostType = PostType.image;
        }
      } else if (_isPoll) {
        finalPostType = PostType.poll;
      } else {
        finalPostType = PostType.article;
      }

      final pollDataPayload = _isPoll
          ? PollData(
              question: _pollQuestionController.text.trim(),
              options: _pollOptionControllers
                  .where((c) => c.text.trim().isNotEmpty)
                  .map(
                    (c) => PollOption(
                      id: const Uuid().v4(),
                      text: c.text.trim(),
                      votes: 0,
                    ),
                  )
                  .toList(),
              endsAt: DateTime.now().add(const Duration(days: 7)),
            )
          : null;

      final articleDataPayload =
          _isArticle && _articleBodyController.text.trim().isNotEmpty
          ? ArticleData(content: _articleBodyController.text.trim())
          : null;

      final post = widget.editPost != null
          ? (await postProvider.updatePost(
                  postId: widget.editPost!.id,
                  caption: _captionController.text.trim(),
                  visibility: _visibility,
                  media: mediaItems,
                  postType: finalPostType,
                  pollData: pollDataPayload,
                  articleData: articleDataPayload,
                  adData: _selectedType == CreatePostType.advertisement
                      ? AdData(
                          id: widget.editPost?.adData?.id ?? const Uuid().v4(),
                          title: _captionController.text.trim(),
                          advertiserName: _adAdvertiserController.text.trim(),
                          ctaText: _adCtaTextController.text.trim(),
                          ctaUrl: _adCtaUrlController.text.trim(),
                          expiresAt: _boostExpiresAt,
                          boostPackageId: _selectedBoostPackageId,
                        )
                      : null,
                )
                ? widget.editPost!.copyWith(
                    caption: _captionController.text.trim(),
                    visibility: _visibility,
                    media: PostMediaList(items: mediaItems),
                    postType: finalPostType,
                    pollData: pollDataPayload,
                    articleData: articleDataPayload,
                    adData: _selectedType == CreatePostType.advertisement
                        ? AdData(
                            id:
                                widget.editPost?.adData?.id ??
                                const Uuid().v4(),
                            title: _captionController.text.trim(),
                            advertiserName: _adAdvertiserController.text.trim(),
                            ctaText: _adCtaTextController.text.trim(),
                            ctaUrl: _adCtaUrlController.text.trim(),
                            expiresAt: _boostExpiresAt,
                            boostPackageId: _selectedBoostPackageId,
                          )
                        : null,
                  )
                : null)
          : await postProvider.createPost(
              userId: currentUserId,
              postId: newPostId,
              postType: finalPostType,
              caption: _captionController.text.trim(),
              media: mediaItems,
              visibility: _visibility,
              pollData: pollDataPayload,
              articleData: articleDataPayload,
              adData: _selectedType == CreatePostType.advertisement
                  ? AdData(
                      id: const Uuid().v4(),
                      title: _captionController.text.trim(),
                      advertiserName: _adAdvertiserController.text.trim(),
                      ctaText: _adCtaTextController.text.trim(),
                      ctaUrl: _adCtaUrlController.text.trim(),
                      expiresAt: _boostExpiresAt,
                      boostPackageId: _selectedBoostPackageId,
                    )
                  : null,
              sourceType: _isRemixMode ? 'remix' : null,
              sourceId: _isRemixMode ? widget.repostPost!.id : null,
              repostedByUsername: _isRemixMode
                  ? (widget.repostPost!.username ??
                        widget.repostPost!.displayName ??
                        'Original Creator')
                  : null,
            );

      if (post != null && mounted) {
        AppSnackbar.success(
          _isRemixMode
              ? 'Remix published successfully with original creator credit!'
              : (widget.editPost != null
                    ? 'Post updated successfully!'
                    : (_formatMode == SocialFormatMode.reel
                          ? 'Reel shared successfully!'
                          : 'Post published successfully!')),
        );
        if (widget.onPostSuccess != null) {
          widget.onPostSuccess!();
        } else {
          if (mounted && Navigator.canPop(context)) {
            Navigator.of(context).pop(post);
          }
        }
      }
    } catch (e, s) {
      logE('Failed to create post', error: e, stackTrace: s);
      AppSnackbar.error(
        'Failed to create post',
        description: 'Could not upload or publish post. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String _getMediaTypeFromUrl(String url) {
    final lowerUrl = url.toLowerCase();
    if (lowerUrl.contains('.mp4') ||
        lowerUrl.contains('.mov') ||
        lowerUrl.contains('.avi')) {
      return 'video';
    }
    if (lowerUrl.contains('.mp3') ||
        lowerUrl.contains('.wav') ||
        lowerUrl.contains('.m4a') ||
        lowerUrl.contains('.aac')) {
      return 'audio';
    }
    return 'image';
  }

  IconData _getVisibilityIcon(PostVisibility v) {
    switch (v) {
      case PostVisibility.public:
        return Icons.public;
      case PostVisibility.followers:
        return Icons.people_outline;
      case PostVisibility.following:
        return Icons.person_add_alt_1_outlined;
      case PostVisibility.private:
        return Icons.lock_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          elevation: 0,
          systemOverlayStyle: isDark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          leading: widget.onPostSuccess == null
              ? IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    }
                  },
                )
              : null,
          title: Text(
            _isRemixMode
                ? 'Remix Post'
                : (widget.repostPost != null
                      ? 'Repost'
                      : (widget.editPost != null
                            ? 'Edit Post'
                            : (_formatMode == SocialFormatMode.story
                                  ? 'New Story'
                                  : 'New Post'))),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
          ),
        ),
        body: Column(
          children: [
            if (_isUploading)
              FuturisticLinearLoadingIndicator(
                backgroundColor: theme.primaryColor.withValues(alpha: 0.1),
              ),

            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),

                    // Caption / Commentary Input
                    CustomTextField.multiline(
                      controller: _captionController,
                      hint: _isRemixMode
                          ? 'Add your thoughts or caption to this remix...'
                          : (_formatMode == SocialFormatMode.repost
                                ? 'Add your thoughts or quote... (optional)'
                                : (_formatMode == SocialFormatMode.story
                                      ? 'Write a story caption...'
                                      : 'Write a caption...')),
                      showBorder: false,
                    ),

                    // Embedded Original Post Data Preview when Reposting
                    if (widget.repostPost != null)
                      _buildRepostPostPreview(
                        widget.repostPost!,
                        theme,
                        isDark,
                      ),

                    const SizedBox(height: 12),

                    // Controls Row (Visibility, Daily Quota)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          _buildVisibilityChip(theme),
                          const SizedBox(width: 8),
                          _buildQuotaChip(theme),
                        ],
                      ),
                    ),
                    _buildDailyQuotaNotice(theme),

                    const SizedBox(height: 16),

                    if (_isPoll) _buildPollInput(theme),
                    if (_isArticle) _buildArticleInput(theme),
                    if (_selectedType == CreatePostType.advertisement)
                      _buildAdInput(theme),

                    const SizedBox(height: 16),

                    // Media Display & Studio Action
                    if (_selectedMedia.isNotEmpty) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'ATTACHED MEDIA (${_selectedMedia.length}/10)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _openMediaStudio,
                            icon: const Icon(
                              Icons.auto_awesome,
                              size: 14,
                              color: Color(0xFF00F2FE),
                            ),
                            label: const Text(
                              'Open Studio',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF00F2FE),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      EnhancedMediaDisplay(
                        mediaFiles: _selectedMedia,
                        onDelete: _removeMedia,
                        config: MediaDisplayConfig(
                          layoutMode: _selectedMedia.length == 1
                              ? MediaLayoutMode.single
                              : MediaLayoutMode.grid,
                          mediaBucket: MediaBucket.socialMedia,
                          allowDelete: true,
                          showDate: false,
                          gridColumns: 2,
                          borderRadius: 12,
                          spacing: 8,
                          maxHeight: 300,
                        ),
                      ),
                    ],
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),

            _buildBottomActionBar(theme, isDark),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  Widget _buildRepostPostPreview(
    PostModel originalPost,
    ThemeData theme,
    bool isDark,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF10B981).withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF059669), Color(0xFF10B981)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.repeat_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'REPOST WITH WATERMARK',
                      style: GoogleFonts.poppins(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                'Original Creator Attribution',
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF10B981),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              UserAvatarCached(
                imageUrl: originalPost.profileUrl,
                name: originalPost.displayName ?? originalPost.username ?? 'U',
                size: 34,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            originalPost.displayName ??
                                originalPost.username ??
                                'Original Creator',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (originalPost.isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 14,
                            color: Color(0xFF38BDF8),
                          ),
                        ],
                      ],
                    ),
                    if (originalPost.username != null)
                      Text(
                        '@${originalPost.username}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isDark ? Colors.white60 : Colors.black54,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (originalPost.caption?.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Text(
              originalPost.caption!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                fontSize: 12,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (originalPost.hasMedia) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  Icons.photo_library_outlined,
                  size: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  '${originalPost.media.items.length} original attached media files',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
          if (!_isRemixMode) ...[
            const SizedBox(height: 12),
            InkWell(
              onTap: _activateRemixMode,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 15,
                      color: Color(0xFF6366F1),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Remix & Customize Media (Create Your Version)',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF6366F1),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 14,
                    color: Color(0xFF10B981),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Remix Mode Active: You can now modify media below. Original creator will receive watermark attribution.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 10.5,
                        color: const Color(0xFF10B981),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBottomActionBar(ThemeData theme, bool isDark) {
    final hasAudio = _selectedMedia.any((m) => m.type == MediaFileType.audio);
    final hasMedia = _selectedMedia.isNotEmpty;
    final isAd =
        _selectedType == CreatePostType.advertisement ||
        _selectedBoostPackageId != null;

    return SafeArea(
      top: false,
      bottom: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          border: Border(
            top: BorderSide(color: isDark ? Colors.white10 : Colors.black12),
          ),
        ),
        child: Row(
          children: [
            if (widget.repostPost != null && !_isRemixMode) ...[
              InkWell(
                onTap: _activateRemixMode,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6366F1).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 14,
                        color: Color(0xFF6366F1),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Remix Media',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF6366F1),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              // Quick Attachment Toolbar
              _buildToolbarIcon(
                icon: Icons.photo_library_outlined,
                activeIcon: Icons.photo_library_rounded,
                tooltip: 'Add Photos / Videos',
                color: AppTheme.cyanAccent,
                isActive: hasMedia,
                onPressed: _handleGallery,
              ),
              const SizedBox(width: 4),
              _buildToolbarIcon(
                icon: Icons.mic_none_rounded,
                activeIcon: Icons.mic_rounded,
                tooltip: 'Record Voice Note',
                color: AppTheme.brandPrimary,
                isActive: hasAudio,
                onPressed: _handleAudioRecord,
              ),
              const SizedBox(width: 4),
              _buildToolbarIcon(
                icon: Icons.poll_outlined,
                activeIcon: Icons.poll_rounded,
                tooltip: 'Interactive Poll',
                color: AppTheme.emeraldAccent,
                isActive: _isPoll,
                onPressed: _togglePoll,
              ),
              const SizedBox(width: 4),
              _buildToolbarIcon(
                icon: Icons.article_outlined,
                activeIcon: Icons.article_rounded,
                tooltip: 'Long-Form Article',
                color: AppTheme.brandSecondary,
                isActive: _isArticle,
                onPressed: _toggleArticle,
              ),
              const SizedBox(width: 4),
              _buildToolbarIcon(
                icon: Icons.campaign_outlined,
                activeIcon: Icons.campaign_rounded,
                tooltip: 'Boost / Promote',
                color: AppTheme.goldAccent,
                isActive: isAd,
                onPressed: _toggleAdvertisement,
              ),
            ],

            const Spacer(),

            // Post / Share Button with AppTheme.heroGradient
            Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: AppTheme.heroGradient,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.brandPrimary.withValues(alpha: 0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: _isUploading ? null : _createPost,
                  child: Center(
                    child: _isUploading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: FuturisticLoadingIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _isRemixMode
                                    ? 'Post Remix'
                                    : (widget.repostPost != null
                                          ? 'Repost'
                                          : (widget.editPost != null
                                                ? 'Update Post'
                                                : (_formatMode ==
                                                          SocialFormatMode.story
                                                      ? 'Share Story'
                                                      : 'Post'))),
                                style: GoogleFonts.poppins(
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ],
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

  Widget _buildToolbarIcon({
    required IconData icon,
    required IconData activeIcon,
    required String tooltip,
    required Color color,
    required bool isActive,
    required VoidCallback onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: isActive
                ? color.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isActive
                  ? color.withValues(alpha: 0.5)
                  : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Icon(
            isActive ? activeIcon : icon,
            size: 21,
            color: isActive ? color : color.withValues(alpha: 0.6),
          ),
        ),
      ),
    );
  }

  Widget _buildVisibilityChip(ThemeData theme) {
    return GestureDetector(
      onTap: _showVisibilityPicker,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _getVisibilityIcon(_visibility),
              size: 14,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 6),
            Text(
              _visibility.name.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              size: 16,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuotaChip(ThemeData theme) {
    if (widget.editPost != null || _formatMode == SocialFormatMode.story) {
      return const SizedBox.shrink();
    }
    final uid =
        Supabase.instance.client.auth.currentUser?.id ?? widget.currentUserId;
    final postsToday = context
        .watch<PostProvider>()
        .getMyPostsCreatedTodayCount(uid);
    final ent = EntitlementGuard.getEntitlements(context);
    final maxPosts = ent.maxPostsPerDay;
    final isUnlimited = maxPosts >= 999;
    final remaining = (maxPosts - postsToday).clamp(0, maxPosts);
    final isLimitReached = !isUnlimited && remaining <= 0;

    return GestureDetector(
      onTap: () {
        if (isLimitReached) {
          EntitlementGuard.canCreateSocialPost(
            context: context,
            postsCreatedToday: postsToday,
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isLimitReached
              ? Colors.red.withValues(alpha: 0.12)
              : theme.colorScheme.primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isLimitReached
                ? Colors.red.withValues(alpha: 0.35)
                : theme.colorScheme.primary.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isLimitReached
                  ? Icons.lock_outline_rounded
                  : (isUnlimited
                        ? Icons.all_inclusive_rounded
                        : Icons.bolt_rounded),
              size: 14,
              color: isLimitReached
                  ? Colors.redAccent
                  : theme.colorScheme.primary,
            ),
            const SizedBox(width: 5),
            Text(
              isUnlimited ? 'UNLIMITED' : '$remaining / $maxPosts LEFT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isLimitReached
                    ? Colors.redAccent
                    : theme.colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyQuotaNotice(ThemeData theme) {
    if (widget.editPost != null || _formatMode == SocialFormatMode.story) {
      return const SizedBox.shrink();
    }
    final uid =
        Supabase.instance.client.auth.currentUser?.id ?? widget.currentUserId;
    final postsToday = context
        .watch<PostProvider>()
        .getMyPostsCreatedTodayCount(uid);
    final ent = EntitlementGuard.getEntitlements(context);
    final maxPosts = ent.maxPostsPerDay;
    if (maxPosts >= 999 || postsToday < maxPosts) {
      return const SizedBox.shrink();
    }

    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E1B4B), const Color(0xFF0F172A)]
              : [const Color(0xFFEEF2FF), Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.4),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  size: 20,
                  color: Color(0xFF818CF8),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Daily Social Post Limit Reached',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF818CF8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'You have reached the daily limit of $maxPosts posts. Upgrade to unlock more creation slots.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPollInput(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const emeraldColor = AppTheme.emeraldAccent;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: emeraldColor.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: emeraldColor.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: emeraldColor.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(17),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: emeraldColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.poll_rounded,
                    color: emeraldColor,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Interactive Poll',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: emeraldColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'VOTING',
                              style: GoogleFonts.poppins(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: emeraldColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Community voting attached to this post',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove Poll',
                  icon: Icon(
                    Icons.close_rounded,
                    color: colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _isPoll = false);
                  },
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'POLL QUESTION',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _pollQuestionController,
                  hint: 'Ask something interesting...',
                  prefixIcon: Icons.help_outline_rounded,
                  fillColor: isDark ? const Color(0xFF1E1E28) : Colors.white,
                  borderColor: theme.colorScheme.outlineVariant,
                  focusedBorderColor: emeraldColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'OPTIONS (${_pollOptionControllers.length}/5)',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      'Min 2 required',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ..._pollOptionControllers.asMap().entries.map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: emeraldColor.withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${entry.key + 1}',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: emeraldColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: CustomTextField(
                            controller: entry.value,
                            hint: 'Option ${entry.key + 1}',
                            fillColor: isDark
                                ? const Color(0xFF1E1E28)
                                : Colors.white,
                            borderColor: theme.colorScheme.outlineVariant,
                            focusedBorderColor: emeraldColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        if (_pollOptionControllers.length > 2)
                          IconButton(
                            icon: const Icon(
                              Icons.remove_circle_outline_rounded,
                              color: Colors.redAccent,
                              size: 20,
                            ),
                            tooltip: 'Remove option',
                            onPressed: () {
                              final ctrl = _pollOptionControllers[entry.key];
                              setState(
                                () =>
                                    _pollOptionControllers.removeAt(entry.key),
                              );
                              ctrl.dispose();
                            },
                          ),
                      ],
                    ),
                  );
                }),
                if (_pollOptionControllers.length < 5)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: InkWell(
                      onTap: () => setState(
                        () =>
                            _pollOptionControllers.add(TextEditingController()),
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 14,
                        ),
                        decoration: BoxDecoration(
                          color: emeraldColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: emeraldColor.withValues(alpha: 0.3),
                            style: BorderStyle.solid,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.add_rounded,
                              size: 18,
                              color: emeraldColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Add Another Option',
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: emeraldColor,
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildArticleInput(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const indigoColor = AppTheme.brandPrimary;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: indigoColor.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: indigoColor.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: indigoColor.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(17),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: indigoColor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.article_rounded,
                    color: indigoColor,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Article Body',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: indigoColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'LONG-FORM',
                              style: GoogleFonts.poppins(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: indigoColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Rich editorial writeup & markdown supported',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove Article',
                  icon: Icon(
                    Icons.close_rounded,
                    color: colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _isArticle = false);
                  },
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomTextField(
                  controller: _articleBodyController,
                  hint:
                      'Write your story, tutorial, guide, or thoughts here...',
                  maxLines: 8,
                  keyboardType: TextInputType.multiline,
                  fillColor: isDark ? const Color(0xFF1E1E28) : Colors.white,
                  borderColor: theme.colorScheme.outlineVariant,
                  focusedBorderColor: indigoColor,
                  borderRadius: BorderRadius.circular(12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdInput(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            theme.colorScheme.primary.withValues(alpha: 0.05),
            theme.colorScheme.secondary.withValues(alpha: 0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.2),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.campaign_rounded,
                color: theme.colorScheme.primary,
                size: 28,
              ),
              const SizedBox(width: 12),
              Text(
                'Campaign Details',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildPremiumTextField(
            controller: _adAdvertiserController,
            label: 'Brand / Advertiser Name',
            hint: 'e.g. Nike, Apple, Your Business...',
            icon: Icons.business_rounded,
            theme: theme,
          ),
          const SizedBox(height: 16),
          _buildPremiumTextField(
            controller: _adCtaTextController,
            label: 'Call to Action Button',
            hint: 'e.g. Shop Now, Join Today...',
            icon: Icons.touch_app_rounded,
            theme: theme,
          ),
          const SizedBox(height: 16),
          _buildPremiumTextField(
            controller: _adCtaUrlController,
            label: 'Destination Web Address',
            hint: 'https://example.com/promo',
            icon: Icons.link_rounded,
            theme: theme,
            keyboardType: TextInputType.url,
          ),
        ],
      ),
    );
  }

  Widget _buildPremiumTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    required ThemeData theme,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        CustomTextField(
          controller: controller,
          hint: hint,
          prefixIcon: icon,
          keyboardType: keyboardType,
        ),
      ],
    );
  }
}
