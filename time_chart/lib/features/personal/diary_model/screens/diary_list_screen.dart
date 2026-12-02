// lib/features/diary/screens_widgets/diary_list_screen.dart

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/core/theme/card_color_helper.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import '../providers/diary_provider.dart';
import '../models/diary_entry_model.dart';
import '../widgets/diary_calendar_widget.dart';
import '../../../../widgets/feature_info_widgets.dart';
import '../../../../widgets/custom_text_field.dart';
import 'package:time_chart/subscription/services/entitlement_guard.dart';

class DiaryListScreen extends StatefulWidget {
  const DiaryListScreen({super.key});

  @override
  State<DiaryListScreen> createState() => _DiaryListScreenState();
}

class _DiaryListScreenState extends State<DiaryListScreen> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _scrollController = ScrollController();

  List<DiaryEntryModel> _allEntries = [];
  List<DiaryEntryModel> _filteredEntries = [];
  bool _isSearching = false;
  String _searchQuery = '';
  String _selectedFilter = 'all';
  DateTimeRange? _dateRange;
  String? _selectedMood;

  final List<String> _filterOptions = [
    'all',
    'this_week',
    'this_month',
    'with_mood',
    'with_summary',
    'favorites',
    'pinned',
  ];

  final List<String> _moodOptions = ['Amazing', 'Good', 'Okay', 'Sad', 'Rough'];

  @override
  void initState() {
    super.initState();
    logI('📚 Initializing DiaryListScreen');

    _searchController.addListener(_onSearchChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<DiaryProvider>(context);

    _allEntries = List.from(provider.entries);
    _filteredEntries = _computeFilteredEntries(_allEntries);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase().trim();
    if (query != _searchQuery) {
      setState(() {
        _searchQuery = query;
        _applyFilters();
      });
    }
  }

  List<DiaryEntryModel> _computeFilteredEntries(
    List<DiaryEntryModel> sourceEntries,
  ) {
    List<DiaryEntryModel> result = List.from(sourceEntries);

    // Apply search query
    if (_searchQuery.isNotEmpty) {
      result = result.where((entry) {
        final title = entry.title?.toLowerCase() ?? '';
        final content = entry.content?.toLowerCase() ?? '';
        final dateStr = DateFormat(
          'MMMM d yyyy EEEE',
        ).format(entry.entryDate).toLowerCase();
        final moodLabel = entry.mood?.label?.toLowerCase() ?? '';

        return title.contains(_searchQuery) ||
            content.contains(_searchQuery) ||
            dateStr.contains(_searchQuery) ||
            moodLabel.contains(_searchQuery);
      }).toList();
    }

    // Apply time filter
    final now = DateTime.now();
    final todayMidnight = DateTime(now.year, now.month, now.day);
    switch (_selectedFilter) {
      case 'this_week':
        final startOfWeek = todayMidnight.subtract(
          Duration(days: todayMidnight.weekday - 1),
        );
        result = result.where((e) {
          final entryDay = DateTime(
            e.entryDate.year,
            e.entryDate.month,
            e.entryDate.day,
          );
          return !entryDay.isBefore(startOfWeek);
        }).toList();
        break;
      case 'this_month':
        final startOfMonth = DateTime(now.year, now.month, 1);
        result = result.where((e) {
          final entryDay = DateTime(
            e.entryDate.year,
            e.entryDate.month,
            e.entryDate.day,
          );
          return !entryDay.isBefore(startOfMonth);
        }).toList();
        break;
      case 'with_mood':
        result = result.where((e) => e.hasMood).toList();
        break;
      case 'with_summary':
        result = result
            .where((e) => e.aiSummary != null && e.aiSummary!.isNotEmpty)
            .toList();
        break;
      case 'favorites':
        result = result.where((e) => e.isFavorite).toList();
        break;
      case 'pinned':
        result = result.where((e) => e.isPinned).toList();
        break;
    }

    // Apply date range
    if (_dateRange != null) {
      result = result
          .where(
            (e) =>
                e.entryDate.isAfter(
                  _dateRange!.start.subtract(const Duration(days: 1)),
                ) &&
                e.entryDate.isBefore(
                  _dateRange!.end.add(const Duration(days: 1)),
                ),
          )
          .toList();
    }

    // Apply mood filter
    if (_selectedMood != null) {
      result = result
          .where(
            (e) => e.mood?.label?.toLowerCase() == _selectedMood!.toLowerCase(),
          )
          .toList();
    }

    // Sort by pinned first, then newest date
    result.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return b.entryDate.compareTo(a.entryDate);
    });

    return result;
  }

  void _applyFilters() {
    setState(() {
      _filteredEntries = _computeFilteredEntries(_allEntries);
    });
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (_isSearching) {
        Future.delayed(const Duration(milliseconds: 60), () {
          if (mounted) {
            _searchFocusNode.requestFocus();
          }
        });
      } else {
        _searchController.clear();
        _searchFocusNode.unfocus();
        _searchQuery = '';
        _applyFilters();
      }
    });
    HapticFeedback.lightImpact();
  }

  User? get _tryCurrentUser {
    try {
      return Supabase.instance.client.auth.currentUser;
    } catch (_) {
      return null;
    }
  }

  void _openCalendar() {
    final user = _tryCurrentUser;
    final signupDate = user?.createdAt != null
        ? DateTime.tryParse(user!.createdAt)
        : null;

    DiaryCalendarWidget.show(
      context,
      entries: _allEntries,
      userSignupDate: signupDate,
    );
  }

  void _clearDateRange() {
    setState(() {
      _dateRange = null;
      _applyFilters();
    });
  }

  void _navigateToEntry(DiaryEntryModel entry) {
    if (entry.id.isEmpty) {
      logE('❌ Cannot navigate to entry: ID is empty');
      AppSnackbar.error('Cannot open entry: Invalid ID');
      return;
    }

    logD('Navigating to entry: ${entry.id}');
    try {
      context.pushNamed(
        'diaryEntryDetailScreen',
        pathParameters: {'entryId': entry.id},
        extra: entry,
      );
    } catch (e) {
      logE('❌ Navigation error', error: e);
      AppSnackbar.error('Unable to open diary entry. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: _buildAppBar(theme),
      body: Consumer<DiaryProvider>(
        builder: (context, diaryProvider, _) {
          if (diaryProvider.isLoading) {
            return const Center(child: FuturisticLoadingIndicator());
          }

          final currentEntries = _computeFilteredEntries(diaryProvider.entries);

          return NestedScrollView(
            controller: _scrollController,
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              _buildFilterChips(
                theme,
                filteredCount: currentEntries.length,
                totalCount: diaryProvider.entries.length,
              ),
              SliverToBoxAdapter(
                child: _buildSearchHeader(
                  theme,
                  filteredCount: currentEntries.length,
                  totalCount: diaryProvider.entries.length,
                ),
              ),
            ],
            body: currentEntries.isEmpty
                ? _buildEmptyState(theme)
                : _buildEntriesList(theme, currentEntries),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'diary_list_fab',
        icon: const Icon(Icons.edit_note_rounded),
        label: const Text('Write Diary'),
        onPressed: () {
          final diaryProvider = context.read<DiaryProvider>();
          final now = DateTime.now();
          final entriesThisMonth = diaryProvider.entries
              .where(
                (e) =>
                    e.entryDate.year == now.year &&
                    e.entryDate.month == now.month,
              )
              .length;

          if (!EntitlementGuard.canAccessDiary(
            context: context,
            currentMonthEntryCount: entriesThisMonth,
          )) {
            return;
          }

          HapticFeedback.mediumImpact();
          context.pushNamed('diaryEntryScreen');
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme) {
    return AppBar(
      title: Text(
        'My Diary',
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.onSurface,
        ),
      ),
      centerTitle: false,
      actions: [
        IconButton(
          icon: Icon(
            Icons.calendar_month_rounded,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
            size: 24,
          ),
          onPressed: _openCalendar,
          tooltip: 'Diary Calendar',
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded),
          tooltip: 'Menu & Filter',
          onSelected: (value) {
            if (value == 'how_it_works') {
              FeatureInfoCard.showEliteDialog(context, EliteFeatures.diary);
            } else {
              setState(() {
                _selectedMood = value == 'clear_mood' ? null : value;
                _applyFilters();
              });
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'how_it_works',
              child: Row(
                children: [
                  Icon(Icons.help_outline_rounded, size: 20),
                  SizedBox(width: 10),
                  Text('How It Works'),
                ],
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
              enabled: false,
              child: Text(
                'FILTER BY MOOD',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            const PopupMenuItem(value: 'clear_mood', child: Text('All Moods')),
            const PopupMenuDivider(),
            ..._moodOptions.map(
              (mood) => PopupMenuItem(
                value: mood,
                child: Row(
                  children: [
                    Text(_getMoodEmoji(mood)),
                    const SizedBox(width: 8),
                    Text(mood),
                    if (_selectedMood == mood)
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(Icons.check, size: 18),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSearchHeader(
    ThemeData theme, {
    required int filteredCount,
    required int totalCount,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final hasActiveFilter =
        _selectedFilter != 'all' ||
        _selectedMood != null ||
        _dateRange != null ||
        _searchQuery.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: _isSearching
            ? CustomTextField(
                key: const ValueKey('diary_search_active'),
                controller: _searchController,
                focusNode: _searchFocusNode,
                autofocus: true,
                hint: 'Search entries by title, content, mood, date...',
                prefixIcon: Icons.search_rounded,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.search,
                showClearButton: true,
                isDense: true,
                borderRadius: BorderRadius.circular(22),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                suffixIcon: Icons.close_rounded,
                onSuffixIconTap: _toggleSearch,
                onChanged: (val) => _onSearchChanged(),
              )
            : Row(
                key: const ValueKey('diary_search_inactive'),
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [colorScheme.primary, colorScheme.tertiary],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.primary.withValues(alpha: 0.35),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.auto_stories_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              'Diary Entries',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$filteredCount / $totalCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 8),
                  if (hasActiveFilter) ...[
                    TextButton.icon(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        setState(() {
                          _selectedFilter = 'all';
                          _selectedMood = null;
                          _dateRange = null;
                          _searchController.clear();
                          _searchQuery = '';
                          _isSearching = false;
                          _applyFilters();
                        });
                      },
                      icon: const Icon(Icons.clear_all_rounded, size: 16),
                      label: const Text(
                        'Reset',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? Colors.white70
                            : Colors.black54,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  IconButton(
                    onPressed: _toggleSearch,
                    icon: const Icon(Icons.search_rounded, size: 20),
                    tooltip: 'Search Entries',
                    style: IconButton.styleFrom(
                      backgroundColor: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06),
                      foregroundColor: isDark ? Colors.white : Colors.black87,
                      padding: const EdgeInsets.all(8),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildFilterChips(
    ThemeData theme, {
    int? filteredCount,
    int? totalCount,
  }) {
    return SliverToBoxAdapter(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ..._filterOptions.map(
                    (filter) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(_getFilterLabel(filter)),
                        selected: _selectedFilter == filter,
                        onSelected: (selected) {
                          setState(() {
                            _selectedFilter = selected ? filter : 'all';
                            _applyFilters();
                          });
                          HapticFeedback.selectionClick();
                        },
                        avatar: _selectedFilter == filter
                            ? const Icon(Icons.check, size: 18)
                            : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_dateRange != null) ...[
              const SizedBox(height: 8),
              Chip(
                avatar: const Icon(Icons.calendar_today, size: 18),
                label: Text(
                  '${DateFormat('MMM d').format(_dateRange!.start)} - ${DateFormat('MMM d').format(_dateRange!.end)}',
                ),
                deleteIcon: const Icon(Icons.close, size: 18),
                onDeleted: _clearDateRange,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: FeatureInfoCard(feature: EliteFeatures.diary),
      ),
    );
  }

  Widget _buildEntriesList(ThemeData theme, [List<DiaryEntryModel>? entries]) {
    final activeEntries = entries ?? _filteredEntries;

    // Group entries by month
    final groupedEntries = <String, List<DiaryEntryModel>>{};
    for (final entry in activeEntries) {
      final monthKey = DateFormat('MMMM yyyy').format(entry.entryDate);
      groupedEntries.putIfAbsent(monthKey, () => []).add(entry);
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: groupedEntries.length,
      itemBuilder: (context, groupIndex) {
        final monthKey = groupedEntries.keys.elementAt(groupIndex);
        final monthEntries = groupedEntries[monthKey]!;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Month Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            theme.colorScheme.primary,
                            theme.colorScheme.secondary,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.3,
                            ),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Text(
                        monthKey,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '${monthEntries.length} ${monthEntries.length == 1 ? 'entry' : 'entries'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Entries for this month
            ...monthEntries.asMap().entries.map((entry) {
              final index = entry.key;
              final diaryEntry = entry.value;
              return _buildEntryCard(
                theme,
                diaryEntry,
                groupIndex * 10 + index,
              );
            }),
          ],
        );
      },
    );
  }

  List<Color> _getCardGradientColors(DiaryEntryModel entry, bool isDark) {
    String priority = entry.taskColor ?? '';
    if (priority.isEmpty) {
      if (entry.isPinned) {
        priority = 'urgent';
      } else if (entry.isFavorite) {
        priority = 'high';
      } else if (entry.mood?.label != null) {
        priority = entry.mood!.label!;
      } else if (entry.metadata?.submissionQuality != null) {
        priority = entry.metadata!.submissionQuality!;
      } else {
        final priorities = ['low', 'medium', 'high', 'urgent'];
        final index =
            (entry.entryDate.day + entry.id.hashCode).abs() % priorities.length;
        priority = priorities[index];
      }
    }

    String status = 'pending';
    if (entry.mood != null) {
      final raw = entry.mood!.rating;
      final rating = raw > 5 ? (raw / 2).round() : raw;
      if (rating >= 4) {
        status = 'completed';
      } else if (rating >= 3) {
        status = 'inprogress';
      } else if (rating >= 2) {
        status = 'upcoming';
      } else {
        status = 'missed';
      }
    } else if (entry.hasContent) {
      status = 'completed';
    }

    final progress = _calculateProgress(entry);

    final colors = CardColorHelper.getTaskCardGradient(
      priority: priority,
      status: status,
      progress: progress,
      isDarkMode: isDark,
    );

    return colors;
  }

  Color _getMoodAccentColor(
    DiaryEntryModel entry,
    bool isDark, {
    Color? fallbackColor,
  }) {
    if (entry.mood != null) {
      if (entry.mood!.rating > 0) {
        final rawRating = entry.mood!.rating.toDouble();
        final scale10 = rawRating <= 5.0 ? rawRating * 2.0 : rawRating;
        return CardColorHelper.moodColorForValue(scale10);
      }
      if (entry.mood!.score > 0) {
        final rawScore = entry.mood!.score;
        final scale10 = rawScore <= 1.0 ? rawScore * 10.0 : rawScore;
        return CardColorHelper.moodColorForValue(scale10);
      }
      if (entry.mood?.label != null) {
        return CardColorHelper.getPriorityColor(entry.mood!.label);
      }
    }
    if (entry.metadata?.submissionQuality != null) {
      return CardColorHelper.getTierColor(entry.metadata!.submissionQuality);
    }
    if (fallbackColor != null) {
      return fallbackColor;
    }
    return isDark ? const Color(0xFF60A5FA) : const Color(0xFF3B82F6);
  }

  Widget _buildEntryCard(ThemeData theme, DiaryEntryModel entry, int index) {
    final isDark = theme.brightness == Brightness.dark;
    final gradientColors = _getCardGradientColors(entry, isDark);
    final moodAccent = _getMoodAccentColor(
      entry,
      isDark,
      fallbackColor: gradientColors.isNotEmpty ? gradientColors.first : null,
    );
    final secondaryAccent = gradientColors.length > 1
        ? gradientColors[1]
        : moodAccent;
    final tertiaryAccent = gradientColors.length > 2
        ? gradientColors[2]
        : secondaryAccent;

    final progressVal = (_calculateProgress(entry) / 100).clamp(0.0, 1.0);
    final hasAi = entry.insights != null || entry.aiSummary != null;
    final hasLinks = entry.linkedItems != null && entry.linkedItems!.hasLinks;

    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return TweenAnimationBuilder<double>(
      key: ValueKey(entry.id),
      tween: Tween(begin: disableAnimations ? 1.0 : 0.0, end: 1.0),
      duration: disableAnimations
          ? Duration.zero
          : Duration(milliseconds: 280 + (index * 40).clamp(0, 300)),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Transform.translate(
          offset: Offset(0, 18 * (1 - value)),
          child: Opacity(opacity: value, child: child),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? [
                      gradientColors[0].withValues(alpha: 0.38),
                      secondaryAccent.withValues(alpha: 0.20),
                      tertiaryAccent.withValues(alpha: 0.08),
                      const Color(0xFF0F172A).withValues(alpha: 0.95),
                    ]
                  : [
                      gradientColors[0].withValues(alpha: 0.26),
                      secondaryAccent.withValues(alpha: 0.14),
                      tertiaryAccent.withValues(alpha: 0.06),
                      const Color(0xFFFFFFFF).withValues(alpha: 0.96),
                    ],
              stops: const [0.0, 0.35, 0.70, 1.0],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: moodAccent.withValues(alpha: isDark ? 0.45 : 0.32),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: moodAccent.withValues(alpha: isDark ? 0.22 : 0.12),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _navigateToEntry(entry),
              borderRadius: BorderRadius.circular(22),
              splashColor: moodAccent.withValues(alpha: 0.12),
              highlightColor: moodAccent.withValues(alpha: 0.06),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Section: Date HUD + Title / Content + Mood Hologram Orb
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Futuristic Holographic Date Capsule
                        Container(
                          width: 58,
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(
                                    0xFF0F172A,
                                  ).withValues(alpha: 0.85)
                                : Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(
                              color: moodAccent.withValues(
                                alpha: isDark ? 0.40 : 0.30,
                              ),
                              width: 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: moodAccent.withValues(alpha: 0.15),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              // Cyber Glowing Accent Bar
                              Container(
                                height: 3.5,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: moodAccent,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(14),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: moodAccent.withValues(alpha: 0.6),
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 4,
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      '${entry.entryDate.day}',
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF0F172A),
                                        fontSize: 24,
                                        fontWeight: FontWeight.w900,
                                        height: 1,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      DateFormat(
                                        'EEE',
                                      ).format(entry.entryDate).toUpperCase(),
                                      style: TextStyle(
                                        color: moodAccent,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Center: Meta Tags, Title, and Feedback Snippet
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Meta Badges (AI / Quality / Pins)
                              Row(
                                children: [
                                  Expanded(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (hasAi)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(
                                                0xFF06B6D4,
                                              ).withValues(alpha: 0.15),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: const Color(
                                                  0xFF06B6D4,
                                                ).withValues(alpha: 0.35),
                                                width: 0.8,
                                              ),
                                            ),
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.auto_awesome,
                                                    size: 10,
                                                    color: isDark
                                                        ? const Color(
                                                            0xFF22D3EE,
                                                          )
                                                        : const Color(
                                                            0xFF0E7490,
                                                          ),
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    'NOVA AI',
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: isDark
                                                          ? const Color(
                                                              0xFF22D3EE,
                                                            )
                                                          : const Color(
                                                              0xFF0E7490,
                                                            ),
                                                      letterSpacing: 0.4,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        if ((entry
                                                    .metadata
                                                    ?.submissionQuality ??
                                                '')
                                            .isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.amber.withValues(
                                                alpha: 0.15,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: Colors.amber.withValues(
                                                  alpha: 0.35,
                                                ),
                                                width: 0.8,
                                              ),
                                            ),
                                            child: Text(
                                              entry.metadata!.submissionQuality!
                                                  .toUpperCase(),
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w800,
                                                color: isDark
                                                    ? Colors.amber.shade300
                                                    : Colors.amber.shade900,
                                                letterSpacing: 0.4,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (entry.isPinned) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.all(3.5),
                                      decoration: BoxDecoration(
                                        color: moodAccent.withValues(
                                          alpha: 0.2,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.push_pin_rounded,
                                        size: 12,
                                        color: moodAccent,
                                      ),
                                    ),
                                  ],
                                  if (entry.isFavorite) ...[
                                    const SizedBox(width: 4),
                                    Container(
                                      padding: const EdgeInsets.all(3.5),
                                      decoration: BoxDecoration(
                                        color: Colors.red.withValues(
                                          alpha: 0.2,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.favorite_rounded,
                                        size: 12,
                                        color: Colors.redAccent,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 5),

                              // Title
                              Text(
                                entry.title?.isNotEmpty == true
                                    ? entry.title!
                                    : 'Chronicle Entry',
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFF1F5F9)
                                      : const Color(0xFF0F172A),
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.15,
                                  height: 1.25,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),

                              // Feedback Text Preview
                              if (entry.content != null &&
                                  entry.content!.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(
                                  entry.content!.feedbackText,
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF475569),
                                    fontSize: 13,
                                    height: 1.45,
                                    letterSpacing: 0.1,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),

                        // Holographic Mood Orb
                        if (entry.hasMood)
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  moodAccent.withValues(alpha: 0.45),
                                  secondaryAccent.withValues(alpha: 0.12),
                                ],
                              ),
                              border: Border.all(
                                color: moodAccent.withValues(
                                  alpha: isDark ? 0.55 : 0.4,
                                ),
                                width: 1.3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: moodAccent.withValues(alpha: 0.28),
                                  blurRadius: 10,
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                entry.mood?.emoji ?? '✨',
                                style: const TextStyle(fontSize: 22),
                              ),
                            ),
                          ),
                      ],
                    ),

                    // Linked Items Micro-Tags (if present)
                    if (hasLinks) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (entry.linkedItems!.longGoals.isNotEmpty)
                            _buildFuturisticLinkedChip(
                              Icons.flag_rounded,
                              '${entry.linkedItems!.longGoals.length} Goals',
                              Colors.purple,
                              isDark,
                            ),
                          if (entry.linkedItems!.dayTasks.isNotEmpty)
                            _buildFuturisticLinkedChip(
                              Icons.task_alt_rounded,
                              '${entry.linkedItems!.dayTasks.length} Tasks',
                              Colors.blue,
                              isDark,
                            ),
                          if (entry.linkedItems!.bucketItems.isNotEmpty)
                            _buildFuturisticLinkedChip(
                              Icons.stars_rounded,
                              '${entry.linkedItems!.bucketItems.length} Buckets',
                              Colors.amber,
                              isDark,
                            ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 12),

                    // Micro-Divider
                    Container(
                      height: 1,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.04),
                    ),

                    const SizedBox(height: 10),

                    // Footer Row: Metadata Pills + Circular HUD Progress + Chevron Lens
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // QnA Pill
                              if (entry.hasQnA)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(
                                            0xFF0F172A,
                                          ).withValues(alpha: 0.8)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF334155)
                                          : const Color(0xFFE2E8F0),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        size: 11.5,
                                        color: moodAccent,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${entry.shotQna!.length} Q&A',
                                        style: TextStyle(
                                          color: isDark
                                              ? const Color(0xFFCBD5E1)
                                              : const Color(0xFF334155),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                              // Word Count Pill
                              if (entry.wordCount > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(
                                            0xFF0F172A,
                                          ).withValues(alpha: 0.8)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF334155)
                                          : const Color(0xFFE2E8F0),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.notes_rounded,
                                          size: 11.5,
                                          color: isDark
                                              ? const Color(0xFF94A3B8)
                                              : const Color(0xFF64748B),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${entry.wordCount} words',
                                          style: TextStyle(
                                            color: isDark
                                                ? const Color(0xFF94A3B8)
                                                : const Color(0xFF64748B),
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                              // Media Attachments Pill
                              if (entry.hasAttachments &&
                                  (entry.attachments?.length ?? 0) > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(
                                            0xFF0F172A,
                                          ).withValues(alpha: 0.8)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF334155)
                                          : const Color(0xFFE2E8F0),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.photo_library_outlined,
                                        size: 11.5,
                                        color: Color(0xFF38BDF8),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${entry.attachments!.length}',
                                        style: TextStyle(
                                          color: isDark
                                              ? const Color(0xFFCBD5E1)
                                              : const Color(0xFF334155),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),

                        // HUD Quantum Circular Progress Indicator
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            FuturisticLoadingIndicator(
                              radius: 16,
                              value: progressVal,
                              strokeWidth: 2.8,
                              backgroundColor: isDark
                                  ? Colors.white.withValues(alpha: 0.1)
                                  : Colors.black.withValues(alpha: 0.08),
                              color: moodAccent,
                            ),
                            Text(
                              '${(progressVal * 100).toInt()}%',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? const Color(0xFFE2E8F0)
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(width: 10),

                        // Futuristic Quantum Arrow Lens
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: moodAccent.withValues(
                              alpha: isDark ? 0.2 : 0.12,
                            ),
                            border: Border.all(
                              color: moodAccent.withValues(
                                alpha: isDark ? 0.4 : 0.25,
                              ),
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 12,
                            color: moodAccent,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFuturisticLinkedChip(
    IconData icon,
    String label,
    MaterialColor color,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.15 : 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: color.withValues(alpha: isDark ? 0.35 : 0.25),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color.shade400),
          const SizedBox(width: 3.5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: isDark ? color.shade300 : color.shade700,
            ),
          ),
        ],
      ),
    );
  }

  String _getFilterLabel(String filter) {
    switch (filter) {
      case 'all':
        return 'All';
      case 'this_week':
        return 'This Week';
      case 'this_month':
        return 'This Month';
      case 'with_mood':
        return 'With Mood';
      case 'with_summary':
        return 'AI Summarized';
      case 'favorites':
        return 'Favorites';
      case 'pinned':
        return 'Pinned';
      default:
        return filter;
    }
  }

  String _getMoodEmoji(String mood) {
    switch (mood.toLowerCase()) {
      case 'great':
        return '😄';
      case 'good':
        return '😊';
      case 'okay':
        return '😐';
      case 'bad':
        return '😔';
      case 'terrible':
        return '😢';
      default:
        return '😊';
    }
  }

  int _calculateProgress(DiaryEntryModel entry) {
    int progress = 0;
    if (entry.title?.isNotEmpty ?? false) progress += 20;
    if (entry.hasMood) progress += 20;
    if ((entry.content?.length ?? 0) > 0) {
      progress += ((entry.content!.length / 500) * 40).toInt().clamp(0, 40);
    }
    if (entry.hasQnA) {
      final answered = entry.shotQna!.where((q) => q.isAnswered).length;
      progress += ((answered / entry.shotQna!.length) * 20).toInt();
    }
    return progress.clamp(0, 100);
  }
}
