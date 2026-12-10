import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../widgets/standard_bottom_sheet_header.dart';
import '../models/timekeeper_alarm_model.dart';
import '../providers/timekeeper_alarm_provider.dart';
import '../widgets/timekeeper_repeat_selector.dart';
import 'timekeeper_tone_picker_sheet.dart';

class TimekeeperAlarmEditorSheet extends StatefulWidget {
  final TimekeeperAlarmModel? initialAlarm;
  final ValueChanged<TimekeeperAlarmModel> onSave;
  final int Function()? generateUniqueId;

  const TimekeeperAlarmEditorSheet({
    super.key,
    this.initialAlarm,
    required this.onSave,
    this.generateUniqueId,
  });

  static Future<void> show(
    BuildContext context, {
    TimekeeperAlarmModel? initialAlarm,
    required ValueChanged<TimekeeperAlarmModel> onSave,
    int Function()? generateUniqueId,
  }) {
    int Function()? resolvedGenerator = generateUniqueId;
    if (resolvedGenerator == null && initialAlarm == null) {
      try {
        final provider = Provider.of<TimekeeperAlarmProvider>(
          context,
          listen: false,
        );
        resolvedGenerator = provider.generateUniqueAlarmId;
      } catch (_) {}
    }

    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => TimekeeperAlarmEditorSheet(
        initialAlarm: initialAlarm,
        onSave: onSave,
        generateUniqueId: resolvedGenerator,
      ),
    );
  }

  @override
  State<TimekeeperAlarmEditorSheet> createState() =>
      _TimekeeperAlarmEditorSheetState();
}

class _TimekeeperAlarmEditorSheetState
    extends State<TimekeeperAlarmEditorSheet> {
  late final int _alarmId;
  late int _hour;
  late int _minute;
  late TextEditingController _labelController;
  late Set<int> _repeatDays;

  late String _soundPath;
  late String _soundTitle;
  late double _volume;
  late int _gradualRampSeconds;

  late bool _vibrate;
  late String _vibrationPattern;

  late int _snoozeDurationMinutes;
  late int _maxSnoozeCount;

  late AlarmChallengeType _challengeType;
  late String _challengeDifficulty;

  static const List<String> _quickTags = [
    'Wake Up',
    'Work',
    'Workout',
    'Medicine',
    'Study',
    'Meeting',
  ];

  @override
  void initState() {
    super.initState();
    final init = widget.initialAlarm;
    final now = DateTime.now();

    _alarmId =
        init?.id ??
        widget.generateUniqueId?.call() ??
        ((now.microsecondsSinceEpoch % 399998) + 1);
    _hour = init?.hour ?? ((now.hour + 8) % 24);
    _minute = init?.minute ?? 0;
    _labelController = TextEditingController(text: init?.label ?? '');
    _repeatDays = Set<int>.from(init?.repeatDays ?? {});

    _soundPath = init?.soundPath ?? 'assets/sounds/alarm_default.mp3';
    _soundTitle = init?.soundTitle ?? 'Default Alarm';
    _volume = init?.volume ?? 0.85;
    _gradualRampSeconds = init?.gradualRampSeconds ?? 0;

    _vibrate = init?.vibrate ?? true;
    _vibrationPattern = init?.vibrationPattern ?? 'standard';

    _snoozeDurationMinutes = init?.snoozeDurationMinutes ?? 10;
    _maxSnoozeCount = init?.maxSnoozeCount ?? 3;

    _challengeType = init?.challengeType ?? AlarmChallengeType.none;
    _challengeDifficulty = init?.challengeDifficulty ?? 'easy';
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  TimekeeperAlarmModel _buildCurrentModel() {
    return TimekeeperAlarmModel(
      id: _alarmId,
      hour: _hour,
      minute: _minute,
      label: _labelController.text.trim(),
      isEnabled: true,
      repeatDays: _repeatDays,
      soundPath: _soundPath,
      soundTitle: _soundTitle,
      volume: _volume,
      gradualRampSeconds: _gradualRampSeconds,
      vibrate: _vibrate,
      vibrationPattern: _vibrationPattern,
      snoozeDurationMinutes: _snoozeDurationMinutes,
      maxSnoozeCount: _maxSnoozeCount,
      challengeType: _challengeType,
      challengeDifficulty: _challengeDifficulty,
      createdAt: widget.initialAlarm?.createdAt ?? DateTime.now(),
    );
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (!mounted) return;
    if (picked != null) {
      HapticFeedback.selectionClick();
      setState(() {
        _hour = picked.hour;
        _minute = picked.minute;
      });
    }
  }

  void _save() {
    HapticFeedback.mediumImpact();
    widget.onSave(_buildCurrentModel());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final topPadding = mediaQuery.padding.top;
    final bottomInset = mediaQuery.viewInsets.bottom;
    final isKeyboardOpen = bottomInset > 0;

    final tempModel = _buildCurrentModel();
    final remainingText = tempModel.getRemainingTimeText();

    final displayHour = _hour == 0 ? 12 : (_hour > 12 ? _hour - 12 : _hour);
    final displayMinute = _minute.toString().padLeft(2, '0');
    final period = _hour >= 12 ? 'PM' : 'AM';

    // Dynamically calculate available list height accounting for the keyboard (bottomInset),
    // header (~76px), pinned bottom button (~74px if keyboard closed), and system safe area padding.
    final availableContentHeight = screenHeight - bottomInset - topPadding - 16;
    final fixedChromeHeight = isKeyboardOpen ? 80.0 : 155.0;
    final maxListHeight = (availableContentHeight - fixedChromeHeight).clamp(
      120.0,
      screenHeight * 0.72,
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surface
            : colorScheme.surfaceContainerLowest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StandardBottomSheetHeader(
                title: widget.initialAlarm == null
                    ? 'Set New Alarm'
                    : 'Edit Alarm',
                subtitle: 'Rings $remainingText',
                icon: Icons.alarm_rounded,
                iconColor: colorScheme.primary,
                iconBackgroundColor: colorScheme.primaryContainer,
              ),

              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxListHeight),
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    // Prominent Interactive Time Card
                    InkWell(
                      onTap: _pickTime,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 20,
                        ),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              colorScheme.primaryContainer.withValues(
                                alpha: 0.35,
                              ),
                              colorScheme.surfaceContainerHighest.withValues(
                                alpha: 0.4,
                              ),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: colorScheme.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Expanded(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${displayHour.toString().padLeft(2, '0')}:$displayMinute',
                                      style: TextStyle(
                                        fontSize: 48,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1.5,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.primary,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        period,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: colorScheme.onPrimary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Icon(
                              Icons.edit_calendar_rounded,
                              color: colorScheme.primary,
                              size: 26,
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Label Input Field
                    TextField(
                      controller: _labelController,
                      decoration: InputDecoration(
                        labelText: 'Alarm Label',
                        hintText: 'e.g. Morning Workout',
                        prefixIcon: const Icon(Icons.label_outline_rounded),
                        filled: true,
                        fillColor: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.35),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Quick Tag suggestions
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _quickTags.map((tag) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ActionChip(
                              label: Text(tag),
                              labelStyle: const TextStyle(fontSize: 12),
                              onPressed: () {
                                _labelController.text = tag;
                                setState(() {});
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // Repeat Days Section
                    Text(
                      'REPEAT SCHEDULE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.8,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TimekeeperRepeatSelector(
                      selectedDays: _repeatDays,
                      onChanged: (days) => setState(() => _repeatDays = days),
                    ),

                    const SizedBox(height: 20),

                    // Sound & Volume Tile
                    _buildSettingsTile(
                      context,
                      icon: Icons.music_note_rounded,
                      title: 'Sound & Volume',
                      subtitle:
                          '$_soundTitle • ${(_volume * 100).round()}% volume',
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () {
                        TimekeeperTonePickerSheet.show(
                          context,
                          currentSoundPath: _soundPath,
                          currentSoundTitle: _soundTitle,
                          initialVolume: _volume,
                          initialGradualRamp: _gradualRampSeconds,
                          onSelect: (data) {
                            setState(() {
                              _soundPath = data['soundPath'] as String;
                              _soundTitle = data['soundTitle'] as String;
                              _volume = data['volume'] as double;
                              _gradualRampSeconds =
                                  data['gradualRampSeconds'] as int;
                            });
                          },
                        );
                      },
                    ),

                    const SizedBox(height: 10),

                    // Vibration Tile
                    _buildSettingsTile(
                      context,
                      icon: Icons.vibration_rounded,
                      title: 'Vibration',
                      subtitle: _vibrate ? 'Enabled' : 'Off',
                      trailing: Switch.adaptive(
                        value: _vibrate,
                        activeTrackColor: colorScheme.primary,
                        onChanged: (val) {
                          HapticFeedback.selectionClick();
                          setState(() => _vibrate = val);
                        },
                      ),
                      onTap: () {
                        setState(() => _vibrate = !_vibrate);
                      },
                    ),

                    const SizedBox(height: 10),

                    // Snooze Duration
                    _buildSettingsTile(
                      context,
                      icon: Icons.snooze_rounded,
                      title: 'Snooze',
                      subtitle:
                          '$_snoozeDurationMinutes mins • Max ${_maxSnoozeCount == -1 ? 'Unlimited' : '$_maxSnoozeCount times'}',
                      trailing: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 155),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: DropdownButton<int>(
                            value: _snoozeDurationMinutes,
                            underline: const SizedBox.shrink(),
                            borderRadius: BorderRadius.circular(12),
                            items: const [
                              DropdownMenuItem(value: 5, child: Text('5 mins')),
                              DropdownMenuItem(
                                value: 10,
                                child: Text('10 mins'),
                              ),
                              DropdownMenuItem(
                                value: 15,
                                child: Text('15 mins'),
                              ),
                              DropdownMenuItem(
                                value: 20,
                                child: Text('20 mins'),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _snoozeDurationMinutes = val);
                              }
                            },
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    // Wake-Up Challenge ("Never Oversleep")
                    _buildSettingsTile(
                      context,
                      icon: Icons.psychology_rounded,
                      title: 'Wake-Up Challenge',
                      subtitle: _challengeType.displayName,
                      trailing: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 165),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: DropdownButton<AlarmChallengeType>(
                            value: _challengeType,
                            underline: const SizedBox.shrink(),
                            borderRadius: BorderRadius.circular(12),
                            items: AlarmChallengeType.values.map((t) {
                              return DropdownMenuItem(
                                value: t,
                                child: Text(t.displayName),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                if (val != AlarmChallengeType.none &&
                                    !EntitlementGuard.canSelectAlarmChallenge(
                                      context: context,
                                      challengeType: val.name,
                                    )) {
                                  return;
                                }
                                setState(() => _challengeType = val);
                              }
                            },
                          ),
                        ),
                      ),
                    ),

                    // Challenge Difficulty (if active)
                    if (_challengeType != AlarmChallengeType.none) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'Difficulty:',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('Easy'),
                              selected: _challengeDifficulty == 'easy',
                              onSelected: (_) =>
                                  setState(() => _challengeDifficulty = 'easy'),
                            ),
                            ChoiceChip(
                              label: const Text('Medium'),
                              selected: _challengeDifficulty == 'medium',
                              onSelected: (_) => setState(
                                () => _challengeDifficulty = 'medium',
                              ),
                            ),
                            ChoiceChip(
                              label: const Text('Hard'),
                              selected: _challengeDifficulty == 'hard',
                              onSelected: (_) =>
                                  setState(() => _challengeDifficulty = 'hard'),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                  ],
                ),
              ),

              // Pinned Bottom Save Button (visible when keyboard is dismissed)
              if (!isKeyboardOpen)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: colorScheme.outline.withValues(alpha: 0.1),
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colorScheme.primary,
                        foregroundColor: colorScheme.onPrimary,
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Save',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    VoidCallback? onTap,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.12)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Icon(icon, color: colorScheme.primary, size: 22),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
          ),
        ),
        trailing: trailing,
      ),
    );
  }
}
