import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart' hide Feedback;
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/features/social/post/models/post_model.dart';

import 'package:time_chart/features/social/post/providers/post_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../bottom_sheets/post_visibility_bottom_sheet.dart';
import '../../../../widgets/custom_text_field.dart';

import '../../../personal/bucket_model/models/bucket_model.dart';
import '../../../personal/task_model/day_tasks/models/day_task_model.dart';
import '../../../personal/task_model/week_task/models/week_task_model.dart';
import '../../../personal/task_model/long_goal/models/long_goal_model.dart';
import '../../../personal/diary_model/models/diary_entry_model.dart';
import 'package:time_chart/ai_services/features/social/caption_ai_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../media_utility/media_studio/screens/media_studio_screen.dart';

class PostBGDWScreen extends StatefulWidget {
  final String currentUserId;
  final dynamic item;
  final String postType;
  final PostModel? editPost;

  const PostBGDWScreen({
    super.key,
    required this.currentUserId,
    required this.item,
    required this.postType,
    this.editPost,
  });

  @override
  State<PostBGDWScreen> createState() => _PostBGDWScreenState();
}

class _PostBGDWScreenState extends State<PostBGDWScreen> {
  final TextEditingController _captionController = TextEditingController();
  bool _isUploading = false;
  PostVisibility _visibility = PostVisibility.public;
  bool _includeCalendar = false;
  bool _includeGallery = false;

  // Media selection state
  List<String> _availableMedia = [];
  List<EnhancedMediaFile> _selectedMedia = [];
  bool _isGeneratingCaption = false;

  @override
  void initState() {
    super.initState();
    _extractAvailableMedia();

    _initEditMode();
  }

  @override
  void didUpdateWidget(PostBGDWScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.editPost != oldWidget.editPost && widget.editPost != null) {
      _initEditMode();
    }
  }

  void _initEditMode() {
    if (widget.editPost != null) {
      _captionController.text = widget.editPost!.caption ?? '';
      _visibility = widget.editPost!.visibility;
      _includeCalendar = widget.editPost!.includeCalendar;
      _includeGallery = widget.editPost!.includeGallery;
      if (widget.editPost!.hasMedia) {
        _selectedMedia = widget.editPost!.media.items.map((media) {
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
        // Inject the post's existing media into the available media grid
        for (var media in widget.editPost!.media.items) {
          if (!_availableMedia.contains(media.url)) {
            _availableMedia.add(media.url);
          }
        }
      }
    } else {
      // Automatically generate a high-impact AI caption & tags for this task
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _generateAICaption(isInitial: true);
      });
    }
  }

  Future<void> _generateAICaption({bool isInitial = false}) async {
    if (_isGeneratingCaption) return;
    setState(() => _isGeneratingCaption = true);

    try {
      final caption = await CaptionAIService().generatePostCaption(
        userId: widget.currentUserId,
        postType: widget.postType,
        item: widget.item,
      );

      if (caption != null && caption.trim().isNotEmpty && mounted) {
        setState(() {
          _captionController.text = caption.trim();
        });
        if (!isInitial) {
          AppSnackbar.success('AI caption & tags generated!');
        }
      }
    } catch (e) {
      logW('Caption generation warning: $e');
    } finally {
      if (mounted) {
        setState(() => _isGeneratingCaption = false);
      }
    }
  }

  void _extractAllMediaUrls(dynamic jsonObject) {
    if (jsonObject == null) return;

    // Handle nested json strings (like DayTaskModel.toJson() does for feedback)
    if (jsonObject is String) {
      try {
        final decoded = jsonDecode(jsonObject);
        if (decoded is Map || decoded is List) {
          _extractAllMediaUrls(decoded);
          return;
        }
      } catch (_) {}
    }

    if (jsonObject is Map) {
      jsonObject.forEach((key, value) {
        if ((key == 'media_url' ||
                key == 'media_urls' ||
                key == 'attachments') &&
            value != null) {
          if (value is String && value.isNotEmpty) {
            if (value.startsWith('[')) {
              try {
                final decoded = jsonDecode(value);
                if (decoded is List) {
                  for (final item in decoded) {
                    if (item is String && item.isNotEmpty) {
                      _availableMedia.add(item);
                    } else if (item is Map &&
                        item['url'] != null &&
                        item['url'].toString().isNotEmpty) {
                      _availableMedia.add(item['url'].toString());
                    }
                  }
                }
              } catch (_) {
                _availableMedia.add(value);
              }
            } else {
              _availableMedia.add(value);
            }
          } else if (value is List) {
            for (final item in value) {
              if (item is String && item.isNotEmpty) {
                _availableMedia.add(item);
              } else if (item is Map &&
                  item['url'] != null &&
                  item['url'].toString().isNotEmpty) {
                _availableMedia.add(item['url'].toString());
              }
            }
          }
        } else {
          _extractAllMediaUrls(value);
        }
      });
    } else if (jsonObject is List) {
      for (final item in jsonObject) {
        _extractAllMediaUrls(item);
      }
    }
  }

  void _extractAvailableMedia() {
    try {
      if (widget.item != null) {
        dynamic json;
        if (widget.item is Map) {
          json = widget.item;
        } else {
          try {
            json = (widget.item as dynamic).toJson();
          } catch (_) {}
        }
        if (json != null) {
          _extractAllMediaUrls(json);
        }
      }
    } catch (_) {}

    _availableMedia = _availableMedia
        .where((url) => url.isNotEmpty)
        .toSet()
        .toList(); // Remove duplicates and empty
    if (_availableMedia.isNotEmpty &&
        _selectedMedia.isEmpty &&
        widget.editPost == null) {
      _selectedMedia.add(
        EnhancedMediaFile.fromUrl(
          id: _availableMedia.first,
          url: _availableMedia.first,
        ),
      );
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
        bucket: MediaBucket.socialMedia,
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
              type: _detectAssetType(x.path),
            ),
          );
        }
      });
    }
  }

  MediaFileType _detectAssetType(String path) {
    final ext = path.split('.').last.toLowerCase();
    if (['mp4', 'mov', 'avi', 'mkv'].contains(ext)) {
      return MediaFileType.video;
    }
    return MediaFileType.image;
  }

  void _removeMedia(String mediaId) {
    setState(() {
      _selectedMedia.removeWhere((m) => m.id == mediaId);
    });
  }

  Future<void> _openMediaStudio() async {
    HapticFeedback.mediumImpact();
    if (_selectedMedia.isEmpty) {
      AppSnackbar.info(
        title: 'Media Studio',
        message:
            'Please select or add photos/videos first to refine in the studio.',
      );
      return;
    }
    final result = await MediaStudioScreen.open(
      context,
      enhancedFiles: _selectedMedia,
    );
    if (result != null && mounted) {
      setState(() {
        _selectedMedia = result.mediaFiles;
      });
      AppSnackbar.success(
        'Studio Updates Applied',
        description: 'Your edited media is ready for post.',
      );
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

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _handlePost() async {
    if (_captionController.text.isEmpty) {
      AppSnackbar.warning('Please enter a caption');
      return;
    }

    if (widget.editPost == null) {
      final uid =
          Supabase.instance.client.auth.currentUser?.id ?? widget.currentUserId;
      final postsToday = context
          .read<PostProvider>()
          .getMyPostsCreatedTodayCount(uid);
      if (!EntitlementGuard.canCreateSocialPost(
        context: context,
        postsCreatedToday: postsToday,
      )) {
        return;
      }
    }

    setState(() => _isUploading = true);

    try {
      final postProvider = context.read<PostProvider>();

      String sourceId = '';
      if (widget.postType == 'bucket_model' && widget.item is BucketModel) {
        final bucket = widget.item as BucketModel;
        sourceId = bucket.id;
      } else if (widget.postType == 'day_task' && widget.item is DayTaskModel) {
        final task = widget.item as DayTaskModel;
        sourceId = task.id;
      } else if (widget.postType == 'weekly_task' &&
          widget.item is WeekTaskModel) {
        final task = widget.item as WeekTaskModel;
        sourceId = task.id ?? '';
      } else if (widget.postType == 'long_goal' &&
          widget.item is LongGoalModel) {
        final goal = widget.item as LongGoalModel;
        sourceId = goal.id ?? '';
      } else if (widget.postType == 'diary_entry' &&
          widget.item is DiaryEntryModel) {
        final diary = widget.item as DiaryEntryModel;
        sourceId = diary.id;
      } else if (widget.item is Map) {
        sourceId = widget.item['id']?.toString() ?? '';
      } else {
        try {
          sourceId =
              (widget.item as dynamic).id?.toString() ?? widget.item.toString();
        } catch (_) {
          sourceId = widget.item.toString();
        }
      }

      List<PostMedia> postMediaList = [];
      final newPostId = widget.editPost?.id ?? const Uuid().v4();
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
            postMediaList.add(
              PostMedia(
                id: const Uuid().v4(),
                url: pair.value,
                type: _getMediaTypeFromUrl(pair.value),
              ),
            );
          }
        }

        for (final m in _selectedMedia.where((m) => !m.isLocal)) {
          postMediaList.add(
            PostMedia(
              id: m.id.isNotEmpty ? m.id : const Uuid().v4(),
              url: m.url,
              type: _getMediaTypeFromUrl(m.url),
            ),
          );
        }
      }

      PostType? parsedType;
      try {
        parsedType = PostType.values.firstWhere(
          (e) => e.name.toLowerCase() == widget.postType.toLowerCase(),
        );
      } catch (_) {}

      final post = widget.editPost != null
          ? (await postProvider.updatePost(
                  postId: widget.editPost!.id,
                  caption: _captionController.text,
                  media: postMediaList,
                  postType: parsedType,
                  includeCalendar: _includeCalendar,
                  includeGallery: _includeGallery,
                )
                ? widget.editPost!.copyWith(
                    caption: _captionController.text,
                    media: PostMediaList(items: postMediaList),
                    postType: parsedType,
                    includeCalendar: _includeCalendar,
                    includeGallery: _includeGallery,
                  )
                : null)
          : await postProvider.createPostFromSource(
              postType: widget.postType,
              sourceId: sourceId,
              caption: _captionController.text,
              visibility: _visibility.name,
              includeCalendar: _includeCalendar,
              includeGallery: _includeGallery,
              media: postMediaList,
            );

      if (post != null && mounted) {
        if (uploadPairs.isNotEmpty) {
          for (final pair in uploadPairs) {
            unawaited(
              UniversalMediaService().uploadSingle(
                file: pair.key,
                bucket: MediaBucket.socialMedia,
                exactStoragePath: pair.value,
              ),
            );
          }
        }
        AppSnackbar.success('Post created successfully!');
        context.pop(post);
      } else if (mounted) {
        AppSnackbar.error('Failed to create post');
      }
    } catch (e, stack) {
      logE('Post creation error: $e\n$stack', error: e, stackTrace: stack);
      if (mounted) {
        AppSnackbar.error(
          'Failed to create post',
          description: 'Could not upload or publish post. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('Create Post')),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.auto_awesome,
                              size: 15,
                              color: Colors.amber.shade700,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Post Caption & Tags',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                        InkWell(
                          onTap: _isGeneratingCaption
                              ? null
                              : () => _generateAICaption(),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.1,
                              ),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.3,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_isGeneratingCaption) ...[
                                  const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: FuturisticLoadingIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Writing...',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ] else ...[
                                  const Icon(
                                    Icons.refresh_rounded,
                                    size: 14,
                                    color: Colors.blue,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'AI Regenerate',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    CustomTextField.multiline(
                      controller: _captionController,
                      hint: _isGeneratingCaption
                          ? 'Nova AI is generating your post caption...'
                          : 'Write a caption...',
                      maxLines: 5,
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildVisibilityChip(theme),
                          const SizedBox(width: 8),
                          _buildQuotaChip(theme),
                        ],
                      ),
                    ),
                    _buildDailyQuotaNotice(theme),
                    if (widget.postType == 'bucket_model' ||
                        widget.postType == 'weekly_task' ||
                        widget.postType == 'long_goal') ...[
                      const SizedBox(height: 16),
                      _buildAttachmentOptionsCard(theme),
                    ],
                    if (_selectedMedia.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'ATTACHED MEDIA (${_selectedMedia.length})',
                            style: theme.textTheme.labelMedium?.copyWith(
                              letterSpacing: 1.1,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _openMediaStudio,
                            icon: const Icon(Icons.auto_awesome, size: 16),
                            label: const Text('Open Studio'),
                            style: TextButton.styleFrom(
                              foregroundColor: theme.colorScheme.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              backgroundColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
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
                    if (_availableMedia.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _buildAvailableMediaGrid(),
                    ],
                    const SizedBox(height: 20),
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

  Widget _buildAttachmentOptionsCard(ThemeData theme) {
    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Icon(
                  Icons.attachment_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Post Attachment (Select at most 1)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 12),
          // 1. Calendar Switch
          SwitchListTile(
            dense: true,
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _includeCalendar
                    ? theme.colorScheme.secondary.withValues(alpha: 0.15)
                    : theme.colorScheme.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.calendar_month_rounded,
                color: _includeCalendar
                    ? theme.colorScheme.secondary
                    : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                size: 20,
              ),
            ),
            title: const Text(
              'Include Calendar',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Attach interactive calendar schedule to post',
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            value: _includeCalendar,
            onChanged: (val) {
              setState(() {
                _includeCalendar = val;
                if (val) {
                  _includeGallery = false;
                }
              });
            },
          ),
          const Divider(height: 1, indent: 56),
          // 2. Feedback Media Gallery Switch
          SwitchListTile(
            dense: true,
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _includeGallery
                    ? const Color(0xFF4FACFE).withValues(alpha: 0.15)
                    : theme.colorScheme.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.photo_library_outlined,
                color: _includeGallery
                    ? const Color(0xFF4FACFE)
                    : theme.colorScheme.onSurface.withValues(alpha: 0.6),
                size: 20,
              ),
            ),
            title: const Text(
              'Include Feedback Media',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Attach feedback photos and videos gallery to post',
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            value: _includeGallery,
            onChanged: (val) {
              setState(() {
                _includeGallery = val;
                if (val) {
                  _includeCalendar = false;
                }
              });
            },
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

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
                onTap: _isUploading ? null : _handlePost,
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

  Widget _buildAvailableMediaGrid() {
    if (_availableMedia.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Feedback Media',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: _availableMedia.length,
          itemBuilder: (context, index) {
            final mediaUrl = _availableMedia[index];
            final isSelected = _selectedMedia.any((m) => m.url == mediaUrl);

            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSelected) {
                    _selectedMedia.removeWhere((m) => m.url == mediaUrl);
                  } else {
                    if (_selectedMedia.length >= 10) {
                      AppSnackbar.warning('Maximum 10 media items allowed');
                      return;
                    }
                    _selectedMedia.add(
                      EnhancedMediaFile.fromUrl(id: mediaUrl, url: mediaUrl),
                    );
                  }
                });
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    clipBehavior: Clip.hardEdge,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected ? Colors.blue : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: IgnorePointer(
                      child: EnhancedMediaDisplay(
                        mediaFiles: [
                          EnhancedMediaFile.fromUrl(
                            id: mediaUrl,
                            url: mediaUrl,
                          ),
                        ],
                        config: const MediaDisplayConfig(
                          layoutMode: MediaLayoutMode.single,
                          allowDelete: false,
                          showFileName: false,
                          showFileSize: false,
                          showDate: false,
                          audioStyle: AudioPlayerStyle.bubble,
                          showDetails: false,
                          allowFullScreen: false,
                        ),
                        onDelete: (_) {},
                      ),
                    ),
                  ),
                  if (isSelected)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(
                          color: Colors.blue,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _showVisibilityPicker() async {
    final selected = await PostVisibilityBottomSheet.show(
      context,
      selectedVisibility: _visibility,
    );
    if (selected != null && mounted) {
      setState(() => _visibility = selected);
    }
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
              _getVisibilityLabel(_visibility),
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

  Widget _buildQuotaChip(ThemeData theme) {
    if (widget.editPost != null) return const SizedBox.shrink();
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
              isUnlimited ? 'UNLIMITED' : '$remaining / $maxPosts POSTS LEFT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isLimitReached
                    ? Colors.redAccent
                    : theme.colorScheme.primary,
              ),
            ),
            if (isLimitReached) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.arrow_upward_rounded,
                size: 13,
                color: Colors.redAccent,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDailyQuotaNotice(ThemeData theme) {
    if (widget.editPost != null) return const SizedBox.shrink();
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1414) : const Color(0xFFFFF0F0),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.lock_clock_rounded,
              size: 16,
              color: Colors.redAccent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Daily Post Limit Reached',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.redAccent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'You have used all $maxPosts post slots for today. Upgrade your plan to post more, or wait until tomorrow.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey[300] : Colors.grey[800],
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 32,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      EntitlementGuard.canCreateSocialPost(
                        context: context,
                        postsCreatedToday: postsToday,
                      );
                    },
                    icon: const Icon(Icons.star_rounded, size: 14),
                    label: const Text(
                      'Upgrade Plan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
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
}
