import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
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
    with AutomaticKeepAliveClientMixin {
  TimekeeperAlarmProvider? _localProvider;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _localProvider?.dispose();
    super.dispose();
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

    if (ancestor != null) {
      return ChangeNotifierProvider<TimekeeperAlarmProvider>.value(
        value: ancestor,
        child: const _TimekeeperHomeContent(),
      );
    }

    _localProvider ??= TimekeeperAlarmProvider();
    return ChangeNotifierProvider<TimekeeperAlarmProvider>.value(
      value: _localProvider!,
      child: const _TimekeeperHomeContent(),
    );
  }
}

class _TimekeeperHomeContent extends StatelessWidget {
  const _TimekeeperHomeContent();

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

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: provider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                // Top Ambient Digital Clock View
                SliverToBoxAdapter(
                  child: TimekeeperClockView(nextAlarm: nextAlarm),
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
