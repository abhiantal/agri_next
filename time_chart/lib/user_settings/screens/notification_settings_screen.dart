// lib/user_settings/create_post_screens/notification_settings_screen.dart

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:time_chart/features/time_promo/Timekeeper/services/custom_audio_storage.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import '../providers/settings_provider.dart';
import '../models/settings_model.dart';
import '../widgets/settings_widgets.dart';
import '../bottom_sheets/tts_voice_selector_bottom_sheet.dart';
import 'package:time_chart/core/utils/time_picker_helper.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState extends State<NotificationSettingsScreen>
    with WidgetsBindingObserver {
  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _playingSoundPath;
  StreamSubscription? _playerCompleteSubscription;
  bool _canFullScreen = true;
  bool _canOverlay = true;

  static const Map<String, String> _presetTones = {
    'assets/sounds/gentle_chime.mp3': 'Gentle Chime (Default)',
    'assets/sounds/morning_breeze.mp3': 'Morning Breeze',
    'assets/sounds/classic_alarm.mp3': 'Classic Alarm',
    'assets/sounds/digital_bell.mp3': 'Digital Bell',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAlarmPermissions();
    _playerCompleteSubscription = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _playingSoundPath = null;
        });
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _playerCompleteSubscription?.cancel();
    _audioPlayer.stop();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAlarmPermissions();
    }
  }

  Future<void> _checkAlarmPermissions() async {
    final canFull = await AlarmManagerService.canUseFullScreenIntent();
    final canOver = await AlarmManagerService.canDrawOverlays();
    if (mounted) {
      setState(() {
        _canFullScreen = canFull;
        _canOverlay = canOver;
      });
    }
  }

  void _showPermissionExplanationDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final warningColor = theme.brightness == Brightness.dark
        ? Colors.amber[300]!
        : Colors.amber[800]!;

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.security_update_good, color: warningColor, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Alarm Permissions',
                style: TextStyle(
                  color: colorScheme.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'On Android 14+, full-screen alarms will appear as a notification drawer banner unless these special permissions are enabled:',
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),
            if (!_canFullScreen) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(Icons.fullscreen, color: warningColor),
                title: Text(
                  'Full-Screen Intent',
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  'Allows alarm to pop up over the lock screen',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                trailing: TextButton(
                  onPressed: () {
                    AlarmManagerService.openFullScreenIntentSettings();
                  },
                  child: Text(
                    'Enable',
                    style: TextStyle(color: warningColor),
                  ),
                ),
              ),
              Divider(color: colorScheme.outlineVariant),
            ],
            if (!_canOverlay) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(Icons.layers_outlined, color: warningColor),
                title: Text(
                  'Display Over Other Apps',
                  style: TextStyle(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  'Allows alarm to pop up when using other apps',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                trailing: TextButton(
                  onPressed: () {
                    AlarmManagerService.openOverlaySettings();
                  },
                  child: Text(
                    'Enable',
                    style: TextStyle(color: warningColor),
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(dialogCtx)) {
                Navigator.of(dialogCtx).pop();
              }
            },
            child: const Text('Got It'),
          ),
        ],
      ),
    );
  }

  void _toggleTtsVoicePreview(
    BuildContext context,
    String voiceType, {
    String? customName,
    String? customLocale,
    double volume = 0.8,
  }) async {
    final tts = TtsService();
    final keyPath = 'tts_${voiceType}_${customName ?? ""}';

    if (_playingSoundPath == keyPath) {
      await tts.stop();
      await _audioPlayer.stop();
      if (mounted) {
        setState(() {
          _playingSoundPath = null;
        });
      }
      AppSnackbar.info(
        title: 'Voice Demo Stopped',
        message: 'Voice preview stopped.',
      );
      return;
    }

    await _audioPlayer.stop();
    await tts.stop();

    if (mounted) {
      setState(() {
        _playingSoundPath = keyPath;
      });
    }

    String sampleText =
        "Hello! This is a test of your notification system. You will hear this voice when it's time to start your tasks.";
    if (voiceType == 'nova') {
      sampleText =
          "Hi! I'm Nova, your personal AI assistant. I'll be here to keep you on track and remind you when your tasks are starting. Let's get to work!";
    } else if (voiceType == 'male') {
      sampleText =
          "Hello! This is the male voice preset. I'll remind you when it's time to focus on your upcoming tasks.";
    } else if (voiceType == 'female') {
      sampleText =
          "Hi there! This is the female voice preset. I'll help you stay on schedule by announcing your tasks.";
    } else if (voiceType == 'custom' &&
        customName != null &&
        customName.isNotEmpty) {
      final friendlyName = _formatVoiceDisplayName(
        customName,
        customLocale ?? '',
      );
      sampleText = "Hello! You are previewing the $friendlyName voice.";
    }

    AppSnackbar.info(
      title: 'Voice Demo',
      message: 'Playing ${voiceType.toUpperCase()} voice demo...',
    );

    await tts.speakText(
      sampleText,
      voiceType: voiceType,
      customVoiceName: customName,
      customVoiceLocale: customLocale,
      volume: volume,
    );

    if (mounted && _playingSoundPath == keyPath) {
      setState(() {
        _playingSoundPath = null;
      });
    }
  }

  void _toggleTonePreview(
    BuildContext context,
    String soundPath, {
    double volume = 0.8,
  }) async {
    // Tone Preview is dedicated exclusively to tones/songs and never invokes TTS speech.
    final tts = TtsService();
    await tts.stop(); // Silence any active TTS preview

    if (_playingSoundPath == soundPath) {
      await _audioPlayer.stop();
      if (mounted) {
        setState(() {
          _playingSoundPath = null;
        });
      }
      AppSnackbar.info(
        title: 'Playback Stopped',
        message: 'Alarm tone preview stopped.',
      );
      return;
    }

    await _audioPlayer.stop();

    if (mounted) {
      setState(() {
        _playingSoundPath = soundPath;
      });
    }

    try {
      await _audioPlayer.setVolume(volume);
      if (soundPath.startsWith('assets/')) {
        await _audioPlayer.play(
          AssetSource(soundPath.replaceFirst('assets/', '')),
        );
      } else {
        await _audioPlayer.play(DeviceFileSource(soundPath));
      }
      AppSnackbar.info(
        title: 'Tone Preview',
        message: 'Playing ${_getSoundTitle(soundPath)}...',
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _playingSoundPath = null;
        });
      }
      AppSnackbar.error(
        'Playback Error',
        description: 'Unable to play alarm sound preview.',
      );
    }
  }

  Future<void> _pickCustomAudioFile(
    BuildContext context,
    SettingsProvider provider,
    NotificationSettings notifications,
  ) async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.audio);

      if (result.isNotEmpty && result.first.path != null) {
        final name = result.first.name;
        final durablePath = await CustomAudioStorage.persistPickedAudioFile(
          sourcePath: result.first.path!,
          fileName: name,
        );
        final cleanTitle = name.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '');
        await CustomAudioStorage.addCustomTrack(
          path: durablePath,
          title: cleanTitle.isNotEmpty ? cleanTitle : name,
        );
        await provider.updateNotifications(
          notifications.copyWith(
            customAlarmSound: durablePath,
            alarmSoundType: 'custom',
            useTTS: false,
          ),
        );
        AppSnackbar.success(
          'Custom Song Selected',
          description: 'Alarm sound set to: $name',
        );
      }
    } catch (e, s) {
      logE('Audio file selection error', error: e, stackTrace: s);
      AppSnackbar.error(
        'File Selection Error',
        description: 'Could not select the audio file. Please try again.',
      );
    }
  }

  void _showCustomVoicePicker(
    BuildContext context,
    SettingsProvider provider,
    NotificationSettings notifications,
  ) async {
    final result = await TtsVoiceSelectorBottomSheet.show(
      context,
      currentVoiceName: notifications.customTtsVoiceName,
      volume: notifications.alarmVolume,
    );

    if (result != null && context.mounted) {
      final rawName = result['name'] ?? '';
      final rawLocale = result['locale'] ?? '';
      await provider.updateNotifications(
        notifications.copyWith(
          ttsVoice: 'custom',
          customTtsVoiceName: rawName,
          customTtsVoiceLocale: rawLocale,
          alarmSoundType: 'tts',
          useTTS: true,
        ),
      );
      if (context.mounted) {
        _toggleTtsVoicePreview(
          context,
          'custom',
          customName: rawName,
          customLocale: rawLocale,
          volume: notifications.alarmVolume,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('General Notifications'),
          centerTitle: true,
        ),
        body: Consumer<SettingsProvider>(
          builder: (context, provider, child) {
            final notifications = provider.notifications;
            final channels = notifications.channels;

            final bool isAlarmActive = notifications.useAlarm;
            final bool isSoundActive =
                notifications.sound && !notifications.useAlarm;
            final bool isVibrationActive =
                notifications.vibration &&
                !notifications.useAlarm &&
                !notifications.sound;

            return ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                // 1. MASTER TOGGLE
                SettingsCard(
                  margin: const EdgeInsets.all(16),
                  children: [
                    SettingsSwitchTile(
                      icon: Icons.notifications_active_outlined,
                      iconColor: provider.notificationsEnabled
                          ? Colors.green
                          : null,
                      title: 'Enable Notifications',
                      subtitle:
                          'Master toggle for all notifications and alarms',
                      value: provider.notificationsEnabled,
                      isLoading: provider.isLoadingFor('notifications'),
                      onChanged: (_) => provider.toggleNotifications(),
                    ),
                  ],
                ),

                if (provider.notificationsEnabled) ...[
                  // 2. MUTUALLY EXCLUSIVE ALERT DELIVERY MODE
                  const SettingsSectionHeader(
                    title: 'Alert Delivery Mode (Choose One)',
                    subtitle:
                        'Only one mode active at a time to prevent conflicts',
                    icon: Icons.notifications_active_outlined,
                  ),
                  SettingsCard(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          children: [
                            _buildDeliveryOptionTile(
                              context,
                              title: 'Full-Screen Alarm',
                              subtitle:
                                  'Full-screen alarm with 2 buttons: Disable & Open related screen',
                              icon: Icons.alarm_outlined,
                              iconColor: Colors.amber[700],
                              isSelected: isAlarmActive,
                              onTap: () async {
                                await provider.setAlertDeliveryMode('alarm');
                                await _checkAlarmPermissions();
                                if ((!_canFullScreen || !_canOverlay) &&
                                    context.mounted) {
                                  _showPermissionExplanationDialog(context);
                                }
                              },
                            ),
                            if (isAlarmActive &&
                                (!_canFullScreen || !_canOverlay))
                              Container(
                                margin: const EdgeInsets.only(
                                  top: 8,
                                  bottom: 4,
                                ),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.amber.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          color:
                                              Theme.of(context).brightness ==
                                                  Brightness.dark
                                              ? Colors.amber[300]
                                              : Colors.amber[800],
                                          size: 20,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Permission Needed to Pop Up Full-Screen',
                                            style: TextStyle(
                                              color:
                                                  Theme.of(context).brightness ==
                                                      Brightness.dark
                                                  ? Colors.amber[300]
                                                  : Colors.amber[900],
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'On Android 14+, alarms are demoted to notification shade items unless granted permission to display over lockscreen and other apps.',
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                        fontSize: 12,
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (!_canFullScreen)
                                          ElevatedButton.icon(
                                            onPressed: () async {
                                              await AlarmManagerService.openFullScreenIntentSettings();
                                            },
                                            icon: const Icon(
                                              Icons.fullscreen,
                                              size: 16,
                                            ),
                                            label: const Text(
                                              'Allow Full Screen',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  Colors.amber[700],
                                              foregroundColor: Colors.white,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                          ),
                                        if (!_canOverlay)
                                          ElevatedButton.icon(
                                            onPressed: () async {
                                              await AlarmManagerService.openOverlaySettings();
                                            },
                                            icon: const Icon(
                                              Icons.layers_outlined,
                                              size: 16,
                                            ),
                                            label: const Text(
                                              'Allow Display Over Apps',
                                              style: TextStyle(fontSize: 12),
                                            ),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  Colors.amber[700],
                                              foregroundColor: Colors.white,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 8,
                                                  ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 8),
                            _buildDeliveryOptionTile(
                              context,
                              title: 'Notification Sound',
                              subtitle:
                                  'Standard push notification with sound alert',
                              icon: Icons.volume_up_outlined,
                              iconColor: Colors.blue,
                              isSelected: isSoundActive,
                              onTap: () =>
                                  provider.setAlertDeliveryMode('sound'),
                            ),
                            const SizedBox(height: 8),
                            _buildDeliveryOptionTile(
                              context,
                              title: 'Vibration Only',
                              subtitle:
                                  'Silent push notification with vibration alert',
                              icon: Icons.vibration_outlined,
                              iconColor: Colors.purple,
                              isSelected: isVibrationActive,
                              onTap: () =>
                                  provider.setAlertDeliveryMode('vibration'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // 3. ALARM VOLUME CONTROLLER SLIDER (Low to High)
                  if (notifications.useAlarm)
                    _VolumeSliderWidget(
                      notifications: notifications,
                      provider: provider,
                      audioPlayer: _audioPlayer,
                    ),

                  // 4. ALARM WORKING MODES (Only visible when Full-Screen Alarm is selected)
                  if (notifications.useAlarm) ...[
                    SettingsSectionHeader(
                      title: 'Alarm Working Modes',
                      subtitle: 'Manage Alarm Working Modes',
                      icon: Icons.tune,
                    ),
                    SettingsCard(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // OPTION 1: Preset Tones & Custom Songs
                              _buildModeTile(
                                context,
                                title: 'Alarm Tones & Custom Songs',
                                subtitle:
                                    'Choose from app preset tones or select any song from device',
                                icon: Icons.music_note_outlined,
                                isSelected: !notifications.useTTS,
                                onTap: () {
                                  provider.updateNotifications(
                                    notifications.copyWith(
                                      alarmSoundType: 'custom',
                                      useTTS: false,
                                    ),
                                  );
                                },
                              ),

                              if (!notifications.useTTS)
                                _buildPresetTonesSection(
                                  context,
                                  provider,
                                  notifications,
                                ),

                              const SizedBox(height: 8),

                              // OPTION 2: Spoken Voice Announcement
                              _buildModeTile(
                                context,
                                title: 'Spoken Voice Announcement',
                                subtitle:
                                    'App reads your task title and details out loud',
                                icon: Icons.record_voice_over_outlined,
                                isSelected: notifications.useTTS,
                                onTap: () {
                                  provider.updateNotifications(
                                    notifications.copyWith(
                                      alarmSoundType: 'tts',
                                      useTTS: true,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),

                        // TTS Voice Options (1. Male, 2. Female, 3. User Selected Custom)
                        if (notifications.useTTS)
                          _buildTtsVoiceSection(
                            context,
                            provider,
                            notifications,
                          ),
                      ],
                    ),
                  ],

                  if (notifications.useAlarm) ...[
                    SettingsSectionHeader(
                      title: 'Alarm Enabled Modules',
                      subtitle: 'Manage Alarm Enabled Modules',
                      icon: Icons.category_outlined,
                    ),
                    SettingsCard(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Text(
                            'Select which modules will trigger a full-screen alarm. Unselected modules will show as standard push notifications.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        Builder(
                          builder: (context) {
                            final allModulesList = [
                              {'id': 'day_task', 'name': 'Day Task'},
                              {'id': 'weekly_task', 'name': 'Weekly Task'},
                              {'id': 'long_goal', 'name': 'Long Goal'},
                              {'id': 'bucket', 'name': 'Bucket'},
                              {'id': 'diary', 'name': 'Diary'},
                            ];
                            final allModuleIds = allModulesList
                                .map((m) => m['id']!)
                                .toList();

                            // Checked if ALL modules are currently in the list
                            allModuleIds.every(
                              (m) => notifications.alarmModules.contains(m),
                            );

                            return Column(
                              children: [
                                const Divider(height: 1),
                                ...allModulesList.map((module) {
                                  final isEnabled = notifications.alarmModules
                                      .contains(module['id']);
                                  return CheckboxListTile(
                                    title: Text(module['name']!),
                                    value: isEnabled,
                                    onChanged: (val) {
                                      final current = List<String>.from(
                                        notifications.alarmModules,
                                      );
                                      if (val == true) {
                                        current.add(module['id']!);
                                      } else {
                                        current.remove(module['id']!);
                                      }
                                      provider.updateNotifications(
                                        notifications.copyWith(
                                          alarmModules: current,
                                        ),
                                      );
                                    },
                                  );
                                }),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ],

                  // 5. QUIET HOURS
                  SettingsSectionHeader(
                    title: 'Quiet Hours',
                    subtitle: 'Manage Quiet Hours',
                    icon: Icons.do_not_disturb_outlined,
                  ),
                  SettingsCard(
                    children: [
                      SettingsSwitchTile(
                        icon: Icons.bedtime_outlined,
                        title: 'Enable quiet hours',
                        subtitle: 'Silence notifications during set times',
                        value: notifications.quietHours.enabled,
                        onChanged: (value) {
                          provider.setQuietHours(enabled: value);
                        },
                      ),
                      if (notifications.quietHours.enabled) ...[
                        SettingsTimeTile(
                          icon: Icons.access_time,
                          title: 'Start time',
                          value: TimePickerHelper.parseTimeStringOrDefault(
                            notifications.quietHours.start,
                            defaultTime: const TimeOfDay(hour: 22, minute: 0),
                          ),
                          onChanged: (time) {
                            provider.setQuietHours(
                              enabled: true,
                              startTime: TimePickerHelper.format24Hour(time),
                            );
                          },
                        ),
                        SettingsTimeTile(
                          icon: Icons.access_time_filled,
                          title: 'End time',
                          value: TimePickerHelper.parseTimeStringOrDefault(
                            notifications.quietHours.end,
                            defaultTime: const TimeOfDay(hour: 7, minute: 0),
                          ),
                          onChanged: (time) {
                            provider.setQuietHours(
                              enabled: true,
                              endTime: TimePickerHelper.format24Hour(time),
                            );
                          },
                        ),
                      ],
                    ],
                  ),

                  // 6. SYSTEM NOTIFICATIONS
                  SettingsSectionHeader(
                    title: 'System Notifications',
                    subtitle: 'Manage System Notifications',
                    icon: Icons.system_update_outlined,
                  ),
                  SettingsCard(
                    children: [
                      SettingsSwitchTile(
                        icon: Icons.system_update_outlined,
                        title: 'System alerts',
                        subtitle: 'Updates, security & critical alerts',
                        value: channels.system.enabled,
                        onChanged: (value) {
                          provider.setNotificationChannel(
                            channel: 'system',
                            enabled: value,
                          );
                        },
                      ),
                    ],
                  ),
                ],

                // Info Banner for disabled notifications
                if (!provider.notificationsEnabled)
                  const SettingsInfoBanner(
                    icon: Icons.notifications_off_outlined,
                    title: 'Notifications and Alarms are disabled',
                    message:
                        'All push notifications, full-screen alarms, TTS voice announcements, and sound alerts are completely turned off.',
                    color: Colors.orange,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildPresetTonesSection(
    BuildContext context,
    SettingsProvider provider,
    NotificationSettings notifications,
  ) {
    final theme = Theme.of(context);
    final isCustomAudio =
        !_presetTones.containsKey(notifications.customAlarmSound) &&
        notifications.customAlarmSound != 'assets/sounds/alarm_default.mp3';
    final isCustomPlaying = _playingSoundPath == notifications.customAlarmSound;
    final isCustomActive = isCustomAudio && !notifications.useTTS;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Built-in Preset Tones',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          ..._presetTones.entries.map((entry) {
            final path = entry.key;
            final title = entry.value;
            final isCurrentlySet =
                notifications.customAlarmSound == path ||
                (notifications.customAlarmSound ==
                        'assets/sounds/alarm_default.mp3' &&
                    path == 'assets/sounds/gentle_chime.mp3');
            final isPlaying = _playingSoundPath == path;

            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: isCurrentlySet
                    ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.15,
                      ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isCurrentlySet
                      ? theme.colorScheme.primary
                      : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  leading: Icon(
                    Icons.music_note,
                    color: isCurrentlySet
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  title: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: isCurrentlySet
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: isCurrentlySet ? theme.colorScheme.primary : null,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          isPlaying
                              ? Icons.stop_circle
                              : Icons.play_circle_fill,
                          color: isPlaying ? Colors.red : Colors.blue,
                          size: 24,
                        ),
                        onPressed: () async {
                          await provider.updateNotifications(
                            notifications.copyWith(
                              customAlarmSound: path,
                              alarmSoundType: 'custom',
                              useTTS: false,
                            ),
                          );
                          if (!context.mounted) return;
                          _toggleTonePreview(
                            context,
                            path,
                            volume: notifications.alarmVolume,
                          );
                        },
                        tooltip: isPlaying ? 'Stop Preview' : 'Play Preview',
                      ),
                      const SizedBox(width: 4),
                      if (isCurrentlySet && !notifications.useTTS)
                        Icon(
                          Icons.check_circle,
                          color: theme.colorScheme.primary,
                          size: 22,
                        ),
                    ],
                  ),
                  onTap: () async {
                    await provider.updateNotifications(
                      notifications.copyWith(
                        customAlarmSound: path,
                        alarmSoundType: 'custom',
                        useTTS: false,
                      ),
                    );
                  },
                ),
              ),
            );
          }),
          const SizedBox(height: 10),

          // Custom File / Song Section
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isCustomActive
                  ? theme.colorScheme.primaryContainer.withValues(alpha: 0.25)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.2,
                    ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isCustomActive
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                width: isCustomActive ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isCustomAudio) ...[
                  Row(
                    children: [
                      Icon(
                        Icons.audiotrack,
                        color: theme.colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Custom Device Audio File',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              _getSoundTitle(notifications.customAlarmSound),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isCustomActive)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Active',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: () => _pickCustomAudioFile(
                          context,
                          provider,
                          notifications,
                        ),
                        icon: const Icon(Icons.folder_open, size: 18),
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            isCustomAudio
                                ? 'Change Song'
                                : 'Pick Song from Device',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    ),
                    if (isCustomAudio) ...[
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        onPressed: () => _toggleTonePreview(
                          context,
                          notifications.customAlarmSound,
                          volume: notifications.alarmVolume,
                        ),
                        icon: Icon(
                          isCustomPlaying ? Icons.stop : Icons.play_arrow,
                        ),
                        tooltip: isCustomPlaying
                            ? 'Stop Preview'
                            : 'Preview Custom Song',
                      ),
                      const SizedBox(width: 4),
                      IconButton.outlined(
                        style: IconButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                        ),
                        onPressed: () async {
                          await _audioPlayer.stop();
                          if (mounted) {
                            setState(() {
                              _playingSoundPath = null;
                            });
                          }
                          await provider.updateNotifications(
                            notifications.copyWith(
                              customAlarmSound:
                                  'assets/sounds/gentle_chime.mp3',
                              alarmSoundType: 'custom',
                              useTTS: false,
                            ),
                          );
                          AppSnackbar.info(
                            title: 'Custom Song Removed',
                            message: 'Reverted back to Gentle Chime (Default).',
                          );
                        },
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Discard Custom Song',
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTtsVoiceSection(
    BuildContext context,
    SettingsProvider provider,
    NotificationSettings notifications,
  ) {
    final theme = Theme.of(context);
    final isPlayingDemo =
        _playingSoundPath?.startsWith('tts_${notifications.ttsVoice}') ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Voice Options (3 Options)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildVoiceChip(
                context,
                label: '1. Male Voice',
                value: 'male',
                selectedValue: notifications.ttsVoice,
                onSelected: (selected) {
                  provider.updateNotifications(
                    notifications.copyWith(ttsVoice: 'male'),
                  );
                },
              ),
              _buildVoiceChip(
                context,
                label: '2. Female Voice',
                value: 'female',
                selectedValue: notifications.ttsVoice,
                onSelected: (selected) {
                  provider.updateNotifications(
                    notifications.copyWith(ttsVoice: 'female'),
                  );
                },
              ),
              _buildVoiceChip(
                context,
                label: '3. Custom System Voice',
                value: 'custom',
                selectedValue: notifications.ttsVoice,
                onSelected: (selected) {
                  _showCustomVoicePicker(context, provider, notifications);
                },
              ),
            ],
          ),
          if (notifications.ttsVoice == 'custom' &&
              notifications.customTtsVoiceName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Selected System Voice: ${_formatVoiceDisplayName(notifications.customTtsVoiceName, notifications.customTtsVoiceLocale)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: isPlayingDemo
                  ? theme.colorScheme.error
                  : theme.colorScheme.primaryContainer,
              foregroundColor: isPlayingDemo
                  ? theme.colorScheme.onError
                  : theme.colorScheme.onPrimaryContainer,
            ),
            onPressed: () => _toggleTtsVoicePreview(
              context,
              notifications.ttsVoice,
              customName: notifications.customTtsVoiceName,
              customLocale: notifications.customTtsVoiceLocale,
              volume: notifications.alarmVolume,
            ),
            icon: Icon(
              isPlayingDemo ? Icons.stop_circle : Icons.volume_up,
              size: 18,
            ),
            label: Text(isPlayingDemo ? 'Stop Voice Demo' : 'Play Voice Demo'),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryOptionTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    Color? iconColor,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.3,
                ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? theme.colorScheme.primary : Colors.transparent,
            width: isSelected ? 2.0 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: (iconColor ?? theme.colorScheme.primary).withValues(
                  alpha: 0.15,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: isSelected
                    ? theme.colorScheme.primary
                    : (iconColor ?? theme.colorScheme.primary),
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeTile(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected
                ? theme.colorScheme.primaryContainer.withValues(alpha: 0.4)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.2,
                  ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? theme.colorScheme.primary
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                color: isSelected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVoiceChip(
    BuildContext context, {
    required String label,
    required String value,
    required String selectedValue,
    required ValueChanged<bool> onSelected,
  }) {
    final isSelected = value == selectedValue;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: onSelected,
      avatar: isSelected ? const Icon(Icons.check, size: 16) : null,
    );
  }

  String _formatVoiceDisplayName(String rawName, String rawLocale) {
    final cleanLocale = rawLocale.replaceAll('_', '-').trim();
    final parts = cleanLocale.split('-');
    final langCode = parts.isNotEmpty ? parts[0].toLowerCase() : '';
    final countryCode = parts.length > 1 ? parts[1].toUpperCase() : '';

    const languages = {
      'en': 'English',
      'hi': 'Hindi',
      'es': 'Spanish',
      'fr': 'French',
      'de': 'German',
      'it': 'Italian',
      'ja': 'Japanese',
      'ko': 'Korean',
      'zh': 'Chinese',
      'cmn': 'Chinese (Mandarin)',
      'yue': 'Cantonese',
      'ar': 'Arabic',
      'ru': 'Russian',
      'pt': 'Portuguese',
      'ur': 'Urdu',
      'bn': 'Bengali',
      'pa': 'Punjabi',
      'ta': 'Tamil',
      'te': 'Telugu',
      'mr': 'Marathi',
      'gu': 'Gujarati',
      'kn': 'Kannada',
      'ml': 'Malayalam',
      'uk': 'Ukrainian',
      'sv': 'Swedish',
      'nl': 'Dutch',
      'pl': 'Polish',
      'tr': 'Turkish',
      'vi': 'Vietnamese',
      'th': 'Thai',
      'id': 'Indonesian',
      'cy': 'Welsh',
    };

    const countries = {
      'US': 'United States',
      'GB': 'United Kingdom',
      'IN': 'India',
      'CA': 'Canada',
      'AU': 'Australia',
      'NZ': 'New Zealand',
      'DE': 'Germany',
      'FR': 'France',
      'ES': 'Spain',
      'IT': 'Italy',
      'JP': 'Japan',
      'KR': 'South Korea',
      'CN': 'China',
      'TW': 'Taiwan',
      'HK': 'Hong Kong',
      'PK': 'Pakistan',
      'BD': 'Bangladesh',
      'UA': 'Ukraine',
      'SE': 'Sweden',
    };

    String langName =
        languages[langCode] ??
        (langCode.isNotEmpty ? langCode.toUpperCase() : 'Voice');
    String countryName = countries[countryCode] ?? countryCode;

    if (countryName.isNotEmpty) {
      return '$langName ($countryName)';
    }
    return langName;
  }

  String _getSoundTitle(String path) {
    if (_presetTones.containsKey(path)) {
      return _presetTones[path]!;
    }
    if (path.isEmpty || path == 'assets/sounds/alarm_default.mp3') {
      return 'Gentle Chime (Default)';
    }
    return path.split(Platform.pathSeparator).last;
  }
}

class _VolumeSliderWidget extends StatefulWidget {
  final NotificationSettings notifications;
  final SettingsProvider provider;
  final AudioPlayer audioPlayer;

  const _VolumeSliderWidget({
    required this.notifications,
    required this.provider,
    required this.audioPlayer,
  });

  @override
  State<_VolumeSliderWidget> createState() => _VolumeSliderWidgetState();
}

class _VolumeSliderWidgetState extends State<_VolumeSliderWidget> {
  late double _currentVolume;

  @override
  void initState() {
    super.initState();
    _currentVolume = widget.notifications.alarmVolume.clamp(0.0, 1.0);
  }

  @override
  void didUpdateWidget(covariant _VolumeSliderWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notifications.alarmVolume !=
        widget.notifications.alarmVolume) {
      _currentVolume = widget.notifications.alarmVolume.clamp(0.0, 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final volumePercent = (_currentVolume * 100).round();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.3,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  volumePercent == 0
                      ? Icons.volume_off
                      : (volumePercent < 50
                            ? Icons.volume_down
                            : Icons.volume_up),
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Alarm Volume Controller',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Control sound level from low to high (0% - 100%)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$volumePercent%',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text(
                  'Low',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _currentVolume,
                    min: 0.0,
                    max: 1.0,
                    divisions: 20,
                    label: '$volumePercent%',
                    onChanged: (newVolume) {
                      setState(() {
                        _currentVolume = newVolume;
                      });
                      widget.audioPlayer.setVolume(newVolume);
                    },
                    onChangeEnd: (finalVolume) {
                      widget.provider.updateNotifications(
                        widget.notifications.copyWith(alarmVolume: finalVolume),
                      );
                    },
                  ),
                ),
                const Text(
                  'High',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
