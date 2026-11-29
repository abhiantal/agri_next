// ============================================================
// FILE: lib/features/chats/screens/media/chat_shared_content_screen.dart
// PURPOSE: Unified, ultra-professional Media, Docs, Links & Shared Items Hub
// STYLE: WhatsApp / Telegram style TabBar with rich cards & sub-filter pills
// ============================================================

import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/features/personal/category_model/providers/category_provider.dart';
import 'package:time_chart/features/personal/category_model/models/category_model.dart';
import 'package:time_chart/features/chats/model/chat_attachment_model.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/model/chat_model.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/features/chats/utils/chat_date_utils.dart';
import 'package:time_chart/features/chats/utils/chat_file_utils.dart';
import 'package:time_chart/features/chats/widgets/common/empty_state_illustration.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/social/post/widgets/helper/post_caption.dart';

enum _SharedItemFilter {
  all,
  posts,
  dayTasks,
  weekTasks,
  goals,
  buckets,
  diaries,
  profiles,
}

class ChatSharedContentScreen extends StatefulWidget {
  final String chatId;
  final String? chatName;
  final int initialIndex;

  const ChatSharedContentScreen({
    super.key,
    required this.chatId,
    this.chatName,
    this.initialIndex = 0,
  });

  @override
  State<ChatSharedContentScreen> createState() =>
      _ChatSharedContentScreenState();
}

class _ChatSharedContentScreenState extends State<ChatSharedContentScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  bool _isSearching = false;
  String _searchQuery = '';
  bool _isLoading = true;

  List<ChatMessageAttachmentModel> _mediaList = [];
  List<ChatMessageAttachmentModel> _docList = [];
  List<ExtractedLink> _linkList = [];
  List<ChatMessageModel> _sharedItemList = [];

  _SharedItemFilter _activeFilter = _SharedItemFilter.all;

  final Set<String> _expandedPostIds = {};

  static bool _isInternalOrStorageUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.supabase.co') ||
        lower.contains('.supabase.in') ||
        lower.contains('.supabase.net') ||
        lower.contains('/storage/v1/object') ||
        lower.contains('/storage/v1/upload');
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, 3),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAllContent();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAllContent() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final chatProvider = context.read<ChatProvider>();
      chatProvider.setActiveChatId(widget.chatId);

      // Preload categories from categories table so category icons are available
      try {
        final categoryProvider = context.read<CategoryProvider>();
        if (categoryProvider.allCategories.isEmpty) {
          await categoryProvider.loadAllCategories();
        }
      } catch (_) {}

      final results = await Future.wait([
        chatProvider.getAllMedia(widget.chatId),
        chatProvider.getAllDocuments(widget.chatId),
        chatProvider.getAllLinks(widget.chatId),
        chatProvider.getAllSharedContent(chatId: widget.chatId),
      ]);

      if (mounted) {
        setState(() {
          _mediaList = results[0] as List<ChatMessageAttachmentModel>;
          _docList = results[1] as List<ChatMessageAttachmentModel>;
          _linkList = (results[2] as List<ExtractedLink>)
              .where((l) => !_isInternalOrStorageUrl(l.url))
              .toList();
          _sharedItemList = results[3] as List<ChatMessageModel>;
          _isLoading = false;
        });
      }
    } catch (e, st) {
      logE(
        'ChatSharedContentScreen._loadAllContent error',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbar.error('Could not load shared content.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final title = widget.chatName != null
        ? '${widget.chatName} - Shared'
        : 'Media, Links & Docs';

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: colorScheme.surface,
          elevation: 0,
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: colorScheme.onSurface),
            onPressed: () => Navigator.pop(context),
          ),
          title: _isSearching
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  style: TextStyle(color: colorScheme.onSurface),
                  decoration: InputDecoration(
                    hintText:
                        'Search in ${_getTabName(_tabController.index)}...',
                    hintStyle: TextStyle(
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                    border: InputBorder.none,
                  ),
                  onChanged: (val) =>
                      setState(() => _searchQuery = val.trim().toLowerCase()),
                )
              : Text(
                  title,
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
          actions: [
            IconButton(
              icon: Icon(
                _isSearching ? Icons.close_rounded : Icons.search_rounded,
                color: colorScheme.onSurface,
              ),
              onPressed: () {
                setState(() {
                  if (_isSearching) {
                    _isSearching = false;
                    _searchQuery = '';
                    _searchController.clear();
                  } else {
                    _isSearching = true;
                  }
                });
              },
            ),
            IconButton(
              icon: Icon(Icons.refresh_rounded, color: colorScheme.onSurface),
              tooltip: 'Refresh',
              onPressed: _loadAllContent,
            ),
          ],
          bottom: TabBar(
            controller: _tabController,
            indicatorColor: colorScheme.primary,
            indicatorWeight: 3,
            labelColor: colorScheme.primary,
            unselectedLabelColor: colorScheme.onSurfaceVariant.withValues(
              alpha: 0.7,
            ),
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            tabs: [
              Tab(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.photo_library_outlined, size: 15),
                      const SizedBox(width: 4),
                      const Text('Media'),
                      if (!_isLoading && _mediaList.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        _buildBadge(_mediaList.length, colorScheme),
                      ],
                    ],
                  ),
                ),
              ),
              Tab(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.description_outlined, size: 15),
                      const SizedBox(width: 4),
                      const Text('Docs'),
                      if (!_isLoading && _docList.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        _buildBadge(_docList.length, colorScheme),
                      ],
                    ],
                  ),
                ),
              ),
              Tab(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.link_rounded, size: 15),
                      const SizedBox(width: 4),
                      const Text('Links'),
                      if (!_isLoading && _linkList.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        _buildBadge(_linkList.length, colorScheme),
                      ],
                    ],
                  ),
                ),
              ),
              Tab(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.dashboard_customize_outlined, size: 15),
                      const SizedBox(width: 4),
                      const Text('Items'),
                      if (!_isLoading && _sharedItemList.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        _buildBadge(_sharedItemList.length, colorScheme),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: FuturisticLoadingIndicator())
            : TabBarView(
                controller: _tabController,
                children: [
                  _buildMediaTab(context, isDark: isDark),
                  _buildDocsTab(context, isDark: isDark),
                  _buildLinksTab(context, isDark: isDark),
                  _buildSharedItemsTab(context, isDark: isDark),
                ],
              ),
      ),
    );
  }

  Widget _buildBadge(int count, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: colorScheme.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: colorScheme.primary,
        ),
      ),
    );
  }

  String _getTabName(int index) {
    switch (index) {
      case 0:
        return 'Media';
      case 1:
        return 'Documents';
      case 2:
        return 'Links';
      case 3:
        return 'Shared Items';
      default:
        return 'Content';
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // TAB 1: MEDIA (Photos & Videos)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildMediaTab(BuildContext context, {required bool isDark}) {
    final filtered = _mediaList.where((m) {
      if (_searchQuery.isEmpty) return true;
      return (m.fileName ?? '').toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return EmptyStateIllustration(
        type: EmptyStateType.custom,
        icon: Icons.perm_media_outlined,
        title: _searchQuery.isEmpty ? 'No Media Yet' : 'No Media Found',
        description: _searchQuery.isEmpty
            ? 'Photos and videos shared in this chat will appear here'
            : 'Try a different search query',
        compact: true,
      );
    }

    final mediaFiles = filtered.map((m) => m.toEnhancedMediaFile()).toList();

    return GridView.builder(
      padding: const EdgeInsets.all(4),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 3,
        mainAxisSpacing: 3,
        childAspectRatio: context.responsive(
          standard: 1.0,
          compact: 0.95,
          tablet: 1.1,
        ),
      ),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final item = filtered[index];
        final isVideo = item.type == AttachmentType.video;

        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => FullScreenMediaViewer(
                  mediaFiles: mediaFiles,
                  initialIndex: index,
                  config: const MediaDisplayConfig(
                    allowFullScreen: true,
                    allowDelete: false,
                  ),
                ),
              ),
            );
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildMediaThumbnail(item, isDark),
              if (isVideo)
                Positioned(
                  bottom: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 14,
                        ),
                        SizedBox(width: 2),
                        Text(
                          'VIDEO',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMediaThumbnail(ChatMessageAttachmentModel item, bool isDark) {
    final String url = item.thumbnailUrl?.isNotEmpty == true
        ? item.thumbnailUrl!
        : item.url;
    final isVideo = item.type == AttachmentType.video;

    return ResolvedMediaWidget(
      pathOrUrl: url,
      bucket: MediaBucket.chatMedia,
      builder: (resolvedUrl, isLocal) {
        if (isLocal) {
          final parsed = resolvedUrl.startsWith('file://')
              ? Uri.tryParse(resolvedUrl)
              : null;
          final cleanPath = parsed != null ? parsed.toFilePath() : resolvedUrl;
          final file = File(cleanPath);
          if (file.existsSync()) {
            if (isVideo) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    color: isDark
                        ? const Color(0xFF1F2C34)
                        : Colors.grey.shade900,
                  ),
                  const Center(
                    child: Icon(
                      Icons.videocam_rounded,
                      color: Colors.white70,
                      size: 32,
                    ),
                  ),
                ],
              );
            }
            return Image.file(
              file,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) =>
                  _buildPlaceholderIcon(isVideo, isDark),
            );
          }
        }

        return CachedNetworkImage(
          imageUrl: resolvedUrl,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            color: isDark ? const Color(0xFF1F2C34) : Colors.grey.shade200,
            child: const Center(
              child: FuturisticLoadingIndicator(strokeWidth: 1.5, radius: 10),
            ),
          ),
          errorWidget: (context, url, error) =>
              _buildPlaceholderIcon(isVideo, isDark),
        );
      },
      loadingBuilder: () => Container(
        color: isDark ? const Color(0xFF1F2C34) : Colors.grey.shade200,
        child: const Center(
          child: FuturisticLoadingIndicator(strokeWidth: 1.5, radius: 10),
        ),
      ),
      errorBuilder: () => _buildPlaceholderIcon(isVideo, isDark),
    );
  }

  Widget _buildPlaceholderIcon(bool isVideo, bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF1F2C34) : Colors.grey.shade200,
      child: Center(
        child: Icon(
          isVideo ? Icons.videocam_rounded : Icons.image_rounded,
          color: isDark ? Colors.white38 : Colors.black38,
          size: 28,
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // TAB 2: DOCUMENTS & AUDIO (PDFs, Files, Voice Notes)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildDocsTab(BuildContext context, {required bool isDark}) {
    final filtered = _docList.where((d) {
      if (_searchQuery.isEmpty) return true;
      final name = (d.fileName ?? (d.isVoice ? 'Voice Note' : 'Document'))
          .toLowerCase();
      return name.contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return EmptyStateIllustration(
        type: EmptyStateType.custom,
        icon: Icons.description_outlined,
        title: _searchQuery.isEmpty
            ? 'No Documents or Audio Yet'
            : 'No Files Found',
        description: _searchQuery.isEmpty
            ? 'Documents and voice notes shared in this chat will appear here'
            : 'Try a different search query',
        compact: true,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final doc = filtered[index];
        if (doc.isVoice ||
            doc.isAudio ||
            doc.type == AttachmentType.voice ||
            doc.type == AttachmentType.audio) {
          return _AudioDocCard(attachment: doc, isDark: isDark);
        }

        final iconData = ChatFileUtils.getFileIcon(doc.fileName);
        final iconColor = ChatFileUtils.getFileIconColor(context, doc.fileName);

        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 8,
            ),
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(iconData, color: iconColor, size: 24),
            ),
            title: Text(
              doc.fileName ?? 'Document',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${ChatFileUtils.formatFileSize(doc.fileSize)} • ${ChatDateUtils.formatRelativeTime(doc.createdAt)}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ),
            trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
            onTap: () async {
              HapticFeedback.lightImpact();
              await _openDocumentAttachment(doc);
            },
          ),
        );
      },
    );
  }

  Future<void> _openDocumentAttachment(ChatMessageAttachmentModel doc) async {
    try {
      final resolved =
          await UniversalMediaService().getValidSignedUrl(doc.url) ?? doc.url;
      final uri = Uri.tryParse(resolved);
      if (uri != null &&
          (uri.isScheme('http') ||
              uri.isScheme('https') ||
              uri.isScheme('file')) &&
          await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        AppSnackbar.error('Unable to open document preview');
      }
    } catch (e) {
      logE('Error opening shared document: $e');
      AppSnackbar.error('Could not open document');
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // TAB 3: LINKS (URLs)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildLinksTab(BuildContext context, {required bool isDark}) {
    final filtered = _linkList.where((l) {
      if (_isInternalOrStorageUrl(l.url)) return false;
      if (_searchQuery.isEmpty) return true;
      return l.url.toLowerCase().contains(_searchQuery) ||
          (l.title ?? '').toLowerCase().contains(_searchQuery);
    }).toList();

    if (filtered.isEmpty) {
      return EmptyStateIllustration(
        type: EmptyStateType.custom,
        icon: Icons.link_off_rounded,
        title: _searchQuery.isEmpty ? 'No Links Yet' : 'No Links Found',
        description: _searchQuery.isEmpty
            ? 'Web links shared in this chat will appear here'
            : 'Try a different search query',
        compact: true,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final link = filtered[index];
        final platform = _detectPlatform(link.url);
        final domain =
            Uri.tryParse(link.url)?.host.replaceFirst('www.', '') ?? 'link';
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.6)
                : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.08),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header & Content (Clickable) ──
              InkWell(
                onTap: () => _launchURL(link.url),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Platform Icon Container
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: platform.brandColor.withValues(
                            alpha: isDark ? 0.2 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: platform.brandColor.withValues(alpha: 0.3),
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          platform.icon,
                          color: platform.brandColor,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Platform Name, Domain, Time & Title
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                // Platform pill
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: platform.brandColor.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    platform.name,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: platform.brandColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),

                                // Domain pill
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.08)
                                          : Colors.black.withValues(
                                              alpha: 0.05,
                                            ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      domain,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black87,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                const Spacer(),

                                // Time Ago
                                Text(
                                  ChatDateUtils.formatRelativeTime(
                                    link.timestamp,
                                  ),
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isDark
                                        ? Colors.white54
                                        : Colors.black45,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Link Title
                            Text(
                              link.title?.isNotEmpty == true
                                  ? link.title!
                                  : domain,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: isDark ? Colors.white : Colors.black87,
                                height: 1.25,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),

                            // URL string
                            Text(
                              link.url,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.primary,
                                decoration: TextDecoration.underline,
                                decorationColor: colorScheme.primary.withValues(
                                  alpha: 0.5,
                                ),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Action Footer ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.03)
                      : Colors.black.withValues(alpha: 0.02),
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(16),
                  ),
                  border: Border(
                    top: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    // Open Link button
                    InkWell(
                      onTap: () => _launchURL(link.url),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 14,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Open',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Copy Link button
                    InkWell(
                      onTap: () => _copyLink(link.url),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.copy_rounded,
                              size: 14,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Copy',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: isDark ? Colors.white70 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),

                    // View in Chat button
                    InkWell(
                      onTap: () => _navigateToMessageInChat(link.messageId),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 14,
                              color: Color(0xFF2196F3),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'View in Chat',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF2196F3),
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
      },
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // TAB 4: SHARED ITEMS (Posts, Day Tasks, Week Tasks, Goals, Buckets, Diaries, Profiles)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildSharedItemsTab(BuildContext context, {required bool isDark}) {
    // 1. Filter by sub-category
    final itemsFilteredByType = _sharedItemList.where((msg) {
      switch (_activeFilter) {
        case _SharedItemFilter.all:
          return true;
        case _SharedItemFilter.posts:
          return msg.sharedContentType == SharedContentType.post;
        case _SharedItemFilter.dayTasks:
          return msg.sharedContentType == SharedContentType.dayTask;
        case _SharedItemFilter.weekTasks:
          return msg.sharedContentType == SharedContentType.weeklyTask;
        case _SharedItemFilter.goals:
          return msg.sharedContentType == SharedContentType.longGoal;
        case _SharedItemFilter.buckets:
          return msg.sharedContentType == SharedContentType.bucketModel;
        case _SharedItemFilter.diaries:
          return msg.sharedContentType == SharedContentType.diaryEntry;
        case _SharedItemFilter.profiles:
          return msg.sharedContentType == SharedContentType.profile;
      }
    }).toList();

    // 2. Filter by search query
    final finalItems = itemsFilteredByType.where((msg) {
      if (_searchQuery.isEmpty) return true;
      final meta = msg.metadata;
      final title =
          (meta['title'] ??
                  meta['task_name'] ??
                  meta['name'] ??
                  meta['display_name'] ??
                  '')
              .toString()
              .toLowerCase();
      final caption = (meta['caption'] ?? msg.textContent ?? '')
          .toString()
          .toLowerCase();
      final snippet =
          (meta['snippet'] ?? meta['description'] ?? meta['about'] ?? '')
              .toString()
              .toLowerCase();
      final author =
          (meta['username'] ?? meta['display_name'] ?? msg.senderName ?? '')
              .toString()
              .toLowerCase();
      final type =
          (meta['post_type'] ??
                  meta['source_type'] ??
                  msg.sharedContentType?.name ??
                  '')
              .toString()
              .toLowerCase();
      return title.contains(_searchQuery) ||
          caption.contains(_searchQuery) ||
          snippet.contains(_searchQuery) ||
          author.contains(_searchQuery) ||
          type.contains(_searchQuery);
    }).toList();

    return Column(
      children: [
        // ── Top Horizontal Filter Pills ──
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.02)
                : Colors.black.withValues(alpha: 0.02),
            border: Border(
              bottom: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.06),
              ),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip('All', _SharedItemFilter.all, isDark),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'Posts',
                  _SharedItemFilter.posts,
                  isDark,
                  color: const Color(0xFF3D5AFE),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'Day Tasks',
                  _SharedItemFilter.dayTasks,
                  isDark,
                  color: const Color(0xFF00B4D8),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'Weekly Tasks',
                  _SharedItemFilter.weekTasks,
                  isDark,
                  color: const Color(0xFF7B2CBF),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'Goals',
                  _SharedItemFilter.goals,
                  isDark,
                  color: const Color(0xFFFF9F43),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'Buckets',
                  _SharedItemFilter.buckets,
                  isDark,
                  color: const Color(0xFF00BFA5),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'Diaries',
                  _SharedItemFilter.diaries,
                  isDark,
                  color: const Color(0xFFFF758F),
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  'Profiles',
                  _SharedItemFilter.profiles,
                  isDark,
                  color: const Color(0xFF7C4DFF),
                ),
              ],
            ),
          ),
        ),

        // ── List of Shared Items ──
        Expanded(
          child: finalItems.isEmpty
              ? EmptyStateIllustration(
                  type: EmptyStateType.custom,
                  icon: Icons.dashboard_customize_outlined,
                  title: _searchQuery.isEmpty
                      ? 'No Shared Items'
                      : 'No Matching Items',
                  description: _searchQuery.isEmpty
                      ? 'Posts, tasks, goals, buckets & diary reflections shared in chat appear here'
                      : 'Try changing your search or filter pills',
                  compact: true,
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  itemCount: finalItems.length,
                  itemBuilder: (context, index) {
                    final item = finalItems[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildSharedItemCard(
                        context,
                        item,
                        isDark: isDark,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // SHARED ITEM CARD BUILDER (Dispatches to Post or Content Card)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildSharedItemCard(
    BuildContext context,
    ChatMessageModel item, {
    required bool isDark,
  }) {
    if (item.sharedContentType == SharedContentType.post) {
      return _buildSharedPostCard(context, item, isDark: isDark);
    }
    if (item.sharedContentType == SharedContentType.profile) {
      return _buildSharedProfileCard(context, item, isDark: isDark);
    }
    return _buildSharedContentCard(context, item, isDark: isDark);
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 1. SHARED POST CARD (Displays Author Name, Post Type, Caption, Media & Links)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildSharedPostCard(
    BuildContext context,
    ChatMessageModel item, {
    required bool isDark,
  }) {
    final meta = item.metadata;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Author info
    final authorName =
        (meta['display_name'] ?? meta['username'] ?? item.senderName ?? 'User')
            .toString();
    final authorUsername = meta['username'] as String?;
    final authorAvatar = meta['profile_url'] as String? ?? item.senderAvatar;

    // Caption / Content
    final caption = (meta['caption'] ?? item.textContent ?? '').toString();

    // Post type info
    final typeInfo = _resolvePostTypeInfo(meta);

    // Media extraction
    String? mediaStoragePath;
    bool isVideo = false;
    if (meta['media'] is Map) {
      final mediaMap = meta['media'] as Map;
      if (mediaMap['items'] is List && (mediaMap['items'] as List).isNotEmpty) {
        final firstItem = (mediaMap['items'] as List).first as Map;
        mediaStoragePath = firstItem['url'] as String?;
        isVideo = firstItem['type'] == 'video';
      }
    }
    mediaStoragePath ??=
        meta['media_url'] as String? ?? meta['thumbnail_url'] as String?;

    // Engagement stats
    final likesCount =
        (meta['reactions_count'] is Map
            ? (meta['reactions_count']['total'] ??
                  meta['reactions_count']['like'])
            : null) ??
        meta['likes_count'] ??
        0;
    final commentsCount = meta['comments_count'] ?? 0;
    final viewsCount = meta['views_count'] ?? 0;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E2838), const Color(0xFF16202E)]
              : [Colors.white, const Color(0xFFF8FAFC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? const Color(0xFF38BDF8).withValues(alpha: 0.18)
              : const Color(0xFF0284C7).withValues(alpha: 0.22),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? const Color(0xFF38BDF8).withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Author Name, Handle, Type Badge & Date ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                UserAvatarCached(
                  imageUrl: authorAvatar,
                  name: authorName,
                  size: 38,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        authorName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (authorUsername != null &&
                              authorUsername.isNotEmpty) ...[
                            Flexible(
                              child: Text(
                                '@$authorUsername',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white60
                                      : Colors.black54,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              ' • ',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark ? Colors.white38 : Colors.black38,
                              ),
                            ),
                          ],
                          Text(
                            ChatDateUtils.formatRelativeTime(item.sentAt),
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Themed Post Type Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: typeInfo.color.withValues(
                      alpha: isDark ? 0.2 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: typeInfo.color.withValues(alpha: 0.4),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(typeInfo.icon, size: 12, color: typeInfo.color),
                      const SizedBox(width: 4),
                      Text(
                        typeInfo.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: typeInfo.color,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Post Caption ──
          if (caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: PostCaption(
                text: caption,
                hashtags: (meta['hashtags'] as List?)?.cast<String>(),
                mentions: (meta['mentions'] as List?)?.cast<String>(),
                isExpanded: _expandedPostIds.contains(item.id),
                onExpandToggle: () {
                  setState(() {
                    if (_expandedPostIds.contains(item.id)) {
                      _expandedPostIds.remove(item.id);
                    } else {
                      _expandedPostIds.add(item.id);
                    }
                  });
                },
                maxLines: 2,
                textStyle: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  letterSpacing: 0.2,
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.9)
                      : Colors.black87,
                ),
                mentionStyle: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.primary,
                ),
                hashtagStyle: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.secondary,
                ),
              ),
            ),

          // ── Optional Media Preview (Thumbnail) ──
          if (mediaStoragePath != null && mediaStoragePath.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ResolvedMediaWidget(
                        pathOrUrl: mediaStoragePath,
                        bucket: MediaBucket.socialMedia,
                        loadingBuilder: () => Container(
                          color: isDark ? Colors.black26 : Colors.black12,
                          child: const Center(
                            child: FuturisticLoadingIndicator(
                              radius: 12,
                              strokeWidth: 2,
                            ),
                          ),
                        ),
                        errorBuilder: () => Container(
                          color: isDark ? Colors.black38 : Colors.black12,
                          child: const Icon(
                            Icons.broken_image_rounded,
                            color: Colors.white54,
                            size: 28,
                          ),
                        ),
                        builder: (resolvedUrl, isLocal) {
                          if (isLocal) {
                            final lower = resolvedUrl.toLowerCase();
                            final isVideoFile =
                                lower.endsWith('.mp4') ||
                                lower.endsWith('.mov') ||
                                lower.endsWith('.webm') ||
                                lower.endsWith('.avi') ||
                                lower.endsWith('.mkv');
                            if (isVideoFile) {
                              return Container(
                                color: Colors.black87,
                                child: const Center(
                                  child: Icon(
                                    Icons.play_circle_fill_rounded,
                                    color: Colors.white70,
                                    size: 36,
                                  ),
                                ),
                              );
                            }
                            final file = File(resolvedUrl);
                            if (file.existsSync()) {
                              return Image.file(
                                file,
                                fit: BoxFit.cover,
                                width: double.infinity,
                                errorBuilder: (_, _, _) => Container(
                                  color: isDark
                                      ? Colors.black38
                                      : Colors.black12,
                                  child: const Icon(
                                    Icons.broken_image_rounded,
                                    color: Colors.white54,
                                    size: 28,
                                  ),
                                ),
                              );
                            }
                          }
                          if (resolvedUrl.startsWith('http://') ||
                              resolvedUrl.startsWith('https://')) {
                            final lower = resolvedUrl
                                .split('?')
                                .first
                                .toLowerCase();
                            final isVideoFile =
                                lower.endsWith('.mp4') ||
                                lower.endsWith('.mov') ||
                                lower.endsWith('.webm') ||
                                lower.endsWith('.avi') ||
                                lower.endsWith('.mkv');
                            if (isVideoFile) {
                              return Container(
                                color: Colors.black87,
                                child: const Center(
                                  child: Icon(
                                    Icons.play_circle_fill_rounded,
                                    color: Colors.white70,
                                    size: 36,
                                  ),
                                ),
                              );
                            }
                            return CachedNetworkImage(
                              imageUrl: resolvedUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              placeholder: (context, url) => Container(
                                color: isDark ? Colors.black26 : Colors.black12,
                                child: const Center(
                                  child: FuturisticLoadingIndicator(
                                    radius: 12,
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => Container(
                                color: isDark ? Colors.black38 : Colors.black12,
                                child: const Icon(
                                  Icons.broken_image_rounded,
                                  color: Colors.white54,
                                  size: 28,
                                ),
                              ),
                            );
                          }
                          return Container(
                            color: isDark ? Colors.black38 : Colors.black12,
                            child: const Icon(
                              Icons.image_rounded,
                              color: Colors.white54,
                              size: 28,
                            ),
                          );
                        },
                      ),
                      if (isVideo)
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

          // ── Stats Row ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(
              children: [
                _buildStatChip(
                  icon: Icons.favorite_rounded,
                  iconColor: likesCount > 0 ? Colors.redAccent : Colors.grey,
                  label: '$likesCount',
                  isDark: isDark,
                ),
                const SizedBox(width: 12),
                _buildStatChip(
                  icon: Icons.chat_bubble_outline_rounded,
                  iconColor: commentsCount > 0
                      ? const Color(0xFF53BDEB)
                      : Colors.grey,
                  label: '$commentsCount',
                  isDark: isDark,
                ),
                const SizedBox(width: 12),
                _buildStatChip(
                  icon: Icons.remove_red_eye_outlined,
                  iconColor: Colors.grey,
                  label: '$viewsCount',
                  isDark: isDark,
                ),
              ],
            ),
          ),

          // ── Action Footer: "View Post" Link & "View in Chat" Button ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : Colors.black.withValues(alpha: 0.02),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(16),
              ),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.06),
                ),
              ),
            ),
            child: Row(
              children: [
                // Direct Link to View Post
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _openPostInFeed(context, item),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View post',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF2196F3),
                              decoration: TextDecoration.underline,
                              decorationColor: const Color(
                                0xFF2196F3,
                              ).withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: Color(0xFF2196F3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),

                // Working Navigation: View in Chat
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _navigateToMessageInChat(item.id),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 13.5,
                            color: Color(0xFF2196F3),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'View in Chat',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF2196F3),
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

  // ───────────────────────────────────────────────────────────────────────────
  // 2. SHARED PROFILE CARD (Dedicated Custom Card with Violet Theme & No Repetition)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildSharedProfileCard(
    BuildContext context,
    ChatMessageModel item, {
    required bool isDark,
  }) {
    final meta = item.metadata;

    // Profile metadata
    final displayName =
        (meta['display_name'] ??
                meta['title'] ??
                meta['name'] ??
                meta['username'] ??
                'User')
            .toString();
    final username = (meta['username'] ?? '').toString();
    final avatarUrl =
        meta['profile_url'] as String? ??
        meta['avatar_url'] as String? ??
        meta['creator_avatar'] as String? ??
        item.senderAvatar;
    final about =
        (meta['about'] ?? meta['description'] ?? meta['snippet'] ?? '')
            .toString();

    const accentColor = Color(0xFF818CF8);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1E2034), const Color(0xFF161828)]
              : [Colors.white, const Color(0xFFF8FAFC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? accentColor.withValues(alpha: 0.20)
              : const Color(0xFF6366F1).withValues(alpha: 0.22),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? accentColor.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: USER PROFILE Badge, @username pill & Time ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: accentColor.withValues(alpha: 0.35),
                      width: 1,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_rounded, size: 12, color: accentColor),
                      SizedBox(width: 5),
                      Text(
                        'USER PROFILE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: accentColor,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
                if (username.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(
                        alpha: isDark ? 0.08 : 0.05,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : Colors.black.withValues(alpha: 0.1),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      '@$username',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.85)
                            : Colors.black87,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  ChatDateUtils.formatRelativeTime(item.createdAt),
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black54,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),

          // ── Profile Body: Avatar, Name, Handle, Bio (No repetition!) ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [accentColor, Color(0xFF6366F1)],
                    ),
                  ),
                  child: UserAvatarCached(
                    imageUrl: avatarUrl,
                    name: displayName,
                    size: 52,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (username.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          '@$username',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? const Color(0xFFA78BFA)
                                : const Color(0xFF6366F1),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (about.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          about,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.78)
                                : Colors.black87.withValues(alpha: 0.75),
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Action Footer: "View Profile" Link & "View in Chat" Button ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: isDark ? 0.04 : 0.03),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.08)
                      : Colors.black.withValues(alpha: 0.06),
                  width: 0.8,
                ),
              ),
            ),
            child: Row(
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _openContentDetail(context, item),
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View Profile',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2196F3),
                              decoration: TextDecoration.underline,
                              decorationColor: Color(0x992196F3),
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: Color(0xFF2196F3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),

                // Working Navigation: View in Chat
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _navigateToMessageInChat(item.id),
                    borderRadius: BorderRadius.circular(6),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 13.5,
                            color: Color(0xFF2196F3),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'View in Chat',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF2196F3),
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

  // ───────────────────────────────────────────────────────────────────────────
  // 3. SHARED CONTENT CARD (Tasks, Goals, Buckets, Diaries)
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildSharedContentCard(
    BuildContext context,
    ChatMessageModel item, {
    required bool isDark,
  }) {
    final meta = item.metadata;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Item Type Config
    final typeConfig = _resolveContentTypeInfo(item.sharedContentType);

    // Resolved properties directly from chat_messages metadata snapshot
    String title =
        (meta['title'] ??
                meta['task_name'] ??
                meta['name'] ??
                meta['display_name'] ??
                _getDefaultTitleForType(item.sharedContentType))
            .toString();

    String? category =
        meta['category'] as String? ?? meta['category_type'] as String?;

    String? dateStr =
        meta['date'] as String? ??
        meta['task_date'] as String? ??
        meta['due_date'] as String?;

    String? priority = meta['priority'] as String?;
    String? status = meta['status'] as String?;
    int? checklistTotal = meta['checklist_total'] as int?;
    int checklistDone = meta['checklist_done'] as int? ?? 0;
    int? progress = meta['progress'] as int?;
    String? mood = meta['mood']?.toString();
    String snippet =
        (meta['snippet'] ?? meta['description'] ?? meta['about'] ?? '')
            .toString();

    // Extract media URL directly from metadata snapshot stored in chat_messages
    String? mediaPath = _extractMediaFromMetadata(meta);
    // Diary entries always show the diary icon — no media banner
    if (item.sharedContentType == SharedContentType.diaryEntry) {
      mediaPath = null;
    }

    // Resolve category icon directly from categories table (used when there is no media)
    final categoryIcon = _resolveCategoryIcon(
      category,
      item.sharedContentType,
      categoryId: (meta['category_id'] ?? meta['categoryId'])?.toString(),
    );

    // Filter out auto-generated default share text (e.g. "Weekly Task: Business analytics")
    final rawText = item.textContent?.trim();
    final isDefaultNote =
        rawText == null ||
        rawText.isEmpty ||
        rawText.toLowerCase() == title.toLowerCase() ||
        rawText.toLowerCase() == 'weekly task: ${title.toLowerCase()}' ||
        rawText.toLowerCase() == 'daily task: ${title.toLowerCase()}' ||
        rawText.toLowerCase() == 'goal: ${title.toLowerCase()}' ||
        rawText.toLowerCase() == 'bucket: ${title.toLowerCase()}' ||
        rawText.toLowerCase() == 'diary: ${title.toLowerCase()}' ||
        rawText.toLowerCase() ==
            '${typeConfig.label.toLowerCase()}: ${title.toLowerCase()}' ||
        rawText.toLowerCase().contains(title.toLowerCase());
    final note = (!isDefaultNote && rawText != snippet) ? rawText : null;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF15262B), const Color(0xFF101E22)]
              : [Colors.white, const Color(0xFFF4F9F8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: typeConfig.color.withValues(alpha: isDark ? 0.28 : 0.25),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: typeConfig.color.withValues(alpha: isDark ? 0.1 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Type Badge, Category, and Relative Time (No profile/username) ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                // Themed Content Type Badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: typeConfig.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: typeConfig.color.withValues(alpha: 0.35),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(typeConfig.icon, size: 12, color: typeConfig.color),
                      const SizedBox(width: 5),
                      Text(
                        typeConfig.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: typeConfig.color,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                ),
                if (category != null && category.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(
                        alpha: isDark ? 0.08 : 0.05,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.12)
                            : Colors.black.withValues(alpha: 0.1),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.85)
                            : Colors.black87,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  ChatDateUtils.formatRelativeTime(item.createdAt),
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white54 : Colors.black54,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),

          // ── Real Item Title & Category Pill ──
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (category != null && category.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: typeConfig.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: typeConfig.color,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ── Date / Timeline ──
          if (dateStr != null && dateStr.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_rounded,
                    size: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    dateStr,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white70 : Colors.black87,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),

          // ── Metadata Chips: Priority, Status, Checklist, Progress, Mood ──
          if ((priority != null && priority.isNotEmpty) ||
              (status != null && status.isNotEmpty) ||
              (checklistTotal != null && checklistTotal > 0) ||
              progress != null ||
              (mood != null && mood.isNotEmpty))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (priority != null && priority.isNotEmpty)
                    _buildContentChip(
                      label: priority,
                      color: _getPriorityColor(priority),
                      icon: Icons.flag_rounded,
                    ),
                  if (status != null && status.isNotEmpty)
                    _buildContentChip(
                      label: _formatStatus(status),
                      color: _getStatusColor(status),
                    ),
                  if (checklistTotal != null && checklistTotal > 0)
                    _buildContentChip(
                      label: '$checklistDone/$checklistTotal checklist',
                      color: const Color(0xFF00BFA5),
                      icon: Icons.checklist_rounded,
                    ),
                  if (progress != null)
                    _buildContentChip(
                      label: '$progress% done',
                      color: const Color(0xFFFF9F43),
                      icon: Icons.pie_chart_rounded,
                    ),
                  if (mood != null && mood.isNotEmpty)
                    _buildContentChip(
                      label: mood,
                      color: const Color(0xFFFF758F),
                      icon: Icons.sentiment_satisfied_alt_rounded,
                    ),
                ],
              ),
            ),

          // ── Snippet / Description ──
          if (snippet.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text(
                snippet,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  letterSpacing: 0.2,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),

          // ── MAIN MEDIA or CATEGORY ICON IN PLACE OF MEDIA ──
          _buildMediaOrCategoryBanner(
            mediaPath: mediaPath,
            categoryIcon: categoryIcon,
            categoryName: category,
            brandColor: typeConfig.color,
            isDark: isDark,
            contentType: item.sharedContentType,
          ),

          // ── Sender Note (if present) ──
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(
                    alpha: isDark ? 0.12 : 0.08,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border(
                    left: BorderSide(color: colorScheme.primary, width: 3),
                  ),
                ),
                child: Text(
                  '"$note"',
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: colorScheme.primary,
                  ),
                ),
              ),
            ),

          // ── Action Footer: "View [Type]" Link & "View in Chat" Button ──
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.03)
                  : Colors.black.withValues(alpha: 0.02),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(16),
              ),
              border: Border(
                top: BorderSide(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.06),
                ),
              ),
            ),
            child: Row(
              children: [
                // Direct Link to View Content
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _openContentDetail(context, item),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            typeConfig.actionLabel,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF2196F3),
                              decoration: TextDecoration.underline,
                              decorationColor: const Color(
                                0xFF2196F3,
                              ).withValues(alpha: 0.6),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: Color(0xFF2196F3),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const Spacer(),

                // Working Navigation: View in Chat
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _navigateToMessageInChat(item.id),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 13.5,
                            color: Color(0xFF2196F3),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'View in Chat',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF2196F3),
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

  // ───────────────────────────────────────────────────────────────────────────
  // HELPER METHODS FOR SHARED CONTENT CARDS
  // ───────────────────────────────────────────────────────────────────────────

  static String? _extractMediaFromMetadata(Map<String, dynamic> meta) {
    // ── 1. Typed snapshot URL keys (stored directly by toShareSnapshot()) ──
    for (final key in [
      'day_task_url',
      'weekly_task_url',
      'long_goal_url',
      'bucket_url',
    ]) {
      final val = meta[key]?.toString();
      if (val != null && val.isNotEmpty) return val;
    }

    // ── 2. Bucket details.media_url (stored as List<String>) ──
    if (meta['details'] is Map) {
      final dt = meta['details'] as Map;
      final rawList = dt['media_url'];
      if (rawList is List && rawList.isNotEmpty) {
        final first = rawList.first?.toString();
        if (first != null && first.isNotEmpty) return first;
      }
      final direct = dt['media_url']?.toString();
      if (direct != null && direct.isNotEmpty && !direct.startsWith('[')) {
        return direct;
      }
    }

    // ── 3. Day & Weekly Tasks about_task.media_url ──
    if (meta['about_task'] is Map) {
      final at = meta['about_task'] as Map;
      final direct = at['media_url']?.toString();
      if (direct != null && direct.isNotEmpty) return direct;
      if (at['media_files'] is List) {
        final list = at['media_files'] as List;
        if (list.isNotEmpty && list.first is Map) {
          final url = list.first['url']?.toString();
          if (url != null && url.isNotEmpty) return url;
        }
      }
    }

    // ── 4. LongGoal description.media_url ──
    if (meta['description'] is Map) {
      final desc = meta['description'] as Map;
      final url = desc['media_url']?.toString();
      if (url != null && url.isNotEmpty) return url;
    }

    // ── 5. Diary: always use icon — intentionally skip content/attachments ──

    // ── 6. Generic media_files list ──
    if (meta['media_files'] is List) {
      final list = meta['media_files'] as List;
      if (list.isNotEmpty && list.first is Map) {
        final url = list.first['url']?.toString();
        if (url != null && url.isNotEmpty) return url;
      }
    }

    // ── 7. Post media items ──
    if (meta['media'] is Map && meta['media']['items'] is List) {
      final list = meta['media']['items'] as List;
      if (list.isNotEmpty && list.first is Map) {
        final url = list.first['url']?.toString();
        if (url != null && url.isNotEmpty) return url;
      }
    }

    // ── 8. Direct media URL keys ──
    for (final key in [
      'media_url',
      'thumbnail_url',
      'image_url',
      'profile_picture_url',
      'avatar_url',
    ]) {
      final val = meta[key]?.toString();
      if (val != null && val.isNotEmpty) return val;
    }

    return null;
  }

  String _getDefaultTitleForType(SharedContentType? type) {
    switch (type) {
      case SharedContentType.bucketModel:
        return 'Bucket Item';
      case SharedContentType.dayTask:
        return 'Daily Task';
      case SharedContentType.weeklyTask:
        return 'Weekly Task';
      case SharedContentType.longGoal:
        return 'Long Term Goal';
      case SharedContentType.diaryEntry:
        return 'Diary Reflection';
      case SharedContentType.profile:
        return 'User Profile';
      default:
        return 'Shared Content';
    }
  }

  String _resolveCategoryIcon(
    String? categoryName,
    SharedContentType? type, {
    String? categoryId,
  }) {
    // Diary entries always use the diary icon — ignore category name
    if (type == SharedContentType.diaryEntry) return '📖';

    // 1. If categoryName already contains an emoji, extract and return it directly
    if (categoryName != null && categoryName.isNotEmpty) {
      final emojiRegex = RegExp(
        r'[\u{1F300}-\u{1F64F}\u{1F680}-\u{1F6FF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}\u{1F900}-\u{1F9FF}\u{1F1E0}-\u{1F1FF}]',
        unicode: true,
      );
      final match = emojiRegex.firstMatch(categoryName);
      if (match != null) {
        return match.group(0)!;
      }
    }

    // 2. Fetch category icon from categories table via CategoryProvider
    try {
      final catProvider = Provider.of<CategoryProvider>(context, listen: false);

      // A. Try direct category ID lookup if present
      if (categoryId != null && categoryId.isNotEmpty) {
        final catById = catProvider.getCategoryById(categoryId);
        if (catById != null && catById.icon.isNotEmpty) {
          return catById.icon;
        }
      }

      // B. Match by category_type & category_for from categories table
      if (categoryName != null && categoryName.isNotEmpty) {
        final all = catProvider.allCategories;
        final targetCategoryFor = _mapContentTypeToCategoryFor(type);
        final trimmedName = categoryName.trim().toLowerCase();

        // Exact match on (category_for + category_type)
        for (final cat in all) {
          if ((targetCategoryFor == null ||
                  cat.categoryFor == targetCategoryFor) &&
              cat.categoryType.trim().toLowerCase() == trimmedName) {
            if (cat.icon.isNotEmpty) return cat.icon;
          }
        }

        // Loose match on category_type across any category_for
        for (final cat in all) {
          if (cat.categoryType.trim().toLowerCase() == trimmedName) {
            if (cat.icon.isNotEmpty) return cat.icon;
          }
        }
      }
    } catch (_) {}

    // 3. Fallback to standard CategoryForType icon defined for the category type
    final catFor = _mapContentTypeToCategoryFor(type);
    if (catFor != null) {
      return CategoryForType.getIcon(catFor);
    }

    switch (type) {
      case SharedContentType.bucketModel:
        return '🪣';
      case SharedContentType.dayTask:
        return '📋';
      case SharedContentType.weeklyTask:
        return '🗓️';
      case SharedContentType.longGoal:
        return '🎯';
      case SharedContentType.diaryEntry:
        return '📖';
      case SharedContentType.profile:
        return '👤';
      default:
        return '📁';
    }
  }

  static String? _mapContentTypeToCategoryFor(SharedContentType? type) {
    switch (type) {
      case SharedContentType.dayTask:
        return CategoryForType.dayTask;
      case SharedContentType.weeklyTask:
        return CategoryForType.weeklyTask;
      case SharedContentType.longGoal:
        return CategoryForType.longGoal;
      case SharedContentType.bucketModel:
        return CategoryForType.bucket;
      default:
        return null;
    }
  }

  static MediaBucket _resolveBucketForMedia(
    String path,
    SharedContentType? type,
  ) {
    final lower = path.toLowerCase();
    if (lower.contains('weekly-task-media')) return MediaBucket.weeklyTaskMedia;
    if (lower.contains('daily-task-media')) return MediaBucket.dailyTaskMedia;
    if (lower.contains('bucket-media')) return MediaBucket.bucketMedia;
    if (lower.contains('long-goals-media')) return MediaBucket.longGoalsMedia;
    if (lower.contains('diary-media')) return MediaBucket.diaryMedia;
    switch (type) {
      case SharedContentType.weeklyTask:
        return MediaBucket.weeklyTaskMedia;
      case SharedContentType.dayTask:
        return MediaBucket.dailyTaskMedia;
      case SharedContentType.bucketModel:
        return MediaBucket.bucketMedia;
      case SharedContentType.longGoal:
        return MediaBucket.longGoalsMedia;
      case SharedContentType.diaryEntry:
        return MediaBucket.diaryMedia;
      default:
        return MediaBucket.socialMedia;
    }
  }

  Widget _buildMediaOrCategoryBanner({
    required String? mediaPath,
    required String categoryIcon,
    required String? categoryName,
    required Color brandColor,
    required bool isDark,
    SharedContentType? contentType,
  }) {
    if (mediaPath != null && mediaPath.isNotEmpty) {
      final bucket = _resolveBucketForMedia(mediaPath, contentType);
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: EnhancedMediaDisplay(
              mediaFiles: convertUrlsToEnhancedMedia([mediaPath]),
              config: MediaDisplayConfig(
                layoutMode: MediaLayoutMode.single,
                borderRadius: 12,
                allowDelete: false,
                allowFullScreen: true,
                showFileName: false,
                showFileSize: false,
                showDate: false,
                imageFit: BoxFit.cover,
                showDetails: false,
                transparentBackground: true,
                mediaBucket: bucket,
              ),
            ),
          ),
        ),
      );
    }

    // No media: Show prominent Category Icon in place of media
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: _buildCategoryBannerPlaceholder(
        categoryIcon: categoryIcon,
        categoryName: categoryName,
        brandColor: brandColor,
        isDark: isDark,
      ),
    );
  }

  Widget _buildCategoryBannerPlaceholder({
    required String categoryIcon,
    required String? categoryName,
    required Color brandColor,
    required bool isDark,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        height: 130,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [
                    brandColor.withValues(alpha: 0.22),
                    const Color(0xFF0F172A).withValues(alpha: 0.8),
                  ]
                : [brandColor.withValues(alpha: 0.14), Colors.white],
          ),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: brandColor.withValues(alpha: isDark ? 0.3 : 0.2),
            width: 1,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: brandColor.withValues(alpha: 0.12),
              ),
            ),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? const Color(0xFF1E293B).withValues(alpha: 0.85)
                        : Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: brandColor.withValues(alpha: 0.25),
                        blurRadius: 14,
                        spreadRadius: 2,
                      ),
                    ],
                    border: Border.all(
                      color: brandColor.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    categoryIcon,
                    style: const TextStyle(fontSize: 28),
                  ),
                ),
                if (categoryName != null && categoryName.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: brandColor.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: brandColor.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      categoryName.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : brandColor,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // HELPER WIDGETS & UTILITIES
  // ───────────────────────────────────────────────────────────────────────────

  Widget _buildContentChip({
    required String label,
    required Color color,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10.5, color: color),
            const SizedBox(width: 3.5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required Color iconColor,
    required String label,
    required bool isDark,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: iconColor),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(
    String label,
    _SharedItemFilter filter,
    bool isDark, {
    Color? color,
  }) {
    final isSelected = _activeFilter == filter;
    final activeColor = color ?? Theme.of(context).colorScheme.primary;

    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() => _activeFilter = filter);
      },
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor.withValues(alpha: isDark ? 0.25 : 0.15)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? activeColor
                : (isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.08)),
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? activeColor
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  ({String name, Color brandColor, IconData icon}) _detectPlatform(String url) {
    final uri = Uri.tryParse(url);
    final host = (uri?.host ?? 'link').toLowerCase();

    if (host.contains('youtube.com') || host.contains('youtu.be')) {
      return (
        name: 'YouTube',
        brandColor: const Color(0xFFFF0000),
        icon: Icons.play_circle_filled_rounded,
      );
    } else if (host.contains('instagram.com')) {
      return (
        name: 'Instagram',
        brandColor: const Color(0xFFE1306C),
        icon: Icons.camera_alt_rounded,
      );
    } else if (host.contains('twitter.com') || host.contains('x.com')) {
      return (
        name: 'X / Twitter',
        brandColor: const Color(0xFF1DA1F2),
        icon: Icons.alternate_email_rounded,
      );
    } else if (host.contains('github.com')) {
      return (
        name: 'GitHub',
        brandColor: const Color(0xFF4A4A4A),
        icon: Icons.code_rounded,
      );
    } else if (host.contains('tiktok.com')) {
      return (
        name: 'TikTok',
        brandColor: const Color(0xFF00F2FE),
        icon: Icons.music_note_rounded,
      );
    } else if (host.contains('spotify.com')) {
      return (
        name: 'Spotify',
        brandColor: const Color(0xFF1DB954),
        icon: Icons.headphones_rounded,
      );
    } else if (host.contains('linkedin.com')) {
      return (
        name: 'LinkedIn',
        brandColor: const Color(0xFF0A66C2),
        icon: Icons.work_rounded,
      );
    } else if (host.contains('reddit.com')) {
      return (
        name: 'Reddit',
        brandColor: const Color(0xFFFF4500),
        icon: Icons.forum_rounded,
      );
    } else if (host.contains('drive.google.com') ||
        host.contains('docs.google.com')) {
      return (
        name: 'Google Drive',
        brandColor: const Color(0xFF34A853),
        icon: Icons.folder_shared_rounded,
      );
    }
    return (
      name: host.replaceFirst('www.', ''),
      brandColor: const Color(0xFF00A884),
      icon: Icons.language_rounded,
    );
  }

  ({String label, Color color, IconData icon}) _resolvePostTypeInfo(
    Map<String, dynamic> meta,
  ) {
    final rawType = (meta['post_type'] ?? meta['source_type'] ?? '')
        .toString()
        .toLowerCase();

    if (rawType.contains('bucket')) {
      return (
        label: 'BUCKET LIST',
        color: const Color(0xFFFFB300),
        icon: Icons.star_rounded,
      );
    } else if (rawType.contains('day_task') || rawType.contains('daily')) {
      return (
        label: 'DAILY TASK',
        color: const Color(0xFF00B4D8),
        icon: Icons.check_circle_outline_rounded,
      );
    } else if (rawType.contains('weekly') || rawType.contains('week_task')) {
      return (
        label: 'WEEKLY GOAL',
        color: const Color(0xFF7B2CBF),
        icon: Icons.calendar_view_week_rounded,
      );
    } else if (rawType.contains('long_goal') || rawType.contains('goal')) {
      return (
        label: 'LONG GOAL',
        color: const Color(0xFF9D4EDD),
        icon: Icons.flag_rounded,
      );
    } else if (rawType.contains('diary')) {
      return (
        label: 'DIARY',
        color: const Color(0xFFFF758F),
        icon: Icons.book_rounded,
      );
    } else if (rawType.contains('article')) {
      return (
        label: 'ARTICLE',
        color: const Color(0xFF2EC4B6),
        icon: Icons.article_rounded,
      );
    } else if (rawType.contains('video')) {
      return (
        label: 'VIDEO',
        color: const Color(0xFFFF6B6B),
        icon: Icons.play_circle_filled_rounded,
      );
    } else if (rawType.contains('poll')) {
      return (
        label: 'POLL',
        color: const Color(0xFF4895EF),
        icon: Icons.poll_rounded,
      );
    }
    return (
      label: 'POST',
      color: const Color(0xFF3D5AFE),
      icon: Icons.dynamic_feed_rounded,
    );
  }

  ({String label, String actionLabel, Color color, IconData icon})
  _resolveContentTypeInfo(SharedContentType? type) {
    switch (type) {
      case SharedContentType.dayTask:
        return (
          label: 'DAILY TASK',
          actionLabel: 'View Task ›',
          color: const Color(0xFF00B4D8),
          icon: Icons.check_circle_outline_rounded,
        );
      case SharedContentType.weeklyTask:
        return (
          label: 'WEEKLY TASK',
          actionLabel: 'View Task ›',
          color: const Color(0xFF7B2CBF),
          icon: Icons.view_week_rounded,
        );
      case SharedContentType.longGoal:
        return (
          label: 'LONG GOAL',
          actionLabel: 'View Goal ›',
          color: const Color(0xFFFF9F43),
          icon: Icons.flag_rounded,
        );
      case SharedContentType.bucketModel:
        return (
          label: 'BUCKET LIST',
          actionLabel: 'View Bucket ›',
          color: const Color(0xFF00BFA5),
          icon: Icons.inventory_2_rounded,
        );
      case SharedContentType.diaryEntry:
        return (
          label: 'DIARY ENTRY',
          actionLabel: 'View Diary ›',
          color: const Color(0xFFFF758F),
          icon: Icons.book_rounded,
        );
      case SharedContentType.profile:
        return (
          label: 'USER PROFILE',
          actionLabel: 'View Profile ›',
          color: const Color(0xFF7C4DFF),
          icon: Icons.person_rounded,
        );
      default:
        return (
          label: 'SHARED ITEM',
          actionLabel: 'View Item ›',
          color: const Color(0xFF00A884),
          icon: Icons.dashboard_customize_outlined,
        );
    }
  }

  Color _getPriorityColor(String priority) {
    switch (priority.toLowerCase()) {
      case 'high':
      case 'urgent':
        return Colors.redAccent;
      case 'medium':
        return Colors.amber;
      case 'low':
        return Colors.green;
      default:
        return Colors.blue;
    }
  }

  Color _getStatusColor(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('complete') || lower.contains('done')) {
      return const Color(0xFF00BFA5);
    } else if (lower.contains('progress')) {
      return Colors.blue;
    } else if (lower.contains('pending')) {
      return Colors.amber;
    }
    return Colors.grey;
  }

  String _formatStatus(String status) {
    return status.replaceAll('_', ' ').toUpperCase();
  }

  void _copyLink(String url) {
    HapticFeedback.lightImpact();
    Clipboard.setData(ClipboardData(text: url));
    AppSnackbar.success('Link Copied', description: 'URL copied to clipboard');
  }

  void _navigateToMessageInChat(String messageId) {
    HapticFeedback.lightImpact();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(messageId);
    } else {
      context.pushNamed(
        'chatConversationScreen',
        pathParameters: {'chatId': widget.chatId},
        extra: {'targetMessageId': messageId},
      );
    }
  }

  void _openPostInFeed(BuildContext context, ChatMessageModel item) {
    HapticFeedback.lightImpact();
    final meta = item.metadata;
    final postId = item.sharedContentId ?? meta['id'] as String? ?? '';
    final userId =
        meta['user_id'] as String? ??
        meta['userId'] as String? ??
        item.senderId;

    if (postId.isEmpty || userId.isEmpty) {
      AppSnackbar.warning(
        'Post unavailable',
        description: 'This post could not be loaded.',
      );
      return;
    }

    context.pushNamed(
      'userPostFeed',
      extra: {'userId': userId, 'initialPostId': postId},
    );
  }

  void _openContentDetail(BuildContext context, ChatMessageModel item) {
    HapticFeedback.lightImpact();
    final id = item.sharedContentId ?? item.metadata['id'] as String?;
    if (id == null || id.isEmpty) {
      AppSnackbar.warning(
        'Item unavailable',
        description: 'Unable to open this shared item.',
      );
      return;
    }

    switch (item.sharedContentType) {
      case SharedContentType.dayTask:
        context.pushNamed(
          'dayTaskDetailScreen',
          pathParameters: {'taskId': id},
        );
        break;
      case SharedContentType.weeklyTask:
        context.pushNamed(
          'weekTaskDetailScreen',
          pathParameters: {'taskId': id},
        );
        break;
      case SharedContentType.longGoal:
        context.pushNamed(
          'longGoalDetailScreen',
          pathParameters: {'goalId': id},
        );
        break;
      case SharedContentType.bucketModel:
        context.pushNamed(
          'bucketDetailScreen',
          pathParameters: {'bucketId': id},
        );
        break;
      case SharedContentType.diaryEntry:
        context.pushNamed(
          'diaryEntryDetailScreen',
          pathParameters: {'entryId': id},
        );
        break;
      case SharedContentType.profile:
        context.pushNamed(
          'otherUserProfileScreen',
          pathParameters: {'userId': id},
        );
        break;
      default:
        break;
    }
  }

  Future<void> _launchURL(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// AUDIO DOCUMENT CARD — Inline Audio Player for Docs & Voice Notes
// ─────────────────────────────────────────────────────────────────────────────

class _AudioDocCard extends StatefulWidget {
  final ChatMessageAttachmentModel attachment;
  final bool isDark;

  const _AudioDocCard({required this.attachment, required this.isDark});

  @override
  State<_AudioDocCard> createState() => _AudioDocCardState();
}

class _AudioDocCardState extends State<_AudioDocCard> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  PlayerState _playerState = PlayerState.stopped;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  StreamSubscription? _durationSub;
  StreamSubscription? _positionSub;
  StreamSubscription? _completeSub;
  StreamSubscription? _stateSub;

  @override
  void initState() {
    super.initState();
    _initAudio();
  }

  Future<void> _initAudio() async {
    try {
      _durationSub = _audioPlayer.onDurationChanged.listen((d) {
        if (mounted) setState(() => _duration = d);
      });
      _positionSub = _audioPlayer.onPositionChanged.listen((p) {
        if (mounted) setState(() => _position = p);
      });
      _completeSub = _audioPlayer.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _playerState = PlayerState.stopped;
            _position = Duration.zero;
          });
        }
      });
      _stateSub = _audioPlayer.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => _playerState = s);
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _durationSub?.cancel();
    _positionSub?.cancel();
    _completeSub?.cancel();
    _stateSub?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    HapticFeedback.lightImpact();
    if (_playerState == PlayerState.playing) {
      await _audioPlayer.pause();
    } else {
      try {
        String finalUrl = widget.attachment.url;
        final resolved = await UniversalMediaService().getValidSignedUrl(
          finalUrl,
        );
        if (resolved != null && resolved.isNotEmpty) {
          finalUrl = resolved;
        }
        final source = !finalUrl.startsWith('http')
            ? DeviceFileSource(finalUrl)
            : UrlSource(finalUrl);
        await _audioPlayer.play(source);
      } catch (e, s) {
        logE('Error playing audio', error: e, stackTrace: s);
      }
    }
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final isPlaying = _playerState == PlayerState.playing;
    final isDark = widget.isDark;
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    final displayDuration = _position > Duration.zero
        ? _formatDuration(_position)
        : (_duration > Duration.zero
              ? _formatDuration(_duration)
              : widget.attachment.formattedDuration);

    final title = widget.attachment.fileName?.isNotEmpty == true
        ? widget.attachment.fileName!
        : (widget.attachment.type == AttachmentType.voice
              ? 'Voice Note'
              : 'Audio File');

    final maxMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds.toDouble()
        : (widget.attachment.duration != null && widget.attachment.duration! > 0
              ? (widget.attachment.duration! * 1000).toDouble()
              : 1.0);
    final currentMs = _position.inMilliseconds.toDouble().clamp(0.0, maxMs);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            GestureDetector(
              onTap: _togglePlay,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Icon(
                    isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: primary,
                    size: 26,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          widget.attachment.type == AttachmentType.voice
                              ? 'VOICE'
                              : 'AUDIO',
                          style: TextStyle(
                            color: primary,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 3,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 10,
                            ),
                            activeTrackColor: primary,
                            inactiveTrackColor: isDark
                                ? Colors.white24
                                : Colors.black12,
                            thumbColor: primary,
                          ),
                          child: Slider(
                            value: currentMs,
                            max: maxMs,
                            onChanged: (val) {
                              _audioPlayer.seek(
                                Duration(milliseconds: val.toInt()),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        displayDuration,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      '${ChatFileUtils.formatFileSize(widget.attachment.fileSize)} • ${ChatDateUtils.formatRelativeTime(widget.attachment.createdAt)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white38 : Colors.black38,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
