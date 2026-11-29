import 'package:flutter/material.dart';
import '../../../../widgets/standard_bottom_sheet_header.dart';
import '../../../../widgets/app_snackbar.dart';
import '../services/timekeeper_audio_service.dart';

class TimekeeperTonePickerSheet extends StatefulWidget {
  final String currentSoundPath;
  final String currentSoundTitle;
  final double initialVolume;
  final int initialGradualRamp;
  final ValueChanged<Map<String, dynamic>> onSelect;

  const TimekeeperTonePickerSheet({
    super.key,
    required this.currentSoundPath,
    required this.currentSoundTitle,
    this.initialVolume = 1.0,
    this.initialGradualRamp = 0,
    required this.onSelect,
  });

  static Future<void> show(
    BuildContext context, {
    required String currentSoundPath,
    required String currentSoundTitle,
    double initialVolume = 1.0,
    int initialGradualRamp = 0,
    required ValueChanged<Map<String, dynamic>> onSelect,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => TimekeeperTonePickerSheet(
        currentSoundPath: currentSoundPath,
        currentSoundTitle: currentSoundTitle,
        initialVolume: initialVolume,
        initialGradualRamp: initialGradualRamp,
        onSelect: onSelect,
      ),
    );
  }

  @override
  State<TimekeeperTonePickerSheet> createState() =>
      _TimekeeperTonePickerSheetState();
}

class _TimekeeperTonePickerSheetState extends State<TimekeeperTonePickerSheet> {
  late String _selectedPath;
  late String _selectedTitle;
  late double _volume;
  late int _gradualRampSeconds;

  @override
  void initState() {
    super.initState();
    _selectedPath = widget.currentSoundPath;
    _selectedTitle = widget.currentSoundTitle;
    _volume = widget.initialVolume;
    _gradualRampSeconds = widget.initialGradualRamp;
  }

  @override
  void dispose() {
    TimekeeperAudioService.instance.stopPreview();
    super.dispose();
  }

  void _preview(String path) {
    setState(() {
      _selectedPath = path;
    });
    TimekeeperAudioService.instance.previewSound(path, volume: _volume);
  }

  Future<void> _pickCustom() async {
    final res = await TimekeeperAudioService.instance.pickCustomSound();
    if (res != null && mounted) {
      setState(() {
        _selectedPath = res['path']!;
        _selectedTitle = res['title']!;
      });
      _preview(_selectedPath);
      AppSnackbar.success('Custom tone selected', description: res['title']);
    }
  }

  void _confirm() {
    widget.onSelect({
      'soundPath': _selectedPath,
      'soundTitle': _selectedTitle,
      'volume': _volume,
      'gradualRampSeconds': _gradualRampSeconds,
    });
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final currentlyPlaying =
        TimekeeperAudioService.instance.currentlyPreviewingPath;

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surface
            : colorScheme.surfaceContainerLowest,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StandardBottomSheetHeader(
              title: 'Alarm Sound & Volume',
              subtitle:
                  'Select ringtone, preview audio and adjust gentle wake-up',
              icon: Icons.music_note_rounded,
              iconColor: colorScheme.primary,
              iconBackgroundColor: colorScheme.primaryContainer,
            ),

            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.65,
              ),
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                shrinkWrap: true,
                children: [
                  // Volume Slider Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.45,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.outline.withValues(alpha: 0.15),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              _volume == 0
                                  ? Icons.volume_off_rounded
                                  : (_volume < 0.5
                                        ? Icons.volume_down_rounded
                                        : Icons.volume_up_rounded),
                              color: colorScheme.primary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Volume: ${(_volume * 100).round()}%',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                        Slider(
                          value: _volume,
                          min: 0.05,
                          max: 1.0,
                          divisions: 19,
                          activeColor: colorScheme.primary,
                          onChanged: (val) {
                            setState(() => _volume = val);
                            if (currentlyPlaying != null) {
                              TimekeeperAudioService.instance.previewSound(
                                currentlyPlaying,
                                volume: val,
                              );
                            }
                          },
                        ),

                        const SizedBox(height: 8),
                        // Gentle Wake-up Ramp
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Text(
                                'Gentle Wake-Up (Fade In):',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            DropdownButton<int>(
                              value: _gradualRampSeconds,
                              underline: const SizedBox.shrink(),
                              borderRadius: BorderRadius.circular(12),
                              items: const [
                                DropdownMenuItem(
                                  value: 0,
                                  child: Text('Instant'),
                                ),
                                DropdownMenuItem(
                                  value: 30,
                                  child: Text('30 sec'),
                                ),
                                DropdownMenuItem(
                                  value: 60,
                                  child: Text('1 min'),
                                ),
                                DropdownMenuItem(
                                  value: 120,
                                  child: Text('2 min'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _gradualRampSeconds = val);
                                }
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Pick from device button
                  OutlinedButton.icon(
                    onPressed: _pickCustom,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      side: BorderSide(
                        color: colorScheme.primary.withValues(alpha: 0.5),
                      ),
                    ),
                    icon: const Icon(Icons.folder_open_rounded, size: 20),
                    label: const Text(
                      'Choose from Device Storage',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),

                  const SizedBox(height: 14),

                  Text(
                    'BUILT-IN SOUNDS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.8,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  ...TimekeeperAudioService.defaultSounds.map((sound) {
                    final isSelected = _selectedPath == sound.assetPath;
                    final isPlaying = currentlyPlaying == sound.assetPath;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: isSelected
                            ? colorScheme.primaryContainer.withValues(
                                alpha: 0.4,
                              )
                            : colorScheme.surfaceContainerHighest.withValues(
                                alpha: 0.3,
                              ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: isSelected
                                ? colorScheme.primary.withValues(alpha: 0.6)
                                : Colors.transparent,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: IconButton(
                            icon: Icon(
                              isPlaying
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_fill_rounded,
                              color: isSelected
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              size: 32,
                            ),
                            onPressed: () => _preview(sound.assetPath),
                          ),
                          title: Text(
                            sound.title,
                            style: TextStyle(
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected
                                  ? colorScheme.onSurface
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                          subtitle: Text(
                            sound.description,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          trailing: isSelected
                              ? Icon(
                                  Icons.check_circle_rounded,
                                  color: colorScheme.primary,
                                )
                              : null,
                          onTap: () {
                            setState(() {
                              _selectedPath = sound.assetPath;
                              _selectedTitle = sound.title;
                            });
                            _preview(sound.assetPath);
                          },
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),

            // Pinned Bottom Save Button Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: isDark
                    ? colorScheme.surface
                    : colorScheme.surfaceContainerLowest,
                border: Border(
                  top: BorderSide(
                    color: colorScheme.outline.withValues(alpha: 0.12),
                  ),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: _confirm,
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
                    style: TextStyle(fontWeight: FontWeight.bold),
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
