import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/analytics/analytics_sidebar.dart';
import 'package:time_chart/features/time_promo/pomodoro/bottom_sheets/pomodoro_soundscape_sheet.dart';
import 'package:time_chart/features/time_promo/pomodoro/providers/pomodoro_provider.dart';
import 'package:time_chart/features/time_promo/pomodoro/screens/pomodoro_screen.dart';
import '../bottom_sheets/timekeeper_alarm_editor_sheet.dart';
import '../providers/timekeeper_alarm_provider.dart';
import 'timekeeper_home_screen.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../widgets/app_snackbar.dart';

class PomodoroTimekeeperHomeScreen extends StatefulWidget {
  final int initialIndex;

  const PomodoroTimekeeperHomeScreen({super.key, this.initialIndex = 0});

  @override
  State<PomodoroTimekeeperHomeScreen> createState() =>
      _PomodoroTimekeeperHomeScreenState();
}

class _PomodoroTimekeeperHomeScreenState
    extends State<PomodoroTimekeeperHomeScreen> {
  late PageController _pageController;
  late int _currentIndex;
  late PomodoroProvider _pomodoroProvider;
  late TimekeeperAlarmProvider _timekeeperProvider;
  bool _isProgrammaticScroll = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 1);
    _pageController = PageController(initialPage: _currentIndex);
    _pomodoroProvider = PomodoroProvider();
    _timekeeperProvider = TimekeeperAlarmProvider();
  }

  @override
  void didUpdateWidget(covariant PomodoroTimekeeperHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.initialIndex.clamp(0, 1);
    if (oldWidget.initialIndex != widget.initialIndex &&
        next != _currentIndex) {
      _currentIndex = next;
      if (_pageController.hasClients) {
        _isProgrammaticScroll = true;
        _pageController.jumpToPage(next);
        _isProgrammaticScroll = false;
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _timekeeperProvider.dispose();
    super.dispose();
  }

  void _onTabTapped(int index) {
    if (_currentIndex == index) return;
    HapticFeedback.selectionClick();
    _isProgrammaticScroll = true;
    setState(() => _currentIndex = index);
    _pageController
        .animateToPage(
          index,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeInOutCubic,
        )
        .whenComplete(() {
          _isProgrammaticScroll = false;
        });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _pomodoroProvider),
        ChangeNotifierProvider.value(value: _timekeeperProvider),
      ],
      child: Builder(
        builder: (ctx) {
          final pomodoroProv = ctx.watch<PomodoroProvider>();
          final timekeeperProv = ctx.watch<TimekeeperAlarmProvider>();
          final isZen = pomodoroProv.isZenModeActive;

          return SafeArea(
            top: false,
            child: Scaffold(
              backgroundColor: theme.scaffoldBackgroundColor,
              appBar: (_currentIndex == 0 && isZen)
                  ? null
                  : AppBar(
                      foregroundColor: colorScheme.onSurface,
                      backgroundColor:
                          theme.appBarTheme.backgroundColor ??
                          colorScheme.surface,
                      elevation: 0,
                      centerTitle: true,
                      leading: Builder(
                        builder: (ctx) {
                          return IconButton(
                            icon: const Icon(
                              Icons.menu_rounded,
                              color: Colors.blueAccent,
                              size: 24,
                            ),
                            tooltip: 'Sidebar',
                            onPressed: () {
                              if (Get.isRegistered<
                                DashboardSidebarController
                              >()) {
                                DashboardSidebarController.to.toggleSidebar();
                              } else {
                                Scaffold.maybeOf(ctx)?.openDrawer();
                              }
                            },
                          );
                        },
                      ),
                      titleSpacing: 0,
                      // Dynamic Title adapting as per active module
                      title: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Row(
                          key: ValueKey('title_$_currentIndex'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _currentIndex == 0
                                  ? Icons.timer_rounded
                                  : Icons.alarm_rounded,
                              size: 20,
                              color: _currentIndex == 0
                                  ? const Color(0xFF00F2FE)
                                  : const Color(0xFFFF5252),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _currentIndex == 0
                                    ? 'Pomodoro Focus'
                                    : 'Timekeeper Alarms',
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 18,
                                  letterSpacing: -0.3,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Dynamic Actions adapting as per active module
                      actions: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: Row(
                            key: ValueKey('actions_$_currentIndex'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_currentIndex == 0) ...[
                                // Audio Mute / Unmute Toggle
                                IconButton(
                                  icon: Icon(
                                    pomodoroProv.isMuted
                                        ? Icons.volume_off_rounded
                                        : Icons.volume_up_rounded,
                                    size: 19,
                                  ),
                                  tooltip: pomodoroProv.isMuted
                                      ? 'Unmute Focus Audio'
                                      : 'Mute Focus Audio',
                                  constraints: const BoxConstraints.tightFor(
                                    width: 36,
                                    height: 36,
                                  ),
                                  padding: EdgeInsets.zero,
                                  style: IconButton.styleFrom(
                                    backgroundColor:
                                        (pomodoroProv.isMuted
                                                ? colorScheme.error
                                                : colorScheme.primary)
                                            .withValues(alpha: 0.12),
                                    foregroundColor: pomodoroProv.isMuted
                                        ? colorScheme.error
                                        : colorScheme.primary,
                                  ),
                                  onPressed: () {
                                    pomodoroProv.toggleMute();
                                    AppSnackbar.info(
                                      title: pomodoroProv.isMuted
                                          ? 'Focus Audio Muted'
                                          : 'Focus Audio Enabled',
                                      message: pomodoroProv.isMuted
                                          ? 'Tones, songs, and voice prompts are silenced.'
                                          : 'Tones, songs, and voice prompts are active.',
                                    );
                                  },
                                ),
                                const SizedBox(width: 4),
                                // Audio & Sound Center Sheet
                                IconButton(
                                  icon: const Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 19,
                                  ),
                                  tooltip: 'Audio & Sound Center',
                                  constraints: const BoxConstraints.tightFor(
                                    width: 36,
                                    height: 36,
                                  ),
                                  padding: EdgeInsets.zero,
                                  style: IconButton.styleFrom(
                                    backgroundColor: colorScheme.primary
                                        .withValues(alpha: 0.1),
                                    foregroundColor: colorScheme.primary,
                                  ),
                                  onPressed: () {
                                    HapticFeedback.mediumImpact();
                                    PomodoroSoundscapeSheet.show(ctx);
                                  },
                                ),
                              ] else ...[
                                // Add Alarm Quick Action
                                IconButton(
                                  icon: const Icon(
                                    Icons.alarm_add_rounded,
                                    size: 22,
                                  ),
                                  tooltip: 'New Alarm',
                                  style: IconButton.styleFrom(
                                    backgroundColor: colorScheme.primary
                                        .withValues(alpha: 0.1),
                                    foregroundColor: colorScheme.primary,
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    if (!EntitlementGuard.canCreateAlarm(
                                      context: ctx,
                                      currentAlarmCount:
                                          timekeeperProv.alarms.length,
                                    )) {
                                      return;
                                    }
                                    TimekeeperAlarmEditorSheet.show(
                                      ctx,
                                      onSave: (alarm) {
                                        timekeeperProv.saveAlarm(alarm);
                                        if (alarm.isEnabled) {
                                          AppSnackbar.success(
                                            'Alarm set for ${alarm.formattedTime}',
                                            description: alarm
                                                .getRemainingTimeText(),
                                          );
                                        } else {
                                          AppSnackbar.info(
                                            title: 'Alarm saved',
                                            message:
                                                'Alarm is currently disabled',
                                          );
                                        }
                                      },
                                    );
                                  },
                                ),
                              ],
                              const SizedBox(width: 6),
                            ],
                          ),
                        ),
                      ],
                      // Spacious Full-Width Segmented Capsule Control
                      bottom: PreferredSize(
                        preferredSize: const Size.fromHeight(48),
                        child: Padding(
                          padding: const EdgeInsets.only(
                            bottom: 6,
                            left: 16,
                            right: 16,
                          ),
                          child: Container(
                            height: 42,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.45)
                                  : colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                color: colorScheme.outline.withValues(
                                  alpha: 0.12,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _buildSegmentItem(
                                    index: 0,
                                    icon: Icons.timer_rounded,
                                    label: 'Focus Timer',
                                    activeColor: const Color(0xFF00F2FE),
                                    colorScheme: colorScheme,
                                    isDark: isDark,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: _buildSegmentItem(
                                    index: 1,
                                    icon: Icons.alarm_rounded,
                                    label: 'Alarm Clock',
                                    activeColor: const Color(0xFFFF5252),
                                    colorScheme: colorScheme,
                                    isDark: isDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
              body: PageView(
                controller: _pageController,
                physics: (_currentIndex == 0 && isZen)
                    ? const NeverScrollableScrollPhysics()
                    : const BouncingScrollPhysics(),
                onPageChanged: (index) {
                  if (!_isProgrammaticScroll) {
                    HapticFeedback.selectionClick();
                  }
                  if (_currentIndex != index) {
                    setState(() => _currentIndex = index);
                  }
                },
                children: const [
                  PomodoroScreen(isEmbedded: true),
                  TimekeeperHomeScreen(isEmbedded: true),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSegmentItem({
    required int index,
    required IconData icon,
    required String label,
    required Color activeColor,
    required ColorScheme colorScheme,
    required bool isDark,
  }) {
    final isSelected = _currentIndex == index;

    return GestureDetector(
      onTap: () => _onTabTapped(index),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark
                    ? colorScheme.surface
                    : colorScheme.surfaceContainerLowest)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? activeColor
                  : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? colorScheme.onSurface
                      : colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Backwards compatibility alias for any existing references
typedef FocusTimekeeperHubScreen = PomodoroTimekeeperHomeScreen;
