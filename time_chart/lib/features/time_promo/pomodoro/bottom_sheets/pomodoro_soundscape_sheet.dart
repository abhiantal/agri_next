// ============================================================
// FILE: lib/features/pomodoro/bottom_sheets/pomodoro_soundscape_sheet.dart
// PURPOSE: Audio Center for Pomodoro (Default Tones, Custom Songs, TTS Coach, Soundscapes)
// STYLED AFTER: lib/features/notes/bottom_sheet/note_actions_bottom_sheet.dart
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../models/pomodoro_session_model.dart';
import '../providers/pomodoro_provider.dart';

class PomodoroSoundscapeSheet extends StatefulWidget {
  const PomodoroSoundscapeSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => const PomodoroSoundscapeSheet(),
    );
  }

  @override
  State<PomodoroSoundscapeSheet> createState() =>
      _PomodoroSoundscapeSheetState();
}

class _PomodoroSoundscapeSheetState extends State<PomodoroSoundscapeSheet> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  final TtsService _ttsService = TtsService();
  StreamSubscription? _playerCompleteSub;

  int _selectedTab =
      0; // 0: Default Tones, 1: Custom Songs, 2: TTS Coach, 3: Soundscapes
  String? _currentlyPlayingPath;
  bool _isPlayingTtsDemo = false;
  String? _playingTtsVoiceType;
  late final TextEditingController _sentenceController;

  static const Map<String, String> _presetTones = {
    'assets/sounds/gentle_chime.mp3': 'Gentle Chime (Default)',
    'assets/sounds/morning_breeze.mp3': 'Morning Breeze',
    'assets/sounds/classic_alarm.mp3': 'Classic Alarm',
    'assets/sounds/digital_bell.mp3': 'Digital Bell',
    'assets/sounds/alarm_default.mp3': 'Cyber Alarm Default',
  };

  @override
  void initState() {
    super.initState();
    final pomodoro = context.read<PomodoroProvider>();
    _sentenceController = TextEditingController(text: pomodoro.ttsSentence);
    _playerCompleteSub = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() => _currentlyPlayingPath = null);
      }
    });
  }

  @override
  void dispose() {
    _playerCompleteSub?.cancel();
    _sentenceController.dispose();
    _audioPlayer.stop();
    _audioPlayer.dispose();
    _ttsService.stop();
    super.dispose();
  }

  Future<void> _toggleTonePreview(String path) async {
    HapticFeedback.selectionClick();
    if (_currentlyPlayingPath == path) {
      await _audioPlayer.stop();
      if (mounted) {
        setState(() => _currentlyPlayingPath = null);
      }
      return;
    }

    await _audioPlayer.stop();
    await _ttsService.stop();
    setState(() {
      _isPlayingTtsDemo = false;
      _currentlyPlayingPath = path;
    });

    try {
      if (path.startsWith('assets/')) {
        final clean = path.replaceFirst('assets/', '');
        await _audioPlayer.play(AssetSource(clean), volume: 1.0);
      } else {
        await _audioPlayer.play(DeviceFileSource(path), volume: 1.0);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _currentlyPlayingPath = null);
      }
    }
  }

  Future<void> _toggleTtsPreview(
    String voiceType,
    PomodoroProvider pomodoro,
  ) async {
    HapticFeedback.selectionClick();
    if (_isPlayingTtsDemo && _playingTtsVoiceType == voiceType) {
      await _ttsService.stop();
      if (mounted) {
        setState(() {
          _isPlayingTtsDemo = false;
          _playingTtsVoiceType = null;
        });
      }
      return;
    }

    await _audioPlayer.stop();
    await _ttsService.stop();
    if (mounted) {
      setState(() {
        _currentlyPlayingPath = null;
        _isPlayingTtsDemo = true;
        _playingTtsVoiceType = voiceType;
      });
    }

    final message = _sentenceController.text.trim().isNotEmpty
        ? _sentenceController.text.trim()
        : pomodoro.ttsSentence;

    try {
      await _ttsService.speakText(
        message,
        voiceType: voiceType,
        customVoiceName: pomodoro.customTtsVoiceName,
        customVoiceLocale: pomodoro.customTtsVoiceLocale,
      );
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isPlayingTtsDemo = false;
        _playingTtsVoiceType = null;
      });
    }
  }

  Future<void> _pickCustomAudio(PomodoroProvider pomodoro) async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.audio);
      if (result.isNotEmpty && result.first.path != null) {
        final path = result.first.path!;
        final name = result.first.name;
        await pomodoro.setAlarmTone(path, displayName: name);
        HapticFeedback.mediumImpact();
      }
    } catch (_) {}
  }

  void _showSystemVoicePicker(PomodoroProvider pomodoro) async {
    final voices = await _ttsService.getAvailableVoices();
    if (!mounted) return;

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollController) {
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: Material(
                color: colorScheme.surface,
                child: Column(
                  children: [
                    StandardBottomSheetHeader(
                      title: 'Select Device Voice',
                      icon: Icons.record_voice_over_rounded,
                      showDragHandle: true,
                      showDivider: true,
                    ),
                    Expanded(
                      child: ListView.builder(
                        controller: scrollController,
                        itemCount: voices.length,
                        itemBuilder: (_, index) {
                          final v = voices[index];
                          final name = v['name'] ?? '';
                          final locale = v['locale'] ?? '';
                          final isSelected =
                              pomodoro.customTtsVoiceName == name;

                          return ListTile(
                            title: Text(
                              name,
                              style: const TextStyle(fontSize: 14),
                            ),
                            subtitle: Text(
                              locale,
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: isSelected
                                ? Icon(
                                    Icons.check_circle,
                                    color: colorScheme.primary,
                                  )
                                : null,
                            onTap: () {
                              pomodoro.setTtsSettings(
                                enabled: true,
                                voiceType: 'custom',
                                customVoiceName: name,
                                customVoiceLocale: locale,
                              );
                              Navigator.pop(ctx);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Audio & Sound Center',
                    subtitle:
                        'Alarm tones, custom songs, TTS coach & soundscapes',
                    icon: Icons.graphic_eq_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Tab / Filter Switcher Capsule
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        _buildFilterButton('Tones', 0),
                        _buildFilterButton('Songs', 1),
                        _buildFilterButton('TTS', 2),
                        _buildFilterButton('Soundscapes', 3),
                      ],
                    ),
                  ),

                  // Main Audio List Body
                  Expanded(
                    child: Consumer<PomodoroProvider>(
                      builder: (context, pomodoro, _) {
                        return ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          children: [
                            if (_selectedTab == 0)
                              _buildDefaultTonesTab(
                                pomodoro,
                                theme,
                                colorScheme,
                                isDark,
                              ),
                            if (_selectedTab == 1)
                              _buildCustomSoundsTab(
                                pomodoro,
                                theme,
                                colorScheme,
                                isDark,
                              ),
                            if (_selectedTab == 2)
                              _buildTtsCoachTab(
                                pomodoro,
                                theme,
                                colorScheme,
                                isDark,
                              ),
                            if (_selectedTab == 3)
                              _buildSoundscapesTab(
                                pomodoro,
                                theme,
                                colorScheme,
                                isDark,
                              ),
                          ],
                        );
                      },
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: colorScheme.outline.withValues(alpha: 0.15),
                  ),

                  // Actions Footer (Cancel & Save Settings)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () {
                              _audioPlayer.stop();
                              _ttsService.stop();
                              Navigator.pop(context);
                            },
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colorScheme.primary,
                              foregroundColor: colorScheme.onPrimary,
                            ),
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              _audioPlayer.stop();
                              _ttsService.stop();
                              if (_sentenceController.text.trim().isNotEmpty) {
                                context.read<PomodoroProvider>().setTtsSentence(
                                  _sentenceController.text.trim(),
                                );
                              }
                              Navigator.pop(context);
                            },
                            child: const Text(
                              'Save Settings',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilterButton(String label, int index) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSelected = _selectedTab == index;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _selectedTab = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Tab 0: Default Tones
  Widget _buildDefaultTonesTab(
    PomodoroProvider pomodoro,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _presetTones.entries.map((entry) {
        final path = entry.key;
        final title = entry.value;
        final isSelected = pomodoro.alarmTonePath == path;
        final isPlaying = _currentlyPlayingPath == path;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () {
                pomodoro.setAlarmTone(path);
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? colorScheme.surfaceContainer
                      : colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.outlineVariant.withValues(alpha: 0.25),
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00F2FE).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.music_note_rounded,
                        color: Color(0xFF00F2FE),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Built-in alert sound for sprint completion',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Play / Stop Preview Button
                    IconButton(
                      icon: Icon(
                        isPlaying
                            ? Icons.stop_circle_rounded
                            : Icons.play_circle_fill_rounded,
                        color: isPlaying
                            ? Colors.redAccent
                            : colorScheme.primary,
                        size: 26,
                      ),
                      onPressed: () => _toggleTonePreview(path),
                      tooltip: isPlaying ? 'Stop' : 'Preview',
                    ),
                    const SizedBox(width: 4),
                    if (isSelected)
                      Icon(
                        Icons.check_circle_rounded,
                        color: colorScheme.primary,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  /// Tab 1: Custom Sounds (Pick audio file from device)
  Widget _buildCustomSoundsTab(
    PomodoroProvider pomodoro,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final hasCustomAudio =
        pomodoro.customAudioName != null &&
        !pomodoro.alarmTonePath.startsWith('assets/');
    final isCustomPlaying = _currentlyPlayingPath == pomodoro.alarmTonePath;

    return Column(
      children: [
        if (hasCustomAudio) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark
                  ? colorScheme.surfaceContainer
                  : colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colorScheme.primary, width: 1.5),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.audio_file_rounded,
                    color: Color(0xFF10B981),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              pomodoro.customAudioName ?? 'Custom Song',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'ACTIVE',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                color: colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Device Storage Audio',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    isCustomPlaying
                        ? Icons.stop_circle_rounded
                        : Icons.play_circle_fill_rounded,
                    color: isCustomPlaying
                        ? Colors.redAccent
                        : colorScheme.primary,
                    size: 26,
                  ),
                  onPressed: () => _toggleTonePreview(pomodoro.alarmTonePath),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Colors.redAccent,
                  ),
                  onPressed: () {
                    pomodoro.setAlarmTone('assets/sounds/gentle_chime.mp3');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Pick New Custom Song Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surfaceContainer : colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.folder_open_rounded,
                  size: 32,
                  color: colorScheme.primary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Import Audio from Device',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Select your favorite motivational song or audio track from local files',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton.icon(
                  onPressed: () => _pickCustomAudio(pomodoro),
                  icon: const Icon(Icons.library_music_rounded, size: 18),
                  label: const Text(
                    'Pick Audio File',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Tab 2: TTS Voice Coach
  Widget _buildTtsCoachTab(
    PomodoroProvider pomodoro,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    final voices = [
      {
        'id': 'mentor',
        'label': 'Mentor Voice',
        'desc': 'Energetic discipline & flow coach',
      },
      {
        'id': 'male',
        'label': 'Male Voice',
        'desc': 'Deep, resonant focus reminders',
      },
      {
        'id': 'female',
        'label': 'Female Voice',
        'desc': 'Calm, soothing mindfulness prompts',
      },
      {
        'id': 'custom',
        'label': 'Custom System Voice',
        'desc': 'Installed device TTS voice',
      },
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Enable TTS Switch Tile
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surfaceContainer : colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.campaign_rounded,
                  color: colorScheme.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spoken Announcements',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Voice coach announces session completion',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: pomodoro.useTts,
                activeThumbColor: colorScheme.primary,
                onChanged: (val) {
                  pomodoro.setTtsSettings(
                    enabled: val,
                    voiceType: pomodoro.ttsVoiceType,
                  );
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // TTS MOTIVATIONAL SENTENCE SECTION
        const SizedBox(height: 14),

        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'MOTIVATIONAL COMPLETION SENTENCE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  const defaultSentence =
                      'Focus sprint completed! Stellar discipline, take a well-earned break.';
                  _sentenceController.text = defaultSentence;
                  pomodoro.setTtsSentence(defaultSentence);
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Text(
                    'Reset Default',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),

        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? colorScheme.surfaceContainer : colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _sentenceController,
                maxLines: 2,
                minLines: 1,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Enter completion sentence spoken by TTS...',
                  hintStyle: TextStyle(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: isDark
                      ? colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.4,
                        )
                      : colorScheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    onPressed: () {
                      _sentenceController.clear();
                      pomodoro.setTtsSentence('');
                    },
                  ),
                ),
                onChanged: (val) {
                  pomodoro.setTtsSentence(val);
                },
              ),
              const SizedBox(height: 10),
              Text(
                'QUICK PRESETS (TAP TO SELECT)',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: colorScheme.onSurfaceVariant,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children:
                    [
                      '🏆 Stellar discipline! Take a well-earned break.',
                      '⚡ Focus sprint completed! Great execution.',
                      '🧘 Session complete! Step away and recharge.',
                      '🎯 Deep work block verified! Stellar progress.',
                    ].map((preset) {
                      return InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _sentenceController.text = preset;
                          pomodoro.setTtsSentence(preset);
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: colorScheme.primary.withValues(
                                alpha: 0.25,
                              ),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            preset,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? colorScheme.primary
                                  : colorScheme.onSurface,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'SELECT VOICE PERSONA & PREVIEW',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),

        ...voices.map((v) {
          final id = v['id']!;
          final label = v['label']!;
          final desc = v['desc']!;
          final isSelected = pomodoro.ttsVoiceType == id;
          final isThisVoicePlaying =
              _isPlayingTtsDemo && _playingTtsVoiceType == id;

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  if (id == 'custom') {
                    _showSystemVoicePicker(pomodoro);
                  } else {
                    pomodoro.setTtsSettings(enabled: true, voiceType: id);
                  }
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? colorScheme.surfaceContainer
                        : colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.outlineVariant.withValues(alpha: 0.25),
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFFF59E0B,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.record_voice_over_rounded,
                          color: Color(0xFFF59E0B),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: isSelected
                                    ? colorScheme.primary
                                    : colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              id == 'custom' &&
                                      pomodoro.customTtsVoiceName.isNotEmpty
                                  ? 'Active: ${pomodoro.customTtsVoiceName}'
                                  : desc,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Individual Preview Button on each voice
                      IconButton(
                        icon: Icon(
                          isThisVoicePlaying
                              ? Icons.stop_circle_rounded
                              : Icons.play_circle_fill_rounded,
                          color: isThisVoicePlaying
                              ? Colors.redAccent
                              : colorScheme.primary,
                          size: 26,
                        ),
                        onPressed: () => _toggleTtsPreview(id, pomodoro),
                        tooltip: isThisVoicePlaying ? 'Stop' : 'Preview Voice',
                      ),
                      const SizedBox(width: 4),
                      if (isSelected)
                        Icon(
                          Icons.check_circle_rounded,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  /// Tab 3: Ambient Soundscapes (Entitlement-Gated)
  Widget _buildSoundscapesTab(
    PomodoroProvider pomodoro,
    ThemeData theme,
    ColorScheme colorScheme,
    bool isDark,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'AMBIENT FOCUS SOUNDSCAPES',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ...AmbientSoundscape.values.map((s) {
          final isSelected = pomodoro.soundscape == s;
          final isFreeTierOption = s == AmbientSoundscape.none;

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  if (!isFreeTierOption &&
                      !EntitlementGuard.canAccessSoundscape(
                        context: context,
                        soundscapeId: s.name,
                      )) {
                    return;
                  }
                  pomodoro.setSoundscape(s);
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? colorScheme.surfaceContainer
                        : colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.outlineVariant.withValues(alpha: 0.25),
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color:
                              (isSelected
                                      ? colorScheme.primary
                                      : colorScheme.surfaceContainerHighest)
                                  .withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          s.icon,
                          color: isSelected
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    s.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: isSelected
                                          ? colorScheme.primary
                                          : colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                if (!isFreeTierOption) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withValues(
                                        alpha: 0.2,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'PRO',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.amber,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.description,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isSelected)
                        Icon(
                          Icons.check_circle_rounded,
                          color: colorScheme.primary,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}
