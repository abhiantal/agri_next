import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:agri_next/features/social/post/providers/post_provider.dart';
import 'package:agri_next/widgets/app_snackbar.dart';
import 'package:agri_next/widgets/logger.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart' hide AppSnackbar, FuturisticLoadingIndicator, FuturisticLinearLoadingIndicator, ResponsiveContext, logE, logI, logW, logD;
import 'package:agri_next/core/services/media_service_extensions.dart';
import 'package:uuid/uuid.dart';
import '../post/models/post_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:agri_next/widgets/custom_text_field.dart';

enum CreatePostType { media, article, poll, advertisement }

class CreatePostScreen extends StatefulWidget {
  final String currentUserId;
  final PostModel? editPost;
  final VoidCallback? onPostSuccess;

  const CreatePostScreen({
    super.key,
    required this.currentUserId,
    this.editPost,
    this.onPostSuccess,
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
  final TextEditingController _pollQuestionController = TextEditingController();
  CreatePostType _selectedType = CreatePostType.media;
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

  @override
  void initState() {
    super.initState();
    _captionController = TextEditingController();
    _progressController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _initEditMode();
  }

  @override
  void dispose() {
    _captionController.dispose();
    _captionFocusNode.dispose();
    _progressController.dispose();
    _pollQuestionController.dispose();
    _articleBodyController.dispose();
    for (final c in _pollOptionControllers) {
      c.dispose();
    }
    _adAdvertiserController.dispose();
    _adCtaTextController.dispose();
    _adCtaUrlController.dispose();
    super.dispose();
  }

  void _initEditMode() {
    if (widget.editPost != null) {
      _captionController.text = widget.editPost!.caption ?? '';
      _visibility = widget.editPost!.visibility;

      if (widget.editPost!.hasMedia) {
        _selectedMedia = widget.editPost!.media.map((media) {
          return EnhancedMediaFile.fromUrl(
            id: media.id.isNotEmpty ? media.id : const Uuid().v4(),
            url: media.url,
            thumbnailUrl: media.thumbnail,
          );
        }).toList();
      }

      if (widget.editPost!.postType == PostType.advertisement &&
          widget.editPost!.adData != null) {
        _selectedType = CreatePostType.advertisement;
        _selectedBoostPackageId = widget.editPost!.adData!.boostPackageId;
        _boostExpiresAt = widget.editPost!.adData!.expiresAt;
        _adAdvertiserController.text =
            widget.editPost!.adData!.advertiserName ?? '';
        _adCtaTextController.text = widget.editPost!.adData!.ctaText ?? '';
        _adCtaUrlController.text = widget.editPost!.adData!.ctaUrl ?? '';
      } else if (widget.editPost!.postType == PostType.poll &&
          widget.editPost!.pollData != null) {
        _selectedType = CreatePostType.poll;
        _isPoll = true;
        _pollQuestionController.text = widget.editPost!.pollData!.question;
        _pollOptionControllers.clear();
        for (final opt in widget.editPost!.pollData!.options) {
          _pollOptionControllers.add(TextEditingController(text: opt.text));
        }
        while (_pollOptionControllers.length < 2) {
          _pollOptionControllers.add(TextEditingController());
        }
      } else if (widget.editPost!.postType == PostType.article &&
          widget.editPost!.articleData != null) {
        _selectedType = CreatePostType.article;
        _articleBodyController.text = widget.editPost!.articleData!.content;
      }
    }
  }

  Future<void> _handleGallery() async {
    if (_selectedMedia.length >= 10) {
      AppSnackbar.warning('Maximum 10 media items allowed');
      return;
    }

    final pickedFiles = await EnhancedMediaPicker.pickMultipleMedia(
      context,
      config: const MediaPickerConfig(
        bucket: AppMediaBuckets.bucketMedia,
        allowCamera: true,
        allowGallery: true,
        allowImage: true,
        allowVideo: true,
        allowAudio: true,
        allowDocument: true,
        autoCompress: true,
        imageQuality: 70,
      ),
      maxFiles: 10 - _selectedMedia.length,
    );

    if (pickedFiles.isNotEmpty) {
      setState(() {
        for (final x in pickedFiles) {
          _selectedMedia.add(
            EnhancedMediaFile.fromFile(
              file: File(x.path),
              type: _detectAssetType(x.path) == MediaType.video
                  ? MediaFileType.video
                  : MediaFileType.image,
            ),
          );
        }
      });
    }
  }

  MediaType _detectAssetType(String path) {
    final ext = path.split('.').last.toLowerCase();
    if (['mp4', 'mov', 'avi', 'mkv'].contains(ext)) {
      return MediaType.video;
    }
    return MediaType.image;
  }

  void _removeMedia(String mediaId) {
    setState(() {
      _selectedMedia.removeWhere((m) => m.id == mediaId);
    });
  }

  void _showVisibilityPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ...PostVisibility.values.map((visibility) {
                final isSelected = _visibility == visibility;
                return ListTile(
                  leading: Icon(_getVisibilityIcon(visibility)),
                  title: Text(_getVisibilityLabel(visibility)),
                  trailing: isSelected ? const Icon(Icons.check) : null,
                  onTap: () {
                    setState(() => _visibility = visibility);
                    Navigator.pop(context);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _createPost() async {
    final caption = _captionController.text.trim();

    // 2. Post Advertisement boost check
    if (_selectedType == CreatePostType.advertisement &&
        _selectedBoostPackageId == null) {
      _selectedBoostPackageId = 'standard_boost';
      _boostExpiresAt = DateTime.now().add(const Duration(days: 7));
    }

    // Type-specific content validation to prevent creating empty / caption-only posts
    switch (_selectedType) {
      case CreatePostType.media:
        if (_selectedMedia.isEmpty) {
          AppSnackbar.error(
            'Please add at least one image or video to your post',
          );
          return;
        }
        break;

      case CreatePostType.article:
        if (_articleBodyController.text.trim().isEmpty) {
          AppSnackbar.error('Please write content for your article');
          return;
        }
        if (caption.isEmpty) {
          AppSnackbar.error('Please write a title for your article');
          return;
        }
        break;

      case CreatePostType.poll:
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
        break;

      case CreatePostType.advertisement:
        if (_selectedMedia.isEmpty) {
          AppSnackbar.error(
            'Please add an image or video for the advertisement',
          );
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
        break;
    }

    setState(() => _isUploading = true);
    try {
      final newPostId = widget.editPost?.id ?? const Uuid().v4();
      final List<String> mediaUrls = [];

      if (_selectedMedia.isNotEmpty) {
        final localFiles = _selectedMedia
            .where((m) => m.isLocal)
            .map((m) => File(m.url))
            .toList();
        if (localFiles.isNotEmpty) {
          final uploaded = await Future.wait(
            localFiles.map((file) async {
              final path = await UniversalMediaService().uploadSingle(
                file: file,
                bucket: AppMediaBuckets.bucketMedia,
                customPath: '$newPostId/social',
              );
              return path ?? file.path;
            }),
          );
          mediaUrls.addAll(uploaded);
        }
        mediaUrls.addAll(
          _selectedMedia.where((m) => !m.isLocal).map((m) => m.url),
        );
      }
      if (!mounted) return;
      final currentUserId = Supabase.instance.client.auth.currentUser?.id;

      final postProvider = context.read<PostProvider>();
      final mediaItems = mediaUrls
          .map((url) => PostMedia(url: url, type: _getMediaTypeFromUrl(url)))
          .toList();

      PostType finalPostType = _selectedType == CreatePostType.poll
          ? PostType.poll
          : (_selectedType == CreatePostType.advertisement
                ? PostType.advertisement
                : (_selectedType == CreatePostType.article
                      ? PostType.article
                      : (mediaItems.any((m) => m.isVideo)
                            ? PostType.video
                            : (mediaItems.any((m) => m.type == 'audio')
                                  ? PostType.audio
                                  : (mediaItems.isNotEmpty
                                        ? PostType.image
                                        : PostType.text)))));

      final post = widget.editPost != null
          ? (await postProvider.updatePost(
                  postId: widget.editPost!.id,
                  caption: _captionController.text.trim(),
                  visibility: _visibility,
                  media: mediaItems,
                  postType: finalPostType,
                  pollData: _selectedType == CreatePostType.poll
                      ? PollData(
                          question: _pollQuestionController.text.trim(),
                          options: _pollOptionControllers
                              .map(
                                (c) => PollOption(
                                  id: Uuid().v4(),
                                  text: c.text.trim(),
                                  votes: 0,
                                ),
                              )
                              .toList(),
                          endsAt: DateTime.now().add(const Duration(days: 7)),
                        )
                      : null,
                  articleData: _selectedType == CreatePostType.article
                      ? ArticleData(content: _articleBodyController.text.trim())
                      : null,
                  adData: _selectedType == CreatePostType.advertisement
                      ? AdData(
                          id: widget.editPost?.adData?.id ?? Uuid().v4(),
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
                    pollData: _selectedType == CreatePostType.poll
                        ? PollData(
                            question: _pollQuestionController.text.trim(),
                            options: _pollOptionControllers
                                .map(
                                  (c) => PollOption(
                                    id: Uuid().v4(),
                                    text: c.text.trim(),
                                    votes: 0,
                                  ),
                                )
                                .toList(),
                            endsAt: DateTime.now().add(const Duration(days: 7)),
                          )
                        : null,
                    articleData: _selectedType == CreatePostType.article
                        ? ArticleData(
                            content: _articleBodyController.text.trim(),
                          )
                        : null,
                    adData: _selectedType == CreatePostType.advertisement
                        ? AdData(
                            id: Uuid().v4(),
                            title: _captionController.text.trim(),
                            advertiserName: _adAdvertiserController.text.trim(),
                            ctaText: _adCtaTextController.text.trim(),
                            ctaUrl: _adCtaUrlController.text.trim(),
                          )
                        : null,
                  )
                : null)
          : await postProvider.createPost(
              userId: currentUserId ?? '',
              postId: newPostId,
              postType: finalPostType,
              caption: _captionController.text.trim(),
              media: mediaItems,
              visibility: _visibility,
              pollData: _selectedType == CreatePostType.poll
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
                    )
                  : null,
              articleData: _selectedType == CreatePostType.article
                  ? ArticleData(content: _articleBodyController.text.trim())
                  : null,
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
            );

      if (post != null && mounted) {
        AppSnackbar.success(
          widget.editPost != null
              ? 'Post updated successfully!'
              : 'Post created successfully!',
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
      AppSnackbar.error('Failed to create post', description: 'Could not upload or publish post. Please try again.');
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
        lowerUrl.contains('.m4a')) {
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

  String _getVisibilityLabel(PostVisibility v) => v.name.toUpperCase();

  Widget _buildBottomActionBar(ThemeData theme) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          // Select Post Media Button
          Expanded(
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.3),
                ),
              ),
              child: InkWell(
                onTap: _handleGallery,
                borderRadius: BorderRadius.circular(14),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.perm_media, color: Colors.blue, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Select Post Media',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Post Button
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                colors: _isUploading
                    ? [
                        theme.colorScheme.surfaceContainerHighest,
                        theme.colorScheme.surfaceContainerHighest,
                      ]
                    : [theme.colorScheme.primary, theme.colorScheme.secondary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: _isUploading
                  ? []
                  : [
                      BoxShadow(
                        color: theme.colorScheme.primary.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _isUploading ? null : _createPost,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Center(
                    child: _isUploading
                        ? SizedBox(
                            width: 20,
                            height: 20,
                            child: FuturisticLoadingIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Post',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.onPrimary,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.send_rounded,
                                size: 16,
                                color: theme.colorScheme.onPrimary,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuotaChip(ThemeData theme) {
    return const SizedBox.shrink();
  }

  Widget _buildDailyQuotaNotice(ThemeData theme) {
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          elevation: 0,
          systemOverlayStyle: theme.brightness == Brightness.dark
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
          title: const Text(
            'Create Post',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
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
                    CustomTextField.multiline(
                      controller: _captionController,
                      hint: "Write a caption...",
                      showBorder: false,
                    ),
                    // Primary Content Field
                    const SizedBox(height: 16),

                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          _buildVisibilityChip(theme),
                          const SizedBox(width: 8),
                          _buildPostTypeChip(theme),
                          const SizedBox(width: 8),
                          _buildQuotaChip(theme),
                        ],
                      ),
                    ),
                    _buildDailyQuotaNotice(theme),
                    const SizedBox(height: 16),

                    if (_isPoll) _buildPollInput(theme),
                    if (_selectedType == CreatePostType.article)
                      _buildArticleInput(theme),
                    if (_selectedType == CreatePostType.advertisement)
                      _buildAdInput(theme),

                    const SizedBox(height: 20),
                    if (_selectedMedia.isNotEmpty)
                      EnhancedMediaDisplay(
                        mediaFiles: _selectedMedia,
                        onDelete: _removeMedia,
                        config: MediaDisplayConfig(
                          layoutMode: _selectedMedia.length == 1
                              ? MediaLayoutMode.single
                              : MediaLayoutMode.grid,
                          mediaBucket: AppMediaBuckets.bucketMedia,
                          allowDelete: true,
                          showDate: false,
                          gridColumns: 2,
                          borderRadius: 12,
                          spacing: 8,
                          maxHeight: 300,
                        ),
                      ),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ),
            _buildBottomActionBar(theme),
            const SizedBox(height: 10),
          ],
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

  Widget _buildPostTypeChip(ThemeData theme) {
    return GestureDetector(
      onTap: _showPostTypePicker,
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
              _getPostTypeIcon(_selectedType),
              size: 14,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 6),
            Text(
              _getPostTypeLabel(_selectedType).toUpperCase(),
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

  void _showPostTypePicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ...CreatePostType.values.map((type) {
                final isSelected = _selectedType == type;
                return ListTile(
                  leading: Icon(_getPostTypeIcon(type)),
                  title: Text(_getPostTypeLabel(type)),
                  trailing: isSelected ? const Icon(Icons.check) : null,
                  onTap: () async {
                    Navigator.pop(context);
                    if (type == CreatePostType.advertisement) {
                      _selectedBoostPackageId = 'standard_boost';
                      _boostExpiresAt = DateTime.now().add(const Duration(days: 7));
                    }
                    setState(() {
                      _selectedType = type;
                      _isPoll = type == CreatePostType.poll;
                    });
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  IconData _getPostTypeIcon(CreatePostType type) {
    switch (type) {
      case CreatePostType.media:
        return Icons.image_outlined;
      case CreatePostType.article:
        return Icons.article_outlined;
      case CreatePostType.poll:
        return Icons.poll_outlined;
      case CreatePostType.advertisement:
        return Icons.campaign_outlined;
    }
  }

  String _getPostTypeLabel(CreatePostType type) {
    switch (type) {
      case CreatePostType.media:
        return 'Media Post';
      case CreatePostType.article:
        return 'Article';
      case CreatePostType.poll:
        return 'Poll';
      case CreatePostType.advertisement:
        return 'Advertisement';
    }
  }

  Widget _buildPollInput(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Poll Question',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          CustomTextField(
            controller: _pollQuestionController,
            hint: 'Enter question...',
          ),
          const SizedBox(height: 16),
          const Text('Options', style: TextStyle(fontWeight: FontWeight.bold)),
          ..._pollOptionControllers.asMap().entries.map((entry) {
            return Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Row(
                children: [
                  Expanded(
                    child: CustomTextField(
                      controller: entry.value,
                      hint: 'Option ${entry.key + 1}',
                    ),
                  ),
                  if (_pollOptionControllers.length > 2)
                    IconButton(
                      icon: const Icon(
                        Icons.remove_circle_outline,
                        color: Colors.red,
                      ),
                      onPressed: () => setState(
                        () => _pollOptionControllers.removeAt(entry.key),
                      ),
                    ),
                ],
              ),
            );
          }),
          if (_pollOptionControllers.length < 5)
            TextButton.icon(
              onPressed: () => setState(
                () => _pollOptionControllers.add(TextEditingController()),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Add Option'),
            ),
        ],
      ),
    );
  }

  Widget _buildArticleInput(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Article Body',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          CustomTextField.multiline(
            controller: _articleBodyController,
            hint: 'Write your article here...',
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
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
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
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.help_outline_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Higher-quality media drives 2x more engagement.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w500,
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
