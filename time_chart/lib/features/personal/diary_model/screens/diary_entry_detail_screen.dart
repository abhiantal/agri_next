import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/share_info_section.dart';
import '../../shared_widgets/helper_widgets/futuristic_detail_card.dart';
// lib/features/personal/diary_model/create_post_screens/diary_entry_detail_screen.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import '../../../../media_utility/media_display.dart';
import '../../../../media_utility/universal_media_service.dart';
import '../providers/diary_provider.dart';
import '../repositories/diary_repository.dart';
import '../models/diary_entry_model.dart';
import 'package:time_chart/features/personal/diary_model/screens/diary_options_menu.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/social_info_section.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/quality_tier_banner.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_visibility_toggle.dart';
import 'package:time_chart/features/personal/shared_widgets/helper_widgets/section_view_data.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/feedback_note_document_card.dart';
import 'package:time_chart/features/personal/shared_widgets/personal_widgets/study_note_read_only_viewer.dart';
import '../../../../../widgets/circular_progress_indicator.dart';
import '../../../../../widgets/bar_progress_indicator.dart';
import 'package:time_chart/ai_services/features/personal/diary_ai_service.dart';
import '../../../../../subscription/services/entitlement_guard.dart';

/// An elegant, clean historic chronicle screen for reviewing journal entries,
/// work moments, reflections, and productivity history.
class DiaryEntryDetailScreen extends StatefulWidget {
  final String entryId;
  final DiaryEntryModel? entry;

  const DiaryEntryDetailScreen({super.key, required this.entryId, this.entry});

  @override
  State<DiaryEntryDetailScreen> createState() => _DiaryEntryDetailScreenState();
}

class _DiaryEntryDetailScreenState extends State<DiaryEntryDetailScreen>
    with TickerProviderStateMixin {
  final _diaryRepo = DiaryRepository();
  final _mediaService = UniversalMediaService();

  DiaryEntryModel? _entry;
  bool _isLoading = true;

  // Media related state
  List<EnhancedMediaFile> _mediaFiles = [];
  bool _isLoadingMedia = false;

  // Chat share state
  int _chatShareCount = 0;

  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    logI('📖 Initializing DiaryEntryDetailScreen for entry: ${widget.entryId}');

    _initAnimations();
    _tabController = TabController(length: 4, vsync: this);

    if (widget.entry != null) {
      _entry = widget.entry;
      _isLoading = false;
      if (_entry!.hasAttachments && _entry!.attachments != null) {
        _mediaFiles = _entry!.attachments!.map((e) => e.toMediaFile()).toList();
      }
      _fadeController.forward();
      _slideController.forward();
      _loadMediaFiles();
      _loadChatShares();
    } else {
      _loadEntry();
    }
  }

  Future<void> _loadChatShares() async {
    if (_entry == null) return;
    try {
      final chatShareCount = await context
          .read<ChatMessageProvider>()
          .getShareCountForSharedContent(_entry!.id);
      if (mounted && chatShareCount > 0) {
        setState(() {
          _chatShareCount = chatShareCount;
        });
      }
    } catch (_) {}
  }

  String? get _tryCurrentUserId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _fadeController.value = 1.0;
      _slideController.value = 1.0;
    }
  }

  void _initAnimations() {
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    _slideController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.05), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );
  }

  Future<void> _loadEntry() async {
    try {
      logD('Loading entry: ${widget.entryId}');
      final provider = context.read<DiaryProvider>();
      DiaryEntryModel? entry;

      try {
        entry = provider.entries.firstWhere((e) => e.id == widget.entryId);
      } catch (_) {
        entry = await _diaryRepo.getEntryById(widget.entryId);
      }

      if (mounted) {
        setState(() {
          _entry = entry;
          _isLoading = false;
        });

        if (entry != null) {
          if (entry.hasAttachments &&
              entry.attachments != null &&
              _mediaFiles.isEmpty) {
            _mediaFiles = entry.attachments!
                .map((e) => e.toMediaFile())
                .toList();
          }
          _fadeController.forward();
          _slideController.forward();
          _loadMediaFiles();
          _loadChatShares();
          logI('✅ Entry loaded successfully');
        } else {
          logW('⚠️ Entry not found');
        }
      }
    } catch (e, stackTrace) {
      logE('❌ Error loading entry', error: e, stackTrace: stackTrace);
      if (mounted) {
        setState(() => _isLoading = false);
        AppSnackbar.error('Failed to load entry');
      }
    }
  }

  Future<void> _loadMediaFiles() async {
    if (_entry == null) return;

    if (!_entry!.hasAttachments ||
        _entry!.attachments == null ||
        _entry!.attachments!.isEmpty) {
      if (mounted && _mediaFiles.isNotEmpty) {
        setState(() => _mediaFiles = []);
      }
      return;
    }

    setState(() => _isLoadingMedia = true);

    try {
      final List<EnhancedMediaFile> loadedFiles = [];

      for (int i = 0; i < _entry!.attachments!.length; i++) {
        final attachment = _entry!.attachments![i];

        // Resolve URL using UniversalMediaService for diaryMedia (or notesMedia for attached Study Notes)
        final effectiveBucket = StudyNoteMediaHelper.resolveEffectiveBucket(
          attachment.url,
          MediaBucket.diaryMedia,
        )!;
        String? resolvedUrl;
        try {
          resolvedUrl = await _mediaService.resolveUrl(
            attachment.url,
            effectiveBucket,
          );
        } catch (e) {
          logW(
            '⚠️ Failed to resolve diary media URL: ${attachment.url}, error: $e',
          );
        }

        final isLocal =
            resolvedUrl != null &&
            (resolvedUrl.startsWith('/') ||
                resolvedUrl.startsWith('file://') ||
                resolvedUrl.contains(':\\'));

        MediaFileType mediaType;
        switch (attachment.type.toLowerCase()) {
          case 'image':
            mediaType = MediaFileType.image;
            break;
          case 'video':
            mediaType = MediaFileType.video;
            break;
          case 'audio':
            mediaType = MediaFileType.audio;
            break;
          case 'document':
          case 'pdf':
          case 'note':
            mediaType = MediaFileType.document;
            break;
          default:
            mediaType = EnhancedMediaFile.detectMediaType(attachment.url);
        }
        if (StudyNoteMediaHelper.isStudyNotePdf(attachment.url)) {
          mediaType = MediaFileType.document;
        }

        loadedFiles.add(
          EnhancedMediaFile(
            id: '${_entry!.id}_media_${attachment.url}_$i',
            url: (mediaType == MediaFileType.document &&
                    resolvedUrl == null)
                ? attachment.url
                : (resolvedUrl ?? attachment.url),
            type: mediaType,
            fileName: p.basename(attachment.url),
            isLocal: isLocal,
          ),
        );
      }

      if (mounted) {
        setState(() {
          _mediaFiles = loadedFiles;
          _isLoadingMedia = false;
        });
      }
    } catch (e, stackTrace) {
      logE('❌ Error loading media files', error: e, stackTrace: stackTrace);
      if (mounted) {
        final fallbackFiles = _entry!.attachments!
            .map((e) => e.toMediaFile())
            .toList();
        setState(() {
          _mediaFiles = fallbackFiles;
          _isLoadingMedia = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_entry != null) {
      final provider = context.watch<DiaryProvider>();
      try {
        final updatedEntry = provider.entries.firstWhere(
          (e) => e.id == _entry!.id,
        );
        if (_entry != updatedEntry) {
          final prevCount = _entry?.attachments?.length ?? 0;
          _entry = updatedEntry;
          final newCount = updatedEntry.attachments?.length ?? 0;
          if (newCount != prevCount || (_mediaFiles.isEmpty && newCount > 0)) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _loadMediaFiles();
            });
          }
        }
      } catch (_) {}
    }
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: _entry != null
          ? _buildAppBar(theme, isDark)
          : AppBar(
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  final router = GoRouter.maybeOf(context);
                  if (router?.canPop() ?? false) {
                    context.pop();
                  } else if (router != null) {
                    context.goNamed('diaryDashboardScreen');
                  } else {
                    Navigator.of(context).maybePop();
                  }
                },
              ),
            ),
      body: _isLoading
          ? const Center(child: FuturisticLoadingIndicator())
          : _entry == null
          ? _buildNotFoundView(theme)
          : _buildDetailView(theme, isDark),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme, bool isDark) {
    final gradient = CardColorHelper.getDynamicGradient(
      context,
      recordId: _entry!.id,
      priority: _entry!.mood?.label,
      status: 'completed',
      progress: _calculateCompletionProgress(),
      rating: null,
      createdAt: null,
      dueDate: null,
    );

    final formattedDate = DateFormat('MMMM d, yyyy').format(_entry!.entryDate);

    return AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 75,
      centerTitle: false,
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _entry!.title?.isNotEmpty == true
                ? _entry!.title!
                : 'Chronicle Entry',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 17,
              color: Colors.white,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.history_edu, size: 11, color: Colors.white70),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  formattedDate,
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.white.withValues(alpha: 0.85),
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.4,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
      flexibleSpace: Container(decoration: BoxDecoration(gradient: gradient)),
      iconTheme: const IconThemeData(color: Colors.white),
      actions: [
        if (_tryCurrentUserId == _entry!.userId)
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            onPressed: () {
              if (_entry != null) {
                showDiaryOptionsMenu(
                  context,
                  _entry!,
                  onStateChanged: () => _loadEntry(),
                );
              }
            },
            tooltip: 'Entry Actions',
          ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withValues(alpha: 0.5),
          indicator: const UnderlineTabIndicator(
            borderSide: BorderSide(color: Colors.white, width: 3),
          ),
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
          unselectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
          tabs: const [
            Tab(
              height: 46,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_stories_rounded, size: 16),
                  SizedBox(width: 8),
                  Text('Chronicle'),
                ],
              ),
            ),
            Tab(
              height: 46,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.psychology_rounded, size: 16),
                  SizedBox(width: 8),
                  Text('AI Insights'),
                ],
              ),
            ),
            Tab(
              height: 46,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.hub_rounded, size: 16),
                  SizedBox(width: 8),
                  Text('Work & Milestones'),
                ],
              ),
            ),
            Tab(
              height: 46,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.share_rounded, size: 16),
                  SizedBox(width: 8),
                  Text('Social'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailView(ThemeData theme, bool isDark) {
    final authUserId = _tryCurrentUserId;
    final isOwner = _entry!.userId == authUserId;
    final v =
        _entry!.socialInfo?.visibilitySettings ??
        const SectionVisibilitySettings();
    final accent = theme.colorScheme.primary;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: TabBarView(
          controller: _tabController,
          children: [
            (!isOwner && !v.showOverview)
                ? LockedSectionPlaceholder(
                    sectionName: 'Chronicle',
                    icon: Icons.history_edu_rounded,
                    accent: accent,
                  )
                : _buildChronicleTab(theme, isDark),
            (!isOwner && !v.showAiInsights)
                ? LockedSectionPlaceholder(
                    sectionName: 'AI Insights',
                    icon: Icons.psychology_rounded,
                    accent: accent,
                  )
                : _buildInsightsTab(theme, isDark),
            (!isOwner && !v.showMetadata && !v.showRewards)
                ? LockedSectionPlaceholder(
                    sectionName: 'Work & Milestones',
                    icon: Icons.hub_rounded,
                    accent: accent,
                  )
                : _buildWorkAndMilestonesTab(theme, isDark),
            (!isOwner && !v.showSocialInfo)
                ? LockedSectionPlaceholder(
                    sectionName: 'Social Info',
                    icon: Icons.public_rounded,
                    accent: accent,
                  )
                : _buildSocialTab(theme, isDark, isOwner),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // TAB 1: CHRONICLE (THE CORE HISTORIC WRITING & MOMENT)
  // ============================================================

  Widget _buildChronicleTab(ThemeData theme, bool isDark) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildHistoricHeaderBanner(theme, isDark),
              if ((_entry!.metadata?.submissionQuality ?? '').isNotEmpty) ...[
                const SizedBox(height: 16),
                QualityTierBanner(
                  quality: _entry!.metadata!.submissionQuality!,
                ),
              ],
              const SizedBox(height: 16),
              if (_entry!.hasMood) ...[
                _buildMoodAtmosphereCard(theme, isDark),
                const SizedBox(height: 16),
              ],
              _buildHistoricWritingSection(theme, isDark),
              const SizedBox(height: 16),
              if (_entry!.hasAttachments) ...[
                _buildCapturedMomentsGallery(theme, isDark),
                const SizedBox(height: 16),
              ],
              if (_entry!.hasQnA) ...[
                _buildReflectionsSection(theme, isDark),
                const SizedBox(height: 16),
              ],
              const SizedBox(height: 60),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoricHeaderBanner(ThemeData theme, bool isDark) {
    final entryDate = _entry!.entryDate;
    final weekdayName = DateFormat('EEEE').format(entryDate).toUpperCase();
    final dayNum = DateFormat('dd').format(entryDate);
    final monthYear = DateFormat('MMMM yyyy').format(entryDate).toUpperCase();
    final timeStr = DateFormat('h:mm a').format(_entry!.createdAt.toLocal());

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.2)
                : Colors.blueGrey.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Date stamp badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      weekdayName.substring(0, 3),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      dayNum,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: theme.colorScheme.primary,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'HISTORIC RECORD',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.amber.shade700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      monthYear,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.6,
                        color: isDark
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                  ],
                ),
              ),
              // Completion circular meter
              Column(
                children: [
                  AdvancedProgressIndicator(
                    progress: _calculateCompletionProgress() / 100,
                    size: 46,
                    strokeWidth: 4,
                    shape: ProgressShape.circular,
                    labelStyle: ProgressLabelStyle.percentage,
                    animated:
                        !(MediaQuery.maybeDisableAnimationsOf(context) ??
                            false),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Archived',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, thickness: 1),
          const SizedBox(height: 14),
          // Metric Quick Pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildQuickPill(
                  icon: Icons.text_snippet_rounded,
                  label: '${_entry!.wordCount} Words',
                  color: Colors.blue,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _buildQuickPill(
                  icon: Icons.help_outline_rounded,
                  label:
                      '${_entry!.shotQna?.where((q) => q.isAnswered).length ?? 0}/${_entry!.shotQna?.length ?? 0} Reflections',
                  color: Colors.purple,
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _buildQuickPill(
                  icon: Icons.attach_file_rounded,
                  label: '${_entry!.attachments?.length ?? 0} Proofs',
                  color: Colors.teal,
                  isDark: isDark,
                ),
                if (_entry!.linkedItems?.totalCount != null &&
                    _entry!.linkedItems!.totalCount > 0) ...[
                  const SizedBox(width: 8),
                  _buildQuickPill(
                    icon: Icons.hub_rounded,
                    label: '${_entry!.linkedItems!.totalCount} Work Links',
                    color: Colors.orange,
                    isDark: isDark,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      _tabController.animateTo(2);
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickPill({
    required IconData icon,
    required String label,
    required MaterialColor color,
    required bool isDark,
    VoidCallback? onTap,
  }) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.3 : 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color.shade600),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? color.shade300 : color.shade700,
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: pill,
        ),
      );
    }
    return pill;
  }

  Widget _buildMoodAtmosphereCard(ThemeData theme, bool isDark) {
    final mood = _entry!.mood!;
    final moodColors = _getMoodColors(mood.label);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: moodColors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: moodColors[0].withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Center(
              child: Text(
                mood.emoji ?? '✨',
                style: const TextStyle(fontSize: 28),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        mood.label ?? 'Balanced',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? const Color(0xFFF1F5F9)
                              : const Color(0xFF1E293B),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${mood.rating}/10 Energy',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: moodColors[1],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                CustomProgressIndicator(
                  progress: (mood.rating / 10).clamp(0.0, 1.0),
                  progressBarName: '',
                  progressColor: moodColors[0],
                  backgroundColor: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                  baseHeight: 6,
                  progressLabelDisplay: ProgressLabelDisplay.none,
                  borderRadius: 4,
                  padding: EdgeInsets.zero,
                  margin: EdgeInsets.zero,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoricWritingSection(ThemeData theme, bool isDark) {
    final content = _entry!.content;
    final hasContent =
        content != null && content.feedbackText.trim().isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.2)
                : Colors.blueGrey.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                  : const Color(0xFFF8FAFC),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(15),
              ),
              border: Border(
                bottom: BorderSide(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.menu_book_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'MOMENT LOG & NARRATIVE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
                if (hasContent)
                  Text(
                    '${content.feedbackText.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length} Words',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
              ],
            ),
          ),

          // Main Narrative Body
          Padding(
            padding: const EdgeInsets.all(20),
            child: hasContent
                ? SelectableText(
                    content.feedbackText,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.75,
                      letterSpacing: 0.2,
                      color: isDark
                          ? const Color(0xFFE2E8F0)
                          : const Color(0xFF1E293B),
                      fontWeight: FontWeight.w400,
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No written narrative recorded for this entry.',
                        style: TextStyle(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: isDark
                              ? const Color(0xFF64748B)
                              : const Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ),
          ),

          // Key Learnings & Breakthroughs
          if (content != null && content.keyLearnings.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: FuturisticDetailCard(
                label: 'Key Learnings & Breakthroughs',
                items: content.keyLearnings,
                icon: Icons.lightbulb_rounded,
                accent: Colors.green,
              ),
            ),

          // Challenges Navigated
          if (content != null && content.challengesFaced.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: FuturisticDetailCard(
                label: 'Challenges Navigated',
                items: content.challengesFaced,
                icon: Icons.flag_rounded,
                accent: Colors.orange,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCapturedMomentsGallery(ThemeData theme, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.teal.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.photo_library_rounded,
                  size: 18,
                  color: Colors.teal,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Captured Evidence & Moments',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    Text(
                      '${_entry!.attachments?.length ?? 0} visual record${(_entry!.attachments?.length ?? 0) != 1 ? 's' : ''}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Builder(
            builder: (context) {
              final effectiveMediaFiles = _mediaFiles.isNotEmpty
                  ? _mediaFiles
                  : (_entry!.attachments
                            ?.map((e) => e.toMediaFile())
                            .toList() ??
                        []);

              if (_isLoadingMedia && effectiveMediaFiles.isEmpty) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: FuturisticLoadingIndicator(strokeWidth: 2),
                  ),
                );
              }

              if (effectiveMediaFiles.isNotEmpty) {
                final studyNoteFiles = effectiveMediaFiles
                    .where(
                      (m) =>
                          m.type == MediaFileType.document ||
                          StudyNoteMediaHelper.isStudyNotePdf(m.url),
                    )
                    .toList();
                final visualMediaFiles = effectiveMediaFiles
                    .where(
                      (m) =>
                          m.type != MediaFileType.document &&
                          !StudyNoteMediaHelper.isStudyNotePdf(m.url),
                    )
                    .toList();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ...studyNoteFiles.map(
                      (noteFile) => FeedbackNoteDocumentCard(
                        documentUrl: noteFile.url,
                        isReadOnly: true,
                      ),
                    ),
                    if (studyNoteFiles.isNotEmpty &&
                        visualMediaFiles.isNotEmpty)
                      const SizedBox(height: 10),
                    if (visualMediaFiles.isNotEmpty)
                      EnhancedMediaDisplay(
                        mediaFiles: visualMediaFiles,
                        config: MediaDisplayConfig(
                          layoutMode: visualMediaFiles.length == 1
                              ? MediaLayoutMode.single
                              : visualMediaFiles.length <= 4
                              ? MediaLayoutMode.grid
                              : MediaLayoutMode.masonry,
                          mediaBucket: MediaBucket.diaryMedia,
                          borderRadius: 12,
                          spacing: 8,
                          showFileName: false,
                          showFileSize: false,
                          showDate: false,
                          allowDelete: false,
                          allowFullScreen: true,
                          gridColumns: visualMediaFiles.length == 1 ? 1 : 2,
                          maxHeight: visualMediaFiles.length == 1 ? 260 : 360,
                        ),
                        emptyMessage: 'No media files',
                      ),
                  ],
                );
              }

              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No media attachments present.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? const Color(0xFF64748B)
                          : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildReflectionsSection(ThemeData theme, bool isDark) {
    final qnas = _entry!.shotQna ?? [];

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.purple.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.forum_rounded,
                  size: 18,
                  color: Colors.purple,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Daily Reflection Dialogues',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF1E293B),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.purple.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${qnas.where((q) => q.isAnswered).length}/${qnas.length} Answered',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.purple.shade400,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...qnas.asMap().entries.map((item) {
            final idx = item.key + 1;
            final qna = item.value;
            return _buildHistoricQnAItem(idx, qna, isDark);
          }),
        ],
      ),
    );
  }

  Widget _buildHistoricQnAItem(int idx, DiaryQnA qna, bool isDark) {
    final hasAnswer = qna.isAnswered;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasAnswer
            ? (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC))
            : (isDark
                  ? const Color(0xFF1E293B).withValues(alpha: 0.5)
                  : const Color(0xFFFAFAFA)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasAnswer
              ? (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))
              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: hasAnswer
                      ? Colors.purple.withValues(alpha: 0.2)
                      : (isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0)),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Q$idx',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: hasAnswer
                        ? Colors.purple.shade400
                        : (isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  qna.question,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF1E293B),
                    height: 1.4,
                  ),
                ),
              ),
              if (hasAnswer)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: Colors.green,
                ),
            ],
          ),
          if (hasAnswer) ...[
            const SizedBox(height: 6),
            FuturisticDetailCard(
              label: 'Reflection Note',
              content: qna.answer,
              icon: Icons.edit_note_rounded,
              accent: Theme.of(context).colorScheme.primary,
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 32),
              child: Text(
                'No answer recorded for this reflection.',
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: isDark
                      ? const Color(0xFF64748B)
                      : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // TAB 2: AI INSIGHTS & STRATEGIC AUDIT (NOVA AI COACH)
  // ============================================================

  Widget _buildInsightsTab(ThemeData theme, bool isDark) {
    final aiSummary = _entry!.aiSummary;
    final insights = _entry!.insights;

    return ListenableBuilder(
      listenable: DiaryAIService(),
      builder: (context, _) {
        final isGenerating = DiaryAIService().isGeneratingInsights;
        final ent = EntitlementGuard.getEntitlements(context);

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (aiSummary != null && aiSummary.isNotEmpty) ...[
                    _buildArchivalAISummaryCard(aiSummary, isDark),
                    const SizedBox(height: 16),
                  ],
                  if (!ent.hasDiaryVoiceOrAi) ...[
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 24),
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? [
                                  const Color(0xFF1E1B4B),
                                  const Color(0xFF0F172A),
                                ]
                              : [const Color(0xFFEEF2FF), Colors.white],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(
                            0xFF818CF8,
                          ).withValues(alpha: 0.35),
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(
                                0xFF6366F1,
                              ).withValues(alpha: 0.15),
                            ),
                            child: const Icon(
                              Icons.psychology_rounded,
                              size: 38,
                              color: Color(0xFF818CF8),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'AI Psychological Insights',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Automated emotional tone, strengths analysis, cognitive growth areas, and Nova coach recommendations require Ultimate Elite.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () {
                              EntitlementGuard.canAccessDiaryVoiceOrAi(
                                context: context,
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF6366F1),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.lock_open_rounded, size: 18),
                            label: const Text(
                              'Unlock AI Reflection',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (insights != null) ...[
                    _buildDetailedAIAnalysisCard(insights, isDark),
                  ] else if (isGenerating) ...[
                    // Generating state
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          const FuturisticLoadingIndicator(radius: 24),
                          const SizedBox(height: 20),
                          Text(
                            'NOVA is analysing your entry…',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Building insights, strengths & recommendations',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark
                                  ? const Color(0xFF475569)
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Generation hasn't started yet — manual button
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 40),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.psychology_rounded,
                            size: 44,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No AI Analysis Yet',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'AI insights, emotional analysis, and recommendations are generated automatically upon entry submission.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 60),
                ]),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildArchivalAISummaryCard(String summary, bool isDark) {
    final updatedTime = _entry?.updatedAt != null
        ? DateFormat('MMM d, h:mm a').format(_entry!.updatedAt)
        : null;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.blue.withValues(alpha: isDark ? 0.3 : 0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.blue.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF3B82F6), Color(0xFF8B5CF6)],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.auto_awesome,
                  size: 18,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NOVA Strategic Synthesis',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    if (updatedTime != null)
                      Text(
                        'Generated $updatedTime',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SelectableText(
            summary,
            style: TextStyle(
              fontSize: 15,
              height: 1.7,
              letterSpacing: 0.2,
              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailedAIAnalysisCard(DiaryInsights insights, bool isDark) {
    return Column(
      children: [
        // 1. Sentiment Card
        if (insights.sentiment != null) ...[
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Psychological Valence & Tone',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    if (insights.sentiment!.overallTone != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.purple.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          insights.sentiment!.overallTone!.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.purple.shade400,
                          ),
                        ),
                      ),
                  ],
                ),
                if (insights.sentiment!.emotionalKeywords != null &&
                    insights.sentiment!.emotionalKeywords!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: insights.sentiment!.emotionalKeywords!.map((kw) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Text(
                          kw,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? const Color(0xFFCBD5E1)
                                : const Color(0xFF475569),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // 2. Achievements & Milestones
        if (insights.achievementsMentioned != null &&
            insights.achievementsMentioned!.isNotEmpty) ...[
          _buildInsightBulletBlock(
            title: 'Achievements & Milestones',
            icon: Icons.emoji_events_rounded,
            iconColor: Colors.amber.shade600,
            bullets: insights.achievementsMentioned!,
            isDark: isDark,
          ),
          const SizedBox(height: 16),
        ],

        // 3. Demonstrated Strengths
        if (insights.strengths != null && insights.strengths!.isNotEmpty) ...[
          _buildInsightBulletBlock(
            title: 'Demonstrated Strengths',
            icon: Icons.star_rounded,
            iconColor: Colors.amber,
            bullets: insights.strengths!,
            isDark: isDark,
          ),
          const SizedBox(height: 16),
        ],

        // 4. Areas For Improvement
        if (insights.areasForImprovement != null &&
            insights.areasForImprovement!.isNotEmpty) ...[
          _buildInsightBulletBlock(
            title: 'Opportunities for Refinement',
            icon: Icons.auto_graph_rounded,
            iconColor: Colors.teal,
            bullets: insights.areasForImprovement!,
            isDark: isDark,
          ),
          const SizedBox(height: 16),
        ],

        // 5. Growth Recommendations
        if (insights.recommendations != null &&
            insights.recommendations!.isNotEmpty) ...[
          _buildInsightBulletBlock(
            title: 'Strategic Growth Recommendations',
            icon: Icons.trending_up_rounded,
            iconColor: Colors.blue,
            bullets: insights.recommendations!,
            isDark: isDark,
          ),
          const SizedBox(height: 16),
        ],

        // 6. Goal Alignment
        if (insights.goalAlignment != null &&
            insights.goalAlignment!.isNotEmpty) ...[
          _buildGoalAlignmentCard(insights.goalAlignment!, isDark),
          const SizedBox(height: 16),
        ],

        // 7. Streak Context
        if (insights.streakContext != null) ...[
          _buildStreakContextCard(insights.streakContext!, isDark),
          const SizedBox(height: 16),
        ],

        // 8. Identified Patterns
        if (insights.patterns != null) ...[
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Archival Behavioral Patterns',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 12),
                if (insights.patterns!.recurringTheme != null)
                  _buildPatternRow(
                    'Recurring Theme',
                    insights.patterns!.recurringTheme!,
                    isDark,
                  ),
                if (insights.patterns!.writingStyle != null)
                  _buildPatternRow(
                    'Writing Persona',
                    insights.patterns!.writingStyle!,
                    isDark,
                  ),
                if (insights.patterns!.comparedToRecentEntries != null)
                  _buildPatternRow(
                    'Trajectory',
                    insights.patterns!.comparedToRecentEntries!,
                    isDark,
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildGoalAlignmentCard(List<GoalAlignment> alignments, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.track_changes_rounded,
                size: 18,
                color: Colors.teal,
              ),
              const SizedBox(width: 8),
              Text(
                'Goal Alignment & Impact',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: isDark
                      ? const Color(0xFFF1F5F9)
                      : const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...alignments.map((g) {
            Color badgeColor;
            final rel = (g.relevance ?? '').toLowerCase();
            if (rel == 'high') {
              badgeColor = Colors.green;
            } else if (rel == 'medium') {
              badgeColor = Colors.amber;
            } else {
              badgeColor = Colors.grey;
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          g.goalTitle ?? 'Goal',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          (g.relevance ?? 'aligned').toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (g.note != null && g.note!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      g.note!,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildStreakContextCard(StreakContext streak, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF312E81), const Color(0xFF1E1B4B)]
              : [const Color(0xFFEEF2FF), const Color(0xFFE0E7FF)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF4338CA) : const Color(0xFFC7D2FE),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.local_fire_department_rounded,
              color: Colors.orange,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (streak.currentStreakDays != null)
                  Text(
                    '${streak.currentStreakDays} Day Streak Momentum',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                    ),
                  ),
                if (streak.note != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    streak.note!,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF4338CA),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightBulletBlock({
    required String title,
    required IconData icon,
    required Color iconColor,
    required List<String> bullets,
    required bool isDark,
  }) {
    return FuturisticDetailCard(
      label: title,
      items: bullets,
      icon: icon,
      accent: iconColor,
    );
  }

  Widget _buildPatternRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: isDark
                    ? const Color(0xFFF1F5F9)
                    : const Color(0xFF1E293B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 3: WORK HISTORY LINKS (GOALS, DAY & WEEK TASKS, BUCKET)
  // ============================================================

  Widget _buildWorkAndMilestonesTab(ThemeData theme, bool isDark) {
    final linkedItems = _entry!.linkedItems;
    final hasLinks = linkedItems != null && linkedItems.hasLinks;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              if (hasLinks) ...[
                if (linkedItems.longGoals.isNotEmpty)
                  _buildWorkCategoryBlock(
                    'Long-Term Strategic Goals',
                    Icons.flag_rounded,
                    Colors.purple,
                    linkedItems.longGoals,
                    isDark,
                    onItemTap: (item) {
                      context.pushNamed(
                        'longGoalDetailScreen',
                        pathParameters: {'goalId': item.id},
                      );
                    },
                  ),
                if (linkedItems.dayTasks.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _buildWorkCategoryBlock(
                    'Daily Tasks Completed',
                    Icons.task_alt_rounded,
                    Colors.blue,
                    linkedItems.dayTasks,
                    isDark,
                    onItemTap: (item) {
                      context.pushNamed(
                        'dayTaskDetailScreen',
                        pathParameters: {'taskId': item.id},
                      );
                    },
                  ),
                ],
                if (linkedItems.weeklyTasks.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _buildWorkCategoryBlock(
                    'Weekly Disciplines',
                    Icons.date_range_rounded,
                    Colors.green,
                    linkedItems.weeklyTasks,
                    isDark,
                    onItemTap: (item) {
                      context.pushNamed(
                        'weekTaskDetailScreen',
                        pathParameters: {'taskId': item.id},
                      );
                    },
                  ),
                ],
                if (linkedItems.bucketItems.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _buildWorkCategoryBlock(
                    'Bucket Milestones',
                    Icons.stars_rounded,
                    Colors.amber,
                    linkedItems.bucketItems,
                    isDark,
                    onItemTap: (item) {
                      context.pushNamed(
                        'bucketDetailScreen',
                        pathParameters: {'bucketId': item.id},
                      );
                    },
                  ),
                ],
                const SizedBox(height: 16),
              ] else ...[
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.hub_outlined,
                          size: 48,
                          color: isDark
                              ? const Color(0xFF475569)
                              : const Color(0xFFCBD5E1),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No work items or goals linked to this chronicle.',
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if ((_entry!.metadata?.submissionQuality ?? '').isNotEmpty) ...[
                QualityTierBanner(
                  quality: _entry!.metadata!.submissionQuality!,
                ),
                const SizedBox(height: 16),
              ],
              if (_entry!.metadata != null) ...[
                Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.military_tech_rounded,
                            color: Colors.amber.shade600,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Performance & Reward Metrics',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? const Color(0xFFF1F5F9)
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _buildArchivalRow(
                        Icons.stars_rounded,
                        'Points Earned',
                        '+${_entry!.metadata!.pointsEarned} PTS',
                        isDark,
                      ),
                      _buildArchivalRow(
                        Icons.stacked_line_chart_rounded,
                        'Consistency Score',
                        () {
                          final raw = _entry!.metadata!.consistencyScore;
                          final pct = (raw > 0 && raw <= 1.0)
                              ? raw * 100.0
                              : raw;
                          return '${pct.clamp(0.0, 100.0).toStringAsFixed(0)}%';
                        }(),
                        isDark,
                      ),
                      _buildArchivalRow(
                        Icons.grade_rounded,
                        'Quality Rating',
                        '${_entry!.metadata!.rating.toStringAsFixed(1)} ★',
                        isDark,
                      ),
                      if (_entry!.metadata!.hasReward)
                        _buildArchivalRow(
                          Icons.workspace_premium_rounded,
                          'Reward Badge',
                          _entry!.metadata!.rewardDisplayName.isNotEmpty
                              ? _entry!.metadata!.rewardDisplayName
                              : _entry!.metadata!.tagName,
                          isDark,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Archival Record Details',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _buildArchivalRow(
                      Icons.fingerprint_rounded,
                      'Chronicle ID',
                      _entry!.id,
                      isDark,
                    ),
                    _buildArchivalRow(
                      Icons.event_available_rounded,
                      'Entry Date',
                      DateFormat(
                        'EEEE, MMMM d, yyyy',
                      ).format(_entry!.entryDate),
                      isDark,
                    ),
                    _buildArchivalRow(
                      Icons.schedule_rounded,
                      'Created Timestamp',
                      DateFormat(
                        'h:mm a • MMM d, yyyy',
                      ).format(_entry!.createdAt.toLocal()),
                      isDark,
                    ),
                    _buildArchivalRow(
                      Icons.update_rounded,
                      'Last Synchronized',
                      DateFormat(
                        'h:mm a • MMM d, yyyy',
                      ).format(_entry!.updatedAt.toLocal()),
                      isDark,
                    ),
                    _buildArchivalRow(
                      Icons.format_list_numbered_rounded,
                      'Total Words Recorded',
                      '${_entry!.wordCount} words',
                      isDark,
                    ),
                    _buildArchivalRow(
                      Icons.lock_clock_rounded,
                      'Storage Status',
                      _entry!.id.isNotEmpty ? 'Archived Record' : 'Draft',
                      isDark,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 60),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildWorkCategoryBlock(
    String title,
    IconData icon,
    MaterialColor color,
    List<LinkedItem> items,
    bool isDark, {
    void Function(LinkedItem item)? onItemTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color.shade600),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFF1E293B),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${items.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: color.shade400,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items.map((item) {
              final displayText =
                  (item.title != null && item.title!.trim().isNotEmpty)
                  ? item.title!.trim()
                  : (item.id.length > 8 ? item.id.substring(0, 8) : item.id);

              return Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    if (onItemTap != null) {
                      onItemTap(item);
                    }
                  },
                  borderRadius: BorderRadius.circular(10),
                  splashColor: color.withValues(alpha: 0.2),
                  highlightColor: color.withValues(alpha: 0.1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: isDark ? 0.12 : 0.07),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: color.withValues(alpha: isDark ? 0.35 : 0.25),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 14, color: color.shade600),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            displayText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFFF1F5F9)
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 10,
                          color: color.shade600.withValues(alpha: 0.8),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildArchivalRow(
    IconData icon,
    String label,
    String value,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(
            icon,
            size: 16,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFFF1F5F9)
                    : const Color(0xFF1E293B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TAB 5: SOCIAL & COMMUNITY
  // ============================================================

  Widget _buildSocialTab(ThemeData theme, bool isDark, bool isOwner) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildSocialAndShareSection(context, isDark, isOwner),
              const SizedBox(height: 60),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildSocialAndShareSection(
    BuildContext context,
    bool isDark,
    bool isOwner,
  ) {
    final si = _entry!.socialInfo ?? const DiarySocialInfo();
    final sh = _entry!.shareInfo ?? const DiaryShareInfo();
    final theme = Theme.of(context);
    final profile = context.watch<ProfileProvider>().currentProfile;

    return Column(
      children: [
        SocialInfoSection(
          accentColor: theme.colorScheme.primary,
          isAuthUser: isOwner,
          isVisibleToPublic: sh.isVisibleToPublic,
          authorName: profile?.displayName ?? 'Owner',
          authorAvatar: profile?.profileUrl,
          authorHandle: profile?.username != null
              ? '@${profile!.username}'
              : '@creator',
          sourceItem: _entry!,
          postType: 'diary_entry',
          visibilitySettings:
              si.visibilitySettings ?? const SectionVisibilitySettings(),
          onVisibilityChanged: (newSettings) async {
            final updatedSocial = (si).copyWith(
              visibilitySettings: newSettings,
            );
            final updated = await _diaryRepo.updateSocialInfo(
              _entry!.id,
              updatedSocial,
            );
            if (updated != null && mounted) {
              setState(() {
                _entry = updated;
              });
            }
          },
          socialInfo: SharedSocialInfo(
            isPosted: si.isPosted,
            visibility: si.visibility,
            postId: si.postId ?? '',
            likesCount: si.likesCount,
            commentsCount: si.commentsCount,
            sharesCount: si.sharesCount,
            chatShareCount: _chatShareCount,
            postedAt: si.postedAt,
            postInsights: si.postInsights != null
                ? SharedPostInsights(
                    engagementRate: si.postInsights!.engagementRate ?? '',
                    reach: si.postInsights!.reach ?? 0,
                    audienceSentiment: si.postInsights!.audienceSentiment ?? '',
                    topComments: (si.postInsights!.topComments ?? [])
                        .map(
                          (c) => SharedTopComment(
                            user: c.user ?? '',
                            text: c.text ?? '',
                            timestamp:
                                DateTime.tryParse(c.timestamp ?? '') ??
                                DateTime.now(),
                          ),
                        )
                        .toList(),
                  )
                : null,
            visibilitySettings:
                si.visibilitySettings ?? const SectionVisibilitySettings(),
          ),
        ),
        const SizedBox(height: 16),
        ShareInfoSection(
          isAuthUser: isOwner,
          accentColor: theme.colorScheme.primary,
          sourceItem: _entry!,
          postType: 'diary_entry',
          chatShareCount: _chatShareCount,
          onShareVisibilityChanged: (isVisible) async {
            if (_entry == null) return;
            final currentShareInfo =
                _entry!.shareInfo ?? const DiaryShareInfo();
            final updatedShareInfo = currentShareInfo.copyWith(
              isVisibleToPublic: isVisible,
            );
            final updated = await _diaryRepo.updateShareInfo(
              _entry!.id,
              updatedShareInfo,
            );
            if (updated != null && mounted) {
              setState(() {
                _entry = updated;
              });
            }
          },
          shareInfo: SharedShareInfo(
            isShared: sh.isShared,
            shareType: sh.shareType,
            shareCount: sh.shareCount,
            shareLink: sh.shareLink ?? '',
            sharedWith:
                sh.shareAnalytics?.sharedWithUsers
                    ?.map((e) => e.userId)
                    .toList() ??
                const [],
            lastSharedAt: sh.lastSharedAt,
            shareAnalytics: sh.shareAnalytics != null
                ? SharedShareAnalytics(
                    views: sh.shareAnalytics!.views ?? 0,
                    uniqueViewers: sh.shareAnalytics!.uniqueViewers ?? 0,
                    clickThroughRate: sh.shareAnalytics!.clickThroughRate ?? '',
                    sharedByOthers: sh.shareAnalytics!.sharedByOthers ?? 0,
                    sharesPerRecipient:
                        sh.shareAnalytics!.sharesPerRecipient ?? 0.0,
                  )
                : null,
            isVisibleToPublic: sh.isVisibleToPublic,
          ),
        ),
      ],
    );
  }

  Widget _buildNotFoundView(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.book_outlined,
                size: 50,
                color: theme.colorScheme.error,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Chronicle Entry Not Found',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'This journal entry may have been moved or deleted.',
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton.icon(
                  onPressed: () {
                    final router = GoRouter.maybeOf(context);
                    if (router?.canPop() ?? false) {
                      context.pop();
                    } else if (router != null) {
                      context.goNamed('diaryDashboardScreen');
                    } else {
                      Navigator.of(context).maybePop();
                    }
                  },
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Return'),
                ),
                FilledButton.icon(
                  onPressed: () =>
                      context.pushReplacementNamed('diaryEntryScreen'),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Write Chronicle'),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      context.pushReplacementNamed('diaryDashboardScreen'),
                  icon: const Icon(Icons.book_outlined),
                  label: const Text('Dashboard'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  int _calculateCompletionProgress() {
    int progress = 0;
    if (_entry!.hasTitle) progress += 20;
    if (_entry!.hasMood) progress += 20;
    if ((_entry!.content?.length ?? 0) > 0) {
      progress += ((_entry!.content!.length / 500) * 40).toInt().clamp(0, 40);
    }
    if (_entry!.hasQnA) {
      final answered = _entry!.shotQna!.where((q) => q.isAnswered).length;
      progress += ((answered / _entry!.shotQna!.length) * 20).toInt();
    }
    return progress.clamp(0, 100);
  }

  List<Color> _getMoodColors(String? label) {
    switch (label?.toLowerCase()) {
      case 'great':
      case 'excited':
      case 'motivated':
      case 'happy':
        return [Colors.green.shade400, Colors.green.shade700];
      case 'good':
      case 'content':
        return [Colors.lightGreen.shade400, Colors.lightGreen.shade700];
      case 'okay':
      case 'neutral':
        return [Colors.amber.shade400, Colors.amber.shade700];
      case 'bad':
      case 'sad':
        return [Colors.orange.shade400, Colors.orange.shade700];
      case 'terrible':
      case 'stressed':
      case 'anxious':
        return [Colors.red.shade400, Colors.red.shade700];
      default:
        return [Colors.blueGrey.shade400, Colors.blueGrey.shade700];
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    super.dispose();
  }
}
