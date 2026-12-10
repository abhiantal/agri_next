import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../../../../notifiations_alarm/alarm_manager_service.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../widgets/app_snackbar.dart';
import '../bottom_sheets/timekeeper_alarm_editor_sheet.dart';
import '../models/timekeeper_alarm_model.dart';
import '../providers/timekeeper_alarm_provider.dart';
import '../services/timekeeper_alarm_service.dart';
import '../widgets/timekeeper_alarm_card.dart';
import '../widgets/timekeeper_clock_view.dart';
import 'timekeeper_ring_screen.dart';

class TimekeeperHomeScreen extends StatefulWidget {
  final bool? isEmbedded;

  const TimekeeperHomeScreen({super.key, this.isEmbedded = true});

  @override
  State<TimekeeperHomeScreen> createState() => _TimekeeperHomeScreenState();
}

class _TimekeeperHomeScreenState extends State<TimekeeperHomeScreen>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  TimekeeperAlarmProvider? _localProvider;
  bool _canFullScreen = true;
  bool _canExactAlarm = true;
  bool _notificationsEnabled = true;
  bool _bannerDismissed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAlarmPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _localProvider?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAlarmPermissions();
    }
  }

  Future<void> _checkAlarmPermissions() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final canFull = await AlarmManagerService.canUseFullScreenIntent();
    final canExact = await TimekeeperAlarmService.canScheduleExactAlarms();
    final notifEnabled = await TimekeeperAlarmService.areNotificationsEnabled();
    if (!mounted) return;
    setState(() {
      _canFullScreen = canFull;
      _canExactAlarm = canExact;
      _notificationsEnabled = notifEnabled;
    });
  }

  Future<void> _requestMissingPermissions() async {
    if (!_notificationsEnabled) {
      try {
        final status = await Permission.notification.request();
        if (status.isPermanentlyDenied) {
          await openAppSettings();
        }
      } catch (_) {}
      await _checkAlarmPermissions();
      return;
    }
    if (!_canExactAlarm) {
      await TimekeeperAlarmService.openExactAlarmSettings();
      return;
    }
    if (!_canFullScreen) {
      await AlarmManagerService.openFullScreenIntentSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    TimekeeperAlarmProvider? ancestor;
    if (widget.isEmbedded ?? false) {
      try {
        ancestor = Provider.of<TimekeeperAlarmProvider>(context, listen: false);
      } catch (_) {
        ancestor = null;
      }
    }

    final showPermissionBanner =
        !_bannerDismissed &&
        (!_canFullScreen || !_canExactAlarm || !_notificationsEnabled);
    final isStandalone = !(widget.isEmbedded ?? true);

    final content = _TimekeeperHomeContent(
      isStandalone: isStandalone,
      showPermissionBanner: showPermissionBanner,
      missingNotifications: !_notificationsEnabled,
      missingExactAlarms: !_canExactAlarm,
      missingFullScreen: !_canFullScreen,
      onFixPermissions: _requestMissingPermissions,
      onDismissBanner: () => setState(() => _bannerDismissed = true),
    );

    if (ancestor != null) {
      return ChangeNotifierProvider<TimekeeperAlarmProvider>.value(
        value: ancestor,
        child: content,
      );
    }

    _localProvider ??= TimekeeperAlarmProvider();
    return ChangeNotifierProvider<TimekeeperAlarmProvider>.value(
      value: _localProvider!,
      child: content,
    );
  }
}

class _TimekeeperHomeContent extends StatelessWidget {
  final bool isStandalone;
  final bool showPermissionBanner;
  final bool missingNotifications;
  final bool missingExactAlarms;
  final bool missingFullScreen;
  final VoidCallback onFixPermissions;
  final VoidCallback onDismissBanner;

  const _TimekeeperHomeContent({
    this.isStandalone = false,
    this.showPermissionBanner = false,
    this.missingNotifications = false,
    this.missingExactAlarms = false,
    this.missingFullScreen = false,
    required this.onFixPermissions,
    required this.onDismissBanner,
  });

  void _openEditor(BuildContext context, [TimekeeperAlarmModel? alarm]) {
    HapticFeedback.lightImpact();
    final provider = context.read<TimekeeperAlarmProvider>();

    if (alarm == null) {
      if (!EntitlementGuard.canCreateAlarm(
        context: context,
        currentAlarmCount: provider.alarms.length,
      )) {
        return;
      }
    }

    TimekeeperAlarmEditorSheet.show(
      context,
      initialAlarm: alarm,
      generateUniqueId: provider.generateUniqueAlarmId,
      onSave: (updated) {
        provider.saveAlarm(updated);
        if (updated.isEnabled) {
          AppSnackbar.success(
            'Alarm set for ${updated.formattedTime}',
            description: updated.getRemainingTimeText(),
          );
        } else {
          AppSnackbar.info(
            title: 'Alarm saved',
            message: 'Alarm is currently disabled',
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final provider = context.watch<TimekeeperAlarmProvider>();

    // If an alarm is currently ringing and not already shown as a full-screen route, show overlay
    if (provider.currentlyRingingAlarm != null &&
        !TimekeeperAlarmService.instance.isShowingRingScreen) {
      return TimekeeperRingScreen(
        alarm: provider.currentlyRingingAlarm!,
        onDismiss: () => provider.dismissRingingAlarm(),
        onSnooze: () => provider.snoozeRingingAlarm(),
      );
    }

    final alarms = provider.alarms;
    final nextAlarm = provider.nextUpcomingAlarm;

    final missingItems = <String>[
      if (missingNotifications) 'Notifications',
      if (missingExactAlarms) 'Alarms & Reminders',
      if (missingFullScreen) 'Lockscreen Full-Screen Alarms',
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: isStandalone
          ? AppBar(
              title: const Text(
                'Timekeeper Alarms',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              centerTitle: true,
              actions: [
                IconButton(
                  icon: const Icon(Icons.alarm_add_rounded),
                  tooltip: 'New Alarm',
                  onPressed: () => _openEditor(context),
                ),
              ],
            )
          : null,
      body: provider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                // Top Ambient Digital Clock View (tap to open full view)
                SliverToBoxAdapter(
                  child: TimekeeperClockView(
                    nextAlarm: nextAlarm,
                    onTap: () => TimekeeperFullscreenClockScreen.show(
                      context,
                      nextAlarm: nextAlarm,
                    ),
                  ),
                ),

                if (showPermissionBanner && missingItems.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer.withValues(
                          alpha: 0.35,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: colorScheme.error.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: colorScheme.error,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Enable Alarm Permissions',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                onPressed: onDismissBanner,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Required for closed-app & lockscreen ringing: ${missingItems.join(', ')}.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed: onFixPermissions,
                              icon: const Icon(
                                Icons.verified_user_outlined,
                                size: 16,
                              ),
                              label: const Text('Enable Now'),
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 12)),

                // Section Title: Your Alarms
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'YOUR ALARMS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.8,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${alarms.length}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Alarms List or Empty State
                if (alarms.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.alarm_off_rounded,
                            size: 64,
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No Alarms Yet',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tap the button below to set your first alarm',
                            style: TextStyle(
                              fontSize: 14,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: () => _openEditor(context),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Create Alarm'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colorScheme.primary,
                              foregroundColor: colorScheme.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.only(bottom: 90),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final alarm = alarms[index];
                        return Dismissible(
                          key: ValueKey('alarm_${alarm.id}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            margin: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.error,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 24),
                            child: Icon(
                              Icons.delete_outline_rounded,
                              color: colorScheme.onError,
                              size: 28,
                            ),
                          ),
                          onDismissed: (_) {
                            provider.deleteAlarm(alarm.id);
                            AppSnackbar.info(
                              title: 'Alarm deleted',
                              message:
                                  '"${alarm.label.isNotEmpty ? alarm.label : alarm.formattedTime}" removed',
                            );
                          },
                          child: TimekeeperAlarmCard(
                            alarm: alarm,
                            onToggle: (enabled) {
                              provider.toggleAlarm(alarm.id, enabled);
                              if (enabled) {
                                AppSnackbar.success(
                                  'Alarm enabled',
                                  description:
                                      'Set for ${alarm.formattedTime} (${alarm.getRemainingTimeText()})',
                                );
                              } else {
                                AppSnackbar.info(
                                  title: 'Alarm turned off',
                                  message: alarm.formattedTime,
                                );
                              }
                            },
                            onTap: () => _openEditor(context, alarm),
                            onDuplicate: () {
                              if (!EntitlementGuard.canCreateAlarm(
                                context: context,
                                currentAlarmCount: provider.alarms.length,
                              )) {
                                return;
                              }
                              provider.duplicateAlarm(alarm);
                              AppSnackbar.success('Alarm duplicated');
                            },
                            onDelete: () {
                              provider.deleteAlarm(alarm.id);
                              AppSnackbar.info(
                                title: 'Alarm deleted',
                                message:
                                    '"${alarm.label.isNotEmpty ? alarm.label : alarm.formattedTime}" removed',
                              );
                            },
                          ),
                        );
                      }, childCount: alarms.length),
                    ),
                  ),
              ],
            ),
    );
  }
}
