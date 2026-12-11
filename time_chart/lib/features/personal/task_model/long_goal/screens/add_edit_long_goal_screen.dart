import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../../../../../media_utility/universal_media_service.dart';
import '../../../../../../media_utility/media_display.dart';
import '../../../../../../media_utility/media_picker.dart';
import '../../../../../../widgets/app_snackbar.dart';
import '../../../../../../widgets/custom_text_field.dart';
import '../../../../../../widgets/logger.dart';
import '../../../category_model/models/category_model.dart';
import '../../../category_model/providers/category_provider.dart';
import '../../../category_model/widgets/category_picker_popup.dart';
import '../models/long_goal_model.dart';
import '../providers/long_goals_provider.dart';
import '../../../../../../user_settings/providers/settings_provider.dart';
import 'package:time_chart/ai_services/features/personal/long_goal_ai_service.dart';
import 'package:time_chart/ai_services/services/universal_ai_service.dart';
import '../../../shared_widgets/add_edit_widgets/add_edit_task_form_widgets.dart';
import '../../../shared_widgets/location/task_location_model.dart';
import '../../../shared_widgets/location/task_location_selector_card.dart';
import '../../../../../../services/powersync_service.dart';
import '../../../../../../ai_services/services/token_manager_service.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';

class AddEditLongGoalScreen extends StatefulWidget {
  final LongGoalModel? initialGoal;
  const AddEditLongGoalScreen({super.key, this.initialGoal});

  @override
  State<AddEditLongGoalScreen> createState() => _AddEditLongGoalScreenState();
}

class _AddEditLongGoalScreenState extends State<AddEditLongGoalScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _needCtrl = TextEditingController();
  final _motivationCtrl = TextEditingController();
  final _outcomeCtrl = TextEditingController();

  TabController? _tabControllerInstance;
  TabController get _tabController {
    if (_tabControllerInstance == null) {
      _tabControllerInstance = TabController(length: 3, vsync: this);
      _tabControllerInstance!.addListener(() {
        if (mounted) setState(() {});
      });
    }
    return _tabControllerInstance!;
  }

  late final String _goalId;
  String? _mediaUrl;
  TaskLocationModel? _selectedLocation;

  DateTime? _startDate;
  DateTime? _endDate;
  Set<String> _workDays = {};
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  CategoryPickerResult? _category;
  String _priority = 'medium';

  List<WeekInput> _weeklyGoals = [];
  bool _generatingGoals = false;
  bool _saving = false;

  bool get _isEdit => widget.initialGoal != null;

  @override
  void reassemble() {
    super.reassemble();
    // Ensure tab controller is ready immediately on hot reload
    _tabController;
  }

  String? _safeCurrentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _goalId = widget.initialGoal?.id ?? const Uuid().v4();
    _tabController; // eager initialize

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final provider = context.read<LongGoalsProvider>();
      final uid = provider.userId ?? _safeCurrentUserId();
      if (uid != null && uid.trim().isNotEmpty) {
        await provider.initialize(uid);
      }
      if (!mounted) return;
      await context.read<CategoryProvider>().loadCategoriesByType('long_goal');
      if (!mounted) return;
      _prefill();
      if (!_isEdit) {
        _checkInternetAndTokenQuota(uid);
      }
    });
  }

  Future<void> _checkInternetAndTokenQuota(String? uid) async {
    try {
      final connectivity = await Connectivity().checkConnectivity();
      final hasInterface = connectivity.any(
        (r) => r != ConnectivityResult.none,
      );
      bool isOnline = hasInterface;
      if (!hasInterface) {
        isOnline = await PowerSyncService.checkDNS();
      }

      if (!mounted) return;

      if (!isOnline) {
        AppSnackbar.warning(
          'No Internet Connection',
          description:
              'You are offline. An active internet connection is required to generate AI goal plans.',
        );
        return;
      }

      if (uid != null) {
        final stats = await TokenManagerService().getUsageStats(uid);
        if (!mounted) return;
        final remaining = (stats['remainingTokens'] as num?)?.toInt() ?? 0;
        final hoursUntilReset =
            (stats['hoursUntilReset'] as num?)?.toInt() ?? 0;

        if (remaining < 2500) {
          if (remaining <= 0) {
            AppSnackbar.warning(
              'AI Quota Exhausted',
              description:
                  'You have reached your daily AI token limit. Resets in $hoursUntilReset hours.',
            );
          } else {
            AppSnackbar.warning(
              'Low AI Token Quota',
              description:
                  'Only $remaining AI tokens remaining. Daily quota resets in $hoursUntilReset hours.',
            );
          }
        }
      }
    } catch (e) {
      logW('Initial internet and quota check warning: $e');
    }
  }

  @override
  void dispose() {
    _tabControllerInstance?.dispose();
    _titleCtrl.dispose();
    _needCtrl.dispose();
    _motivationCtrl.dispose();
    _outcomeCtrl.dispose();
    super.dispose();
  }

  void _prefill() {
    final g = widget.initialGoal;
    if (g == null) return;

    _titleCtrl.text = g.title ?? '';
    _needCtrl.text = g.description?.need ?? '';
    _motivationCtrl.text = g.description?.motivation ?? '';
    _outcomeCtrl.text = g.description?.outcome ?? '';
    if (g.description?.mediaUrl != null) _mediaUrl = g.description!.mediaUrl!;
    _selectedLocation = g.description?.location;
    _startDate = g.timeline?.startDate != null
        ? DateTime.tryParse(g.timeline!.startDate!)
        : null;
    _endDate = g.timeline?.endDate != null
        ? DateTime.tryParse(g.timeline!.endDate!)
        : null;
    _workDays = Set.from(g.timeline?.workingDays ?? []);

    final slot = g.timeline?.dailyTimeSlot;
    if (slot != null && (slot.startTime?.isNotEmpty ?? false)) {
      final startParts = slot.startTime!.split(':');
      if (startParts.length >= 2) {
        _startTime = TimeOfDay(
          hour: int.tryParse(startParts[0]) ?? 9,
          minute: int.tryParse(startParts[1]) ?? 0,
        );
      }
      if (slot.endTime != null && slot.endTime!.isNotEmpty) {
        final endParts = slot.endTime!.split(':');
        if (endParts.length >= 2) {
          _endTime = TimeOfDay(
            hour: int.tryParse(endParts[0]) ?? 17,
            minute: int.tryParse(endParts[1]) ?? 0,
          );
        }
      }
    }

    _priority = (g.indicators?.priority ?? 'medium').toLowerCase();
    if (g.categoryId != null) {
      final cat = context.read<CategoryProvider>().getCategoryById(
        g.categoryId!,
      );
      if (cat != null) {
        _category = CategoryPickerResult(category: cat, subType: g.subTypes);
      } else {
        _category = CategoryPickerResult(
          category: Category(
            id: g.categoryId!,
            categoryFor: 'long_goal',
            categoryType: g.categoryType ?? 'Goal Category',
            icon: 'flag',
            color: '#3B82F6',
          ),
          subType: g.subTypes,
        );
      }
    }

    _weeklyGoals = (g.weeklyInfo?.weeks ?? []).map((week) {
      final weekNum = week.weekNumber ?? 1;
      return WeekInput(
        weekNumber: weekNum,
        weeklyGoal: week.weeklyGoal ?? '',
        mood: week.mood ?? 'motivated',
        startDate: week.startDate != null
            ? DateTime.tryParse(week.startDate!)
            : null,
        endDate: week.endDate != null ? DateTime.tryParse(week.endDate!) : null,
        weeklyPlan: week.weeklyPlan,
      );
    }).toList();
    setState(() {});
  }

  MediaFileType _fileType(String url) {
    final ext = url.split('.').last.toLowerCase();
    if (['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(ext)) {
      return MediaFileType.image;
    }
    if (['mp4', 'mov', 'avi'].contains(ext)) return MediaFileType.video;
    return MediaFileType.document;
  }

  Future<void> _pickMedia() async {
    try {
      final file = await EnhancedMediaPicker.pickMedia(
        context,
        config: const MediaPickerConfig(
          bucket: MediaBucket.longGoalsMedia,
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          autoCompress: true,
        ),
      );
      if (file != null && mounted) {
        setState(() => _mediaUrl = file.path);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error('Failed to pick media');
      }
    }
  }

  int get _weeks {
    if (_startDate == null || _endDate == null) return 0;
    return (_endDate!.difference(_startDate!).inDays / 7).ceil();
  }

  int get _hoursPerDay {
    if (_startTime == null || _endTime == null) return 0;
    int diff =
        (_endTime!.hour * 60 + _endTime!.minute) -
        (_startTime!.hour * 60 + _startTime!.minute);
    if (diff < 0) diff += 1440;
    return (diff / 60).round();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Goal' : 'Create Goal'),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            height: 42,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : colorScheme.outlineVariant.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: TabBar(
              controller: _tabController,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              indicatorPadding: const EdgeInsets.all(3),
              tabAlignment: TabAlignment.fill,
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              indicator: BoxDecoration(
                color: colorScheme.primary,
                borderRadius: BorderRadius.circular(9),
                boxShadow: [
                  BoxShadow(
                    color: colorScheme.primary.withValues(alpha: 0.28),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              labelColor: colorScheme.onPrimary,
              unselectedLabelColor: colorScheme.onSurfaceVariant,
              labelStyle: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                letterSpacing: -0.2,
              ),
              unselectedLabelStyle: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                letterSpacing: -0.2,
              ),
              tabs: [
                const Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_note_rounded, size: 16),
                        SizedBox(width: 4),
                        Text('Details'),
                      ],
                    ),
                  ),
                ),
                const Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.calendar_month_rounded, size: 15),
                        SizedBox(width: 4),
                        Text('Timeline'),
                      ],
                    ),
                  ),
                ),
                Tab(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.auto_awesome_rounded, size: 14),
                        const SizedBox(width: 4),
                        const Text('Curriculum'),
                        if (_weeklyGoals.isNotEmpty) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: _tabController.index == 2
                                  ? colorScheme.onPrimary.withValues(
                                      alpha: 0.25,
                                    )
                                  : colorScheme.primary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${_weeklyGoals.length}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: _tabController.index == 2
                                    ? colorScheme.onPrimary
                                    : colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Details & Overview
                  SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: _InfoTab(
                      titleCtrl: _titleCtrl,
                      needCtrl: _needCtrl,
                      motivationCtrl: _motivationCtrl,
                      outcomeCtrl: _outcomeCtrl,
                      category: _category,
                      priority: _priority,
                      mediaUrls: _mediaUrl != null ? [_mediaUrl!] : [],
                      uploadingMedia: false,
                      onPickMedia: _pickMedia,
                      onRemoveMedia: (id) => setState(() {
                        _mediaUrl = null;
                      }),
                      onCategorySelected: (r) => setState(() => _category = r),
                      onPriorityChanged: (v) => setState(() => _priority = v),
                      fileType: _fileType,
                      selectedLocation: _selectedLocation,
                      onLocationChanged: (loc) =>
                          setState(() => _selectedLocation = loc),
                    ),
                  ),

                  // Tab 2: Timeline & Working Schedule
                  SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: _TimelineTab(
                      startDate: _startDate,
                      endDate: _endDate,
                      workDays: _workDays,
                      startTime: _startTime,
                      endTime: _endTime,
                      weeks: _weeks,
                      hoursPerDay: _hoursPerDay,
                      onStartDatePicked: (d) => setState(() {
                        _startDate = d;
                        if (_endDate != null && _endDate!.isBefore(d)) {
                          _endDate = d.add(const Duration(days: 7));
                        }
                      }),
                      onEndDatePicked: (d) => setState(() => _endDate = d),
                      onWorkDaysChanged: (v) => setState(() => _workDays = v),
                      onStartTimePicked: (t) => setState(() => _startTime = t),
                      onEndTimePicked: (t) => setState(() => _endTime = t),
                    ),
                  ),

                  // Tab 3: Curriculum & AI Weekly Goals
                  SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: _WeeklyGoalsTab(
                      goals: _weeklyGoals,
                      generating: _generatingGoals,
                      onGenerate: _generateWeeklyGoals,
                      onClear: () => setState(() => _weeklyGoals.clear()),
                      onRemove: (i) => setState(() => _weeklyGoals.removeAt(i)),
                      onGoalChanged: (i, g) =>
                          setState(() => _weeklyGoals[i] = g),
                    ),
                  ),
                ],
              ),
            ),
            _BottomBar(
              saving: _saving,
              isEdit: _isEdit,
              currentTab: _tabController.index,
              onPrevious: () {
                if (_tabController.index > 0) {
                  _tabController.animateTo(_tabController.index - 1);
                }
              },
              onNext: () {
                if (_tabController.index == 0) {
                  if (!_validateBasic()) return;
                  _tabController.animateTo(1);
                } else if (_tabController.index == 1) {
                  if (!_validateTimeline()) return;
                  _tabController.animateTo(2);
                }
              },
              onSubmit: _isEdit ? _save : _create,
            ),
          ],
        ),
      ),
    );
  }

  // Removed _uploadMediaIfNeeded for optimistic save

  bool _validateBasic() {
    if (!_formKey.currentState!.validate()) {
      _tabController.animateTo(0);
      return false;
    }
    if (_category == null) {
      _tabController.animateTo(0);
      AppSnackbar.warning('Please select a category');
      return false;
    }
    return true;
  }

  bool _validateTimeline() {
    if (_startDate == null || _endDate == null) {
      _tabController.animateTo(1);
      AppSnackbar.warning('Please select start and end dates');
      return false;
    }
    if (_workDays.isEmpty) {
      _tabController.animateTo(1);
      AppSnackbar.warning('Select at least one work day');
      return false;
    }
    return true;
  }

  // AI Weekly Goal Generation (AI Only)
  Future<void> _generateWeeklyGoals() async {
    if (!_validateBasic() || !_validateTimeline()) return;

    // 1. Strict internet connection check for goal plan generation
    final isOnline = await UniversalAIService().hasInternet();
    if (!mounted) return;
    if (!isOnline) {
      AppSnackbar.error(
        'Internet Connection Required',
        description:
            'An active internet connection is required to create an AI goal plan. Please connect to Wi-Fi or mobile data.',
      );
      return;
    }

    final uid =
        context.read<LongGoalsProvider>().userId ?? _safeCurrentUserId();
    if (uid == null) {
      AppSnackbar.error(
        'Authentication Required',
        description: 'Please sign in to generate AI goal plans.',
      );
      return;
    }

    // 2. Check token quota before making AI call
    final hasTokens = await TokenManagerService().canUseTokens(
      uid,
      2500,
      showSnackbar: true,
    );
    if (!mounted) return;
    if (!hasTokens) {
      return;
    }

    setState(() => _generatingGoals = true);
    try {
      final ai = LongGoalAIService();

      final tempGoal = LongGoalModel(
        title: _titleCtrl.text.trim(),
        description: Description(
          need: _needCtrl.text.trim(),
          motivation: _motivationCtrl.text.trim(),
          outcome: _outcomeCtrl.text.trim(),
          mediaUrl: _mediaUrl,
          location: _selectedLocation,
        ),
        timeline: Timeline(
          startDate: _startDate?.toIso8601String(),
          endDate: _endDate?.toIso8601String(),
          workingDays: _workDays.toList(),
          hoursPerDay: _hoursPerDay > 0 ? _hoursPerDay : 8,
          totalWeeks: _weeks,
          totalDays: _endDate != null && _startDate != null
              ? _endDate!.difference(_startDate!).inDays
              : 0,
        ),
      );

      final generated = <WeekInput>[];
      List<WeeklyPlan>? multiWeekPlans;
      try {
        multiWeekPlans = await ai.generateComprehensiveMultiWeekPlan(
          userId: uid,
          goal: tempGoal,
          totalWeeks: _weeks,
          workingDays: _workDays.toList(),
        );
      } catch (e) {
        logW(
          'Comprehensive plan generation failed, falling back to sequential generation: $e',
        );
      }

      if (multiWeekPlans != null && multiWeekPlans.isNotEmpty) {
        for (int i = 0; i < multiWeekPlans.length && i < _weeks; i++) {
          final plan = multiWeekPlans[i];
          final weekNum = i + 1;
          generated.add(
            WeekInput(
              weekNumber: weekNum,
              weeklyGoal: plan.milestone ?? 'Week $weekNum milestone',
              mood: 'motivated',
              weeklyPlan: plan,
            ),
          );
        }
      }

      // If comprehensive generation didn't cover all weeks, fill remaining weeks sequentially
      if (generated.length < _weeks) {
        final startIdx = generated.length;
        for (int i = startIdx; i < _weeks; i++) {
          final weekNum = i + 1;
          final plan = await ai.generateDetailedWeeklyPlan(
            userId: uid,
            goal: tempGoal,
            weekNumber: weekNum,
            totalWeeks: _weeks,
            workingDays: _workDays.toList(),
          );
          if (plan != null) {
            generated.add(
              WeekInput(
                weekNumber: weekNum,
                weeklyGoal: plan.milestone ?? 'Week $weekNum milestone',
                mood: 'motivated',
                weeklyPlan: plan,
              ),
            );
          }
        }
      }

      if (generated.isEmpty) {
        throw const AIGenerationException(
          'AI was unable to generate your plan. Please check your prompt or try again.',
        );
      }

      if (!mounted) return;
      setState(() => _weeklyGoals = generated);
      _tabController.animateTo(2);
      AppSnackbar.success(
        'Generated ${generated.length} weekly AI plans with daily schedules!',
      );
    } on AIOfflineException catch (e) {
      AppSnackbar.error('Internet Connection Required', description: e.message);
    } on AIQuotaExceededException catch (e) {
      AppSnackbar.error(e.message);
    } on AIGenerationException catch (e) {
      AppSnackbar.error(e.message);
    } catch (e) {
      logE('Weekly goal generation error', error: e);
      final msg = e.toString().toLowerCase();
      if (msg.contains('token') || msg.contains('quota')) {
        AppSnackbar.error(
          'AI token limit reached. Please wait for your daily quota to reset or upgrade.',
        );
      } else if (msg.contains('offline') ||
          msg.contains('socket') ||
          msg.contains('network') ||
          msg.contains('failed host lookup')) {
        AppSnackbar.warning(
          'No internet connection. Please verify your network and try again.',
        );
      } else {
        logE('Plan generation failed', error: e);
        AppSnackbar.error(
          'Plan generation failed',
          description:
              'Could not generate plan automatically. Please try again or create milestones manually.',
        );
      }
    } finally {
      if (mounted) setState(() => _generatingGoals = false);
    }
  }

  // Create Goal
  Future<void> _create() async {
    if (_saving) return;

    // Strict internet connection requirement for goal plan creation
    final isOnline = await UniversalAIService().hasInternet();
    if (!mounted) return;
    if (!isOnline) {
      AppSnackbar.error(
        'Internet Connection Required',
        description:
            'Goal plans can only be created with an active internet connection. Please connect to Wi-Fi or mobile data.',
      );
      return;
    }

    if (_weeklyGoals.isEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('No weekly goals?'),
          content: const Text(
            'We strongly recommend generating weekly sub-goals to make your long goal actionable.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Generate first'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (go != true) {
        await _generateWeeklyGoals();
        return;
      }
    }
    if (!mounted) return;
    if (!_validateBasic() || !_validateTimeline()) return;

    setState(() => _saving = true);
    final goalsProvider = context.read<LongGoalsProvider>();
    final userId = goalsProvider.userId ?? _safeCurrentUserId();
    final settings = context.read<SettingsProvider>().settings;
    final timezone = settings?.localization.timezone;

    final localFile =
        (_mediaUrl != null &&
            !_mediaUrl!.startsWith('http') &&
            !_mediaUrl!.startsWith(userId ?? ''))
        ? File(_mediaUrl!)
        : null;

    String? finalMediaUrl = _mediaUrl;
    if (localFile != null && userId != null) {
      finalMediaUrl = await UniversalMediaService().predictStoragePath(
        file: localFile,
        bucket: MediaBucket.longGoalsMedia,
        customPath: _goalId,
      );
      UniversalMediaService().primeLocalCache(finalMediaUrl, localFile.path);
    }
    try {
      final (start, end, days, startTimeStr, endTimeStr) = _resolvedTimeline();

      final weeks = _weeklyGoals.map((input) {
        return Weeks(
          weekId: 'week_${input.weekNumber}',
          weekNumber: input.weekNumber,
          weeklyGoal: input.weeklyGoal,
          mood: input.mood,
          isCompleted: false,
          startDate: DateTime(
            start.year,
            start.month,
            start.day + (input.weekNumber - 1) * 7,
          ).toIso8601String(),
          endDate: DateTime(
            start.year,
            start.month,
            start.day + input.weekNumber * 7 - 1,
          ).toIso8601String(),
          weeklyPlan: input.weeklyPlan,
        );
      }).toList();

      final created = await goalsProvider.createGoal(
        title: _titleCtrl.text.trim(),
        need: _needCtrl.text.trim(),
        motivation: _motivationCtrl.text.trim(),
        outcome: _outcomeCtrl.text.trim(),
        goalId: _goalId,
        mediaUrl: finalMediaUrl,
        startDate: start,
        endDate: end,
        workingDays: days,
        hoursPerDay: _hoursPerDay > 0 ? _hoursPerDay : 8,
        dailyStartTime: startTimeStr,
        dailyEndTime: endTimeStr,
        categoryId: _category?.categoryId,
        categoryType: _category?.categoryType,
        subTypes: _category?.subType,
        priority: _priority,
        timezone: timezone,
        weeks: weeks,
        location: _selectedLocation,
      );

      if (created != null) {
        if (localFile != null && finalMediaUrl != null) {
          unawaited(
            UniversalMediaService().uploadSingle(
              file: localFile,
              bucket: MediaBucket.longGoalsMedia,
              exactStoragePath: finalMediaUrl,
            ),
          );
        }
        if (mounted) {
          AppSnackbar.success(
            'Goal created with ${weeks.length} weekly plans!',
          );
          Navigator.pop(context, true);
        }
      } else {
        if (mounted) {
          AppSnackbar.error(
            'Failed to create goal',
            description:
                goalsProvider.error ??
                'Please check your inputs and try again.',
          );
        }
      }
    } catch (e) {
      logE('Create goal error', error: e);
      if (mounted) AppSnackbar.error('Failed to create goal');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Update Goal
  Future<void> _save() async {
    if (_saving) return;
    if (!_validateBasic() || !_validateTimeline()) return;

    setState(() => _saving = true);
    final goalsProvider = context.read<LongGoalsProvider>();
    final userId = goalsProvider.userId ?? _safeCurrentUserId();
    final settings = context.read<SettingsProvider>().settings;
    final timezone = settings?.localization.timezone;

    final localFile =
        (_mediaUrl != null &&
            !_mediaUrl!.startsWith('http') &&
            !_mediaUrl!.startsWith(userId ?? ''))
        ? File(_mediaUrl!)
        : null;

    String? finalMediaUrl = _mediaUrl;
    if (localFile != null && userId != null) {
      finalMediaUrl = await UniversalMediaService().predictStoragePath(
        file: localFile,
        bucket: MediaBucket.longGoalsMedia,
        customPath: widget.initialGoal!.id,
      );
      UniversalMediaService().primeLocalCache(finalMediaUrl, localFile.path);
    }
    try {
      final (start, end, days, startTimeStr, endTimeStr) = _resolvedTimeline();
      final g = widget.initialGoal!;

      final existingWeeks = g.weeklyInfo?.weeks ?? [];
      final updatedWeeks = _weeklyGoals.map((input) {
        final existing = existingWeeks.firstWhere(
          (w) => w.weekNumber == input.weekNumber,
          orElse: () => Weeks(
            weekId: 'week_${input.weekNumber}',
            weekNumber: input.weekNumber,
          ),
        );
        return existing.copyWith(
          weeklyGoal: input.weeklyGoal,
          mood: input.mood,
          weeklyPlan: input.weeklyPlan,
          startDate: DateTime(
            start.year,
            start.month,
            start.day + (input.weekNumber - 1) * 7,
          ).toIso8601String(),
          endDate: DateTime(
            start.year,
            start.month,
            start.day + input.weekNumber * 7 - 1,
          ).toIso8601String(),
        );
      }).toList();

      final updatedTimeline = Timeline(
        startDate: start.toIso8601String(),
        endDate: end.toIso8601String(),
        workingDays: days,
        hoursPerDay: _hoursPerDay > 0 ? _hoursPerDay : 8,
        dailyTimeSlot: (startTimeStr != null && endTimeStr != null)
            ? DailyTimeSlot(startTime: startTimeStr, endTime: endTimeStr)
            : g.timeline?.dailyTimeSlot,
        totalWeeks: _weeks,
        totalDays: end.difference(start).inDays,
        timezone: g.timeline?.timezone ?? timezone,
      );

      final updatedGoal = g.copyWith(
        title: _titleCtrl.text.trim(),
        description: Description(
          need: _needCtrl.text.trim(),
          motivation: _motivationCtrl.text.trim(),
          outcome: _outcomeCtrl.text.trim(),
          mediaUrl: finalMediaUrl,
          location: _selectedLocation,
        ),
        timeline: updatedTimeline,
        indicators: (g.indicators ?? const Indicators()).copyWith(
          priority: _priority,
        ),
        weeklyInfo: WeeklyInfo(
          currentWeek: updatedWeeks.isNotEmpty
              ? updatedWeeks.first.weekId
              : null,
          totalWeeks: updatedWeeks.length,
          weeks: updatedWeeks,
        ),
        categoryId: _category?.categoryId ?? g.categoryId,
        categoryType: _category?.categoryType ?? g.categoryType,
        subTypes: _category?.subType ?? g.subTypes,
        updatedAt: DateTime.now().toIso8601String(),
      );

      final saved = await goalsProvider.updateGoal(updatedGoal);
      if (saved != null) {
        if (localFile != null && finalMediaUrl != null) {
          unawaited(
            UniversalMediaService().uploadSingle(
              file: localFile,
              bucket: MediaBucket.longGoalsMedia,
              exactStoragePath: finalMediaUrl,
            ),
          );
        }
        if (mounted) {
          AppSnackbar.success('Goal updated successfully!');
          Navigator.pop(context, true);
        }
      } else {
        if (mounted) {
          AppSnackbar.error(
            'Failed to update goal',
            description:
                goalsProvider.error ??
                'Unable to update goal. Please try again.',
          );
        }
      }
    } catch (e, s) {
      logE('Failed to save goal', error: e, stackTrace: s);
      if (mounted) {
        AppSnackbar.error(
          'Failed to save goal',
          description:
              'Unable to save goal. Please check your inputs and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  (DateTime, DateTime, List<String>, String?, String?) _resolvedTimeline() {
    final start = _startDate ?? DateTime.now();
    final end = _endDate ?? start.add(const Duration(days: 90));
    final days = _workDays.isNotEmpty
        ? _workDays.toList()
        : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
    String? startTimeStr, endTimeStr;
    if (_startTime != null && _endTime != null) {
      startTimeStr = TimePickerHelper.formatSlotString(
        _startTime!,
        includeSeconds: true,
      );
      endTimeStr = TimePickerHelper.formatSlotString(
        _endTime!,
        includeSeconds: true,
      );
    }
    return (start, end, days, startTimeStr, endTimeStr);
  }
}

// ============================================================
// Tab Widgets
// ============================================================

class _InfoTab extends StatelessWidget {
  final TextEditingController titleCtrl;
  final TextEditingController needCtrl;
  final TextEditingController motivationCtrl;
  final TextEditingController outcomeCtrl;
  final CategoryPickerResult? category;
  final String priority;
  final List<String> mediaUrls;
  final bool uploadingMedia;
  final VoidCallback onPickMedia;
  final ValueChanged<String> onRemoveMedia;
  final ValueChanged<CategoryPickerResult> onCategorySelected;
  final ValueChanged<String> onPriorityChanged;
  final MediaFileType Function(String) fileType;
  final TaskLocationModel? selectedLocation;
  final ValueChanged<TaskLocationModel?> onLocationChanged;

  const _InfoTab({
    required this.titleCtrl,
    required this.needCtrl,
    required this.motivationCtrl,
    required this.outcomeCtrl,
    required this.category,
    required this.priority,
    required this.mediaUrls,
    required this.uploadingMedia,
    required this.onPickMedia,
    required this.onRemoveMedia,
    required this.onCategorySelected,
    required this.onPriorityChanged,
    required this.fileType,
    required this.selectedLocation,
    required this.onLocationChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomTextField(
            controller: titleCtrl,
            label: 'Goal title',
            hint: 'e.g., Build a personal portfolio',
            prefixIcon: Icons.flag_outlined,
            required: true,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return 'Title is required';
              if (v.trim().length < 5) return 'At least 5 characters';
              return null;
            },
          ),
          const SizedBox(height: 16),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.category_rounded,
                  title: 'Category',
                ),
                const SizedBox(height: 12),
                TaskCategoryTile(
                  selected: category,
                  categoryFor: 'long_goal',
                  onSelected: onCategorySelected,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          CustomTextField.multiline(
            controller: needCtrl,
            label: 'What do you need?',
            hint: 'e.g., An online portfolio to showcase my work',
            maxLines: 3,
            maxLength: 300,
          ),
          const SizedBox(height: 12),
          CustomTextField.multiline(
            controller: motivationCtrl,
            label: 'Why is this important?',
            hint: 'e.g., To get freelance clients',
            maxLines: 3,
            maxLength: 300,
          ),
          const SizedBox(height: 12),
          CustomTextField.multiline(
            controller: outcomeCtrl,
            label: 'Expected outcome',
            hint: 'e.g., A fully functional website',
            maxLines: 3,
            maxLength: 300,
          ),
          const SizedBox(height: 16),
          TaskLocationSelectorCard(
            location: selectedLocation,
            onLocationChanged: onLocationChanged,
          ),
          const SizedBox(height: 16),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TaskSectionHeader(
                  icon: Icons.image_rounded,
                  title: 'Media (Optional)',
                  trailing: mediaUrls.isNotEmpty
                      ? Chip(
                          label: Text('${mediaUrls.length}'),
                          visualDensity: VisualDensity.compact,
                        )
                      : null,
                ),
                const SizedBox(height: 14),
                if (mediaUrls.isEmpty)
                  Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.add_photo_alternate_rounded,
                          size: 40,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No media added yet',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  EnhancedMediaDisplay(
                    mediaFiles: mediaUrls
                        .map(
                          (u) => EnhancedMediaFile(
                            id: u.hashCode.toString(),
                            fileName: u.split('/').last,
                            url: u,
                            type: fileType(u),
                            isLocal: !u.startsWith('http'),
                          ),
                        )
                        .toList(),
                    config: const MediaDisplayConfig(
                      layoutMode: MediaLayoutMode.grid,
                      gridColumns: 3,
                      mediaBucket: MediaBucket.longGoalsMedia,
                      borderRadius: 12,
                      allowDelete: true,
                    ),
                    onDelete: onRemoveMedia,
                  ),
                const SizedBox(height: 12),
                if (mediaUrls.isEmpty)
                  OutlinedButton.icon(
                    onPressed: onPickMedia,
                    icon: const Icon(Icons.add_photo_alternate_rounded),
                    label: const Text('Add photo / video'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: onPickMedia,
                    icon: const Icon(Icons.edit_rounded),
                    label: const Text('Replace media'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          TaskFormCard(
            child: TaskPrioritySelector(
              value: priority,
              onChanged: onPriorityChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineTab extends StatelessWidget {
  final DateTime? startDate;
  final DateTime? endDate;
  final Set<String> workDays;
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;
  final int weeks;
  final int hoursPerDay;
  final ValueChanged<DateTime> onStartDatePicked;
  final ValueChanged<DateTime> onEndDatePicked;
  final ValueChanged<Set<String>> onWorkDaysChanged;
  final ValueChanged<TimeOfDay> onStartTimePicked;
  final ValueChanged<TimeOfDay> onEndTimePicked;

  const _TimelineTab({
    required this.startDate,
    required this.endDate,
    required this.workDays,
    required this.startTime,
    required this.endTime,
    required this.weeks,
    required this.hoursPerDay,
    required this.onStartDatePicked,
    required this.onEndDatePicked,
    required this.onWorkDaysChanged,
    required this.onStartTimePicked,
    required this.onEndTimePicked,
  });

  Future<void> _pickTime(BuildContext ctx, bool isStart) async {
    final t = await TimePickerHelper.showSmartTimePicker(
      context: ctx,
      initialTime: isStart ? startTime : endTime,
      referenceStartTime: isStart ? null : startTime,
    );
    if (t != null) {
      if (isStart) {
        onStartTimePicked(t);
        if (endTime != null &&
            (endTime!.hour * 60 + endTime!.minute) <=
                (t.hour * 60 + t.minute)) {
          onEndTimePicked(TimeOfDay(hour: (t.hour + 1) % 24, minute: t.minute));
        }
      } else {
        onEndTimePicked(t);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TaskFormCard(
            child: Builder(
              builder: (context) {
                final now = DateTime.now();
                final today = DateTime(now.year, now.month, now.day);
                final minStartDate =
                    (startDate != null && startDate!.isBefore(today))
                    ? DateTime(
                        startDate!.year,
                        startDate!.month,
                        startDate!.day,
                      )
                    : today;
                final defaultLast = DateTime(
                  now.year,
                  now.month,
                  now.day + 1095,
                );
                final maxDate =
                    (endDate != null && endDate!.isAfter(defaultLast))
                    ? endDate!
                    : defaultLast;
                final minEndDate =
                    (endDate != null && endDate!.isBefore(startDate ?? today))
                    ? DateTime(endDate!.year, endDate!.month, endDate!.day)
                    : (startDate ?? today);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TaskSectionHeader(
                      icon: Icons.date_range_rounded,
                      title: 'Duration',
                    ),
                    const SizedBox(height: 8),
                    TaskDateTile(
                      label: 'Start date',
                      date: startDate,
                      firstDate: minStartDate,
                      lastDate: maxDate,
                      onPicked: onStartDatePicked,
                    ),
                    const Divider(height: 16),
                    TaskDateTile(
                      label: 'End date',
                      date: endDate,
                      firstDate: minEndDate,
                      lastDate: maxDate,
                      onPicked: onEndDatePicked,
                    ),
                    if (startDate != null && endDate != null) ...[
                      const Divider(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _Stat(label: 'Weeks', value: '$weeks'),
                          _Stat(
                            label: 'Days',
                            value: '${endDate!.difference(startDate!).inDays}',
                          ),
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.event_repeat_rounded,
                  title: 'Work days',
                ),
                const SizedBox(height: 12),
                TaskDaySelector(
                  selected: workDays,
                  onChanged: onWorkDaysChanged,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TaskFormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TaskSectionHeader(
                  icon: Icons.access_time_rounded,
                  title: 'Preferred time (optional)',
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _TimeTile(
                        label: 'Start',
                        time: startTime,
                        onTap: () => _pickTime(context, true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TimeTile(
                        label: 'End',
                        time: endTime,
                        onTap: () => _pickTime(context, false),
                      ),
                    ),
                  ],
                ),
                if (startTime != null && endTime != null) ...[
                  const SizedBox(height: 10),
                  Center(
                    child: Chip(
                      avatar: const Icon(Icons.timer_outlined, size: 16),
                      label: Text('$hoursPerDay hours / day'),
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
}

class _WeeklyGoalsTab extends StatelessWidget {
  final List<WeekInput> goals;
  final bool generating;
  final VoidCallback onGenerate;
  final VoidCallback onClear;
  final ValueChanged<int> onRemove;
  final void Function(int, WeekInput) onGoalChanged;

  const _WeeklyGoalsTab({
    required this.goals,
    required this.generating,
    required this.onGenerate,
    required this.onClear,
    required this.onRemove,
    required this.onGoalChanged,
  });

  static const _moods = [
    'excited',
    'motivated',
    'focused',
    'determined',
    'neutral',
    'tired',
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'AI generates weekly goals from your timeline and work schedule',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: generating ? null : onGenerate,
                  icon: generating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: FuturisticLoadingIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome),
                  label: Text(generating ? 'Generating…' : 'Generate with AI'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.all(14),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (goals.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${goals.length} weeks planned',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.clear_all, size: 16),
                  label: const Text('Clear'),
                ),
              ],
            ),
          ),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: goals.length,
            itemBuilder: (_, i) {
              final g = goals[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  leading: CircleAvatar(child: Text('W${g.weekNumber}')),
                  title: Text(
                    g.weeklyGoal,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(g.mood),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextFormField(
                            initialValue: g.weeklyGoal,
                            decoration: const InputDecoration(
                              labelText: 'Weekly Milestone / Goal',
                              border: OutlineInputBorder(),
                            ),
                            maxLines: 2,
                            onChanged: (v) => onGoalChanged(
                              i,
                              WeekInput(
                                weekNumber: g.weekNumber,
                                weeklyGoal: v,
                                mood: g.mood,
                                startDate: g.startDate,
                                endDate: g.endDate,
                                weeklyPlan:
                                    g.weeklyPlan?.copyWith(milestone: v) ??
                                    g.weeklyPlan,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<String>(
                            initialValue: _moods.contains(g.mood.toLowerCase())
                                ? g.mood.toLowerCase()
                                : 'neutral',
                            decoration: const InputDecoration(
                              labelText: 'Mood',
                              border: OutlineInputBorder(),
                            ),
                            items: _moods
                                .map(
                                  (m) => DropdownMenuItem(
                                    value: m,
                                    child: Text(m.capitalize()),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                onGoalChanged(
                                  i,
                                  WeekInput(
                                    weekNumber: g.weekNumber,
                                    weeklyGoal: g.weeklyGoal,
                                    mood: v,
                                    startDate: g.startDate,
                                    endDate: g.endDate,
                                    weeklyPlan: g.weeklyPlan,
                                  ),
                                );
                              }
                            },
                          ),
                          if (g.weeklyPlan?.focusAreas != null &&
                              g.weeklyPlan!.focusAreas!.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Focus Areas',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: g.weeklyPlan!.focusAreas!.map((fa) {
                                return Chip(
                                  label: Text(
                                    fa,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  padding: EdgeInsets.zero,
                                  visualDensity: VisualDensity.compact,
                                );
                              }).toList(),
                            ),
                          ],
                          if (g.weeklyPlan?.dailyBreakdown != null &&
                              g.weeklyPlan!.dailyBreakdown!.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_today_outlined,
                                  size: 14,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    'Daily Plan Schedule (Editable)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ...g.weeklyPlan!.dailyBreakdown!.entries.map((
                              entry,
                            ) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: TextFormField(
                                  initialValue: entry.value,
                                  decoration: InputDecoration(
                                    labelText: entry.key,
                                    labelStyle: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                    isDense: true,
                                    border: const OutlineInputBorder(),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                  ),
                                  maxLines: null,
                                  style: const TextStyle(fontSize: 12),
                                  onChanged: (newVal) {
                                    final updatedBreakdown =
                                        Map<String, String>.from(
                                          g.weeklyPlan!.dailyBreakdown ?? {},
                                        );
                                    updatedBreakdown[entry.key] = newVal;
                                    final updatedPlan = g.weeklyPlan!.copyWith(
                                      dailyBreakdown: updatedBreakdown,
                                    );
                                    onGoalChanged(
                                      i,
                                      WeekInput(
                                        weekNumber: g.weekNumber,
                                        weeklyGoal: g.weeklyGoal,
                                        mood: g.mood,
                                        startDate: g.startDate,
                                        endDate: g.endDate,
                                        weeklyPlan: updatedPlan,
                                      ),
                                    );
                                  },
                                ),
                              );
                            }),
                          ],
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => onRemove(i),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                                size: 18,
                              ),
                              label: const Text(
                                'Remove',
                                style: TextStyle(color: Colors.red),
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
          ),
        ] else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome, size: 56, color: Colors.grey),
                  SizedBox(height: 12),
                  Text(
                    'No weekly goals generated yet',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 4),
                  Text('Tap "Generate with AI" above to create your plan'),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ============================================================
// Helper Widgets
// ============================================================

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TimeTile extends StatelessWidget {
  final String label;
  final TimeOfDay? time;
  final VoidCallback onTap;
  const _TimeTile({
    required this.label,
    required this.time,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 4),
              Text(
                TimePickerHelper.formatTimeOfDay(time, fallback: '--:--'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final bool saving;
  final bool isEdit;
  final int currentTab;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSubmit;

  const _BottomBar({
    required this.saving,
    required this.isEdit,
    required this.currentTab,
    required this.onPrevious,
    required this.onNext,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.25),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: currentTab > 0
                    ? onPrevious
                    : () => Navigator.pop(context),
                icon: Icon(
                  currentTab > 0
                      ? Icons.arrow_back_rounded
                      : Icons.close_rounded,
                  size: 18,
                ),
                label: Text(
                  currentTab > 0 ? 'Previous' : 'Cancel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                onPressed: saving ? null : (currentTab < 2 ? onNext : onSubmit),
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        currentTab < 2
                            ? Icons.arrow_forward_rounded
                            : Icons.check_circle_rounded,
                        size: 18,
                      ),
                label: Text(
                  saving
                      ? (isEdit ? 'Saving…' : 'Creating…')
                      : (currentTab == 0
                            ? 'Next: Timeline'
                            : (currentTab == 1
                                  ? 'Next: Curriculum'
                                  : (isEdit ? 'Save Changes' : 'Create Goal'))),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// Local Models
// ============================================================

class WeekInput {
  final int weekNumber;
  String weeklyGoal;
  String mood;
  final DateTime? startDate;
  final DateTime? endDate;
  WeeklyPlan? weeklyPlan;

  WeekInput({
    required this.weekNumber,
    required this.weeklyGoal,
    required this.mood,
    this.startDate,
    this.endDate,
    this.weeklyPlan,
  });
}

extension _StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return '${this[0].toUpperCase()}${substring(1)}';
  }
}
