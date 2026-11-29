// ============================================================
// FILE: lib/media_utility/media_studio/widgets/studio_audio_lab.dart
// PURPOSE: Full Audio Lab with Live Voiceover Recorder & Soundtrack Studio
// ============================================================

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../models/studio_media_model.dart';
import 'studio_waveform_visualizer.dart';
import '../../../../widgets/app_snackbar.dart';

class StudioAudioLab extends StatefulWidget {
  final StudioAudioTrack? attachedAudio;
  final ValueChanged<StudioAudioTrack?> onAudioChanged;
  final File? voiceoverFile;
  final ValueChanged<File?> onVoiceoverChanged;
  final double voiceoverVolume;
  final ValueChanged<double> onVoiceoverVolumeChanged;
  final double musicVolume;
  final ValueChanged<double> onMusicVolumeChanged;

  const StudioAudioLab({
    super.key,
    required this.attachedAudio,
    required this.onAudioChanged,
    required this.voiceoverFile,
    required this.onVoiceoverChanged,
    required this.voiceoverVolume,
    required this.onVoiceoverVolumeChanged,
    required this.musicVolume,
    required this.onMusicVolumeChanged,
  });

  @override
  State<StudioAudioLab> createState() => _StudioAudioLabState();
}

class _StudioAudioLabState extends State<StudioAudioLab>
    with SingleTickerProviderStateMixin {
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _previewPlayer = AudioPlayer();

  bool _isRecording = false;
  Duration _recordDuration = Duration.zero;
  Timer? _recordTimer;
  String? _previewingTrackId;
  bool _isPlayingVoiceover = false;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnim;
  StreamSubscription<PlayerState>? _playerStateSub;

  final List<StudioAudioTrack> _importedTracks = [];

  @override
  void initState() {
    super.initState();
    if (widget.attachedAudio != null) {
      _importedTracks.add(widget.attachedAudio!);
    }
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _pulseAnim = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _playerStateSub = _previewPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      if (state == PlayerState.completed || state == PlayerState.stopped) {
        setState(() {
          _previewingTrackId = null;
          _isPlayingVoiceover = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _playerStateSub?.cancel();
    _recorder.dispose();
    _previewPlayer.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  // ── Voice Recording Methods ──
  Future<void> _startRecording() async {
    try {
      if (await _recorder.hasPermission()) {
        HapticFeedback.heavyImpact();
        await _previewPlayer.stop();

        final tempDir = await getTemporaryDirectory();
        final filePath = p.join(
          tempDir.path,
          'voiceover_${DateTime.now().millisecondsSinceEpoch}.m4a',
        );

        await _recorder.start(
          const RecordConfig(
            encoder: AudioEncoder.aacLc,
            bitRate: 128000,
            sampleRate: 44100,
          ),
          path: filePath,
        );
        if (!mounted) return;

        final disableAnimations =
            context
                .getInheritedWidgetOfExactType<MediaQuery>()
                ?.data
                .disableAnimations ??
            WidgetsBinding
                .instance
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations;
        if (!disableAnimations) {
          _pulseController.repeat(reverse: true);
        }
        setState(() {
          _isRecording = true;
          _recordDuration = Duration.zero;
        });

        _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (!mounted) return;
          setState(() {
            _recordDuration = Duration(seconds: timer.tick);
          });
        });
      } else if (mounted) {
        AppSnackbar.warning(
          'Microphone Permission Required',
          description:
              'Please grant microphone permission to record voiceover.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          'Unable to start voice recording. Please verify audio permissions and try again.',
        );
      }
    }
  }

  Future<void> _stopRecording() async {
    HapticFeedback.mediumImpact();
    _recordTimer?.cancel();
    _pulseController.stop();
    _pulseController.reset();

    try {
      final path = await _recorder.stop();
      if (!mounted) return;
      setState(() => _isRecording = false);

      if (path != null && File(path).existsSync()) {
        final file = File(path);
        widget.onVoiceoverChanged(file);
        AppSnackbar.success(
          'Voiceover Recorded',
          description:
              'Duration: ${_formatDuration(_recordDuration.inSeconds.toDouble())}',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isRecording = false);
        AppSnackbar.error(
          'Recording Error',
          description: 'Could not finalize audio file.',
        );
      }
    }
  }

  Future<void> _toggleVoiceoverPlayback() async {
    final voiceover = widget.voiceoverFile;
    if (voiceover == null) return;
    HapticFeedback.selectionClick();

    if (_isPlayingVoiceover) {
      await _previewPlayer.stop();
      if (mounted) setState(() => _isPlayingVoiceover = false);
    } else {
      await _previewPlayer.stop();
      if (!mounted) return;
      setState(() {
        _isPlayingVoiceover = true;
        _previewingTrackId = null;
      });
      try {
        await _previewPlayer.play(DeviceFileSource(voiceover.path));
      } catch (_) {
        if (mounted) {
          setState(() => _isPlayingVoiceover = false);
          AppSnackbar.error('Could not play voiceover');
        }
      }
    }
  }

  // ── Music Track Methods ──
  Future<void> _pickDeviceAudio() async {
    HapticFeedback.mediumImpact();
    try {
      final result = await FilePicker.pickFiles(type: FileType.audio);

      if (result.isNotEmpty && result.first.path != null && mounted) {
        final file = File(result.first.path!);
        final trackName = result.first.name.replaceAll(
          RegExp(r'\.[a-zA-Z0-9]+$'),
          '',
        );
        final track = StudioAudioTrack(
          id: 'custom_${DateTime.now().millisecondsSinceEpoch}',
          title: trackName.isNotEmpty ? trackName : 'Imported Track',
          artist: 'My Audio',
          duration: 'Audio Track',
          pathOrUrl: file.path,
          isLocal: true,
          volume: widget.musicVolume,
        );

        setState(() {
          _importedTracks.removeWhere((t) => t.pathOrUrl == track.pathOrUrl);
          _importedTracks.insert(0, track);
        });

        widget.onAudioChanged(track);
        AppSnackbar.success('Track Attached', description: track.title);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error('Could not load audio file');
    }
  }

  Future<void> _toggleTrackPreview(StudioAudioTrack track) async {
    HapticFeedback.selectionClick();
    if (_previewingTrackId == track.id) {
      await _previewPlayer.stop();
      if (mounted) setState(() => _previewingTrackId = null);
    } else {
      await _previewPlayer.stop();
      if (!mounted) return;
      setState(() {
        _previewingTrackId = track.id;
        _isPlayingVoiceover = false;
      });

      try {
        if (track.isLocal) {
          await _previewPlayer.play(DeviceFileSource(track.pathOrUrl));
        } else {
          await _previewPlayer.play(UrlSource(track.pathOrUrl));
        }
      } catch (e) {
        if (mounted) {
          setState(() => _previewingTrackId = null);
          AppSnackbar.info(title: 'Previewing Track', message: track.title);
        }
      }
    }
  }

  String _formatDuration(double seconds) {
    final s = seconds.toInt();
    final m = s ~/ 60;
    final remS = s % 60;
    return '${m.toString().padLeft(2, '0')}:${remS.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 1. Voiceover Recording Booth ──
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _isRecording
                    ? colorScheme.error
                    : colorScheme.outline.withValues(alpha: 0.15),
                width: _isRecording ? 1.5 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: (_isRecording ? colorScheme.error : colorScheme.shadow)
                      .withValues(alpha: isDark ? 0.25 : 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.mic_rounded,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Live Voiceover Recorder',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    if (widget.voiceoverFile != null)
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          widget.onVoiceoverChanged(null);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.error.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 13,
                                color: colorScheme.error,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'Remove',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),

                // Live Waveform Visualizer
                StudioWaveformVisualizer(
                  isPlaying: _isPlayingVoiceover,
                  isRecording: _isRecording,
                  height: 38,
                  barCount: 32,
                ),
                const SizedBox(height: 12),

                // Record Button & Timer
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_isRecording)
                      Padding(
                        padding: const EdgeInsets.only(right: 12.0),
                        child: Text(
                          _formatDuration(_recordDuration.inSeconds.toDouble()),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: colorScheme.error,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                    ScaleTransition(
                      scale: _pulseAnim,
                      child: GestureDetector(
                        onTap: _isRecording ? _stopRecording : _startRecording,
                        child: Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _isRecording
                                ? colorScheme.error
                                : colorScheme.primary,
                            boxShadow: [
                              BoxShadow(
                                color:
                                    (_isRecording
                                            ? colorScheme.error
                                            : colorScheme.primary)
                                        .withValues(alpha: 0.35),
                                blurRadius: 10,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Icon(
                            _isRecording
                                ? Icons.stop_rounded
                                : Icons.mic_rounded,
                            color: _isRecording
                                ? colorScheme.onError
                                : colorScheme.onPrimary,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                    if (widget.voiceoverFile != null && !_isRecording) ...[
                      const SizedBox(width: 14),
                      IconButton.filledTonal(
                        onPressed: _toggleVoiceoverPlayback,
                        style: IconButton.styleFrom(
                          backgroundColor: colorScheme.primaryContainer,
                          foregroundColor: colorScheme.primary,
                        ),
                        icon: Icon(
                          _isPlayingVoiceover
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ── 2. Background Song & Soundtrack Studio ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.music_note_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Soundtracks & Mood Beats',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _pickDeviceAudio,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.primary,
                  side: BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.7),
                    width: 1.0,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.upload_file_rounded, size: 13),
                label: const Text(
                  'Import File',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Track List
          if (_importedTracks.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colorScheme.outline.withValues(alpha: 0.15),
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.audiotrack_rounded,
                    size: 32,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'No Music Attached Yet',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap "Import File" to attach any song or beat from your device, or record voiceover above.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _pickDeviceAudio,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.upload_file_rounded, size: 14),
                    label: const Text(
                      'Choose Audio File',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: _importedTracks.map((track) {
                final isAttached = widget.attachedAudio?.id == track.id;
                final isPreviewing = _previewingTrackId == track.id;

                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isAttached
                        ? colorScheme.primary.withValues(alpha: 0.12)
                        : colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isAttached
                          ? colorScheme.primary
                          : colorScheme.outline.withValues(alpha: 0.15),
                      width: isAttached ? 1.5 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => _toggleTrackPreview(track),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isPreviewing
                                ? colorScheme.primary
                                : colorScheme.surfaceContainerHighest,
                          ),
                          child: Icon(
                            isPreviewing
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                            color: isPreviewing
                                ? colorScheme.onPrimary
                                : colorScheme.onSurface,
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              '${track.artist} • ${track.duration}',
                              style: TextStyle(
                                fontSize: 10,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          if (isAttached) {
                            widget.onAudioChanged(null);
                          } else {
                            widget.onAudioChanged(track);
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isAttached
                              ? colorScheme.primary
                              : colorScheme.surfaceContainerHighest,
                          foregroundColor: isAttached
                              ? colorScheme.onPrimary
                              : colorScheme.onSurface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          isAttached ? 'Added ✓' : 'Use',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isAttached
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 12),

          // ── 3. Audio Volume Mixer (Voiceover vs Soundtrack) ──
          if (widget.voiceoverFile != null || widget.attachedAudio != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colorScheme.outline.withValues(alpha: 0.15),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Audio Mix Level Balancer',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                  if (widget.voiceoverFile != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.mic, size: 14, color: colorScheme.primary),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 64,
                          child: Text(
                            'Voiceover',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              value: widget.voiceoverVolume,
                              min: 0.0,
                              max: 1.0,
                              activeColor: colorScheme.primary,
                              inactiveColor: colorScheme.outline.withValues(
                                alpha: 0.2,
                              ),
                              onChanged: widget.onVoiceoverVolumeChanged,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 38,
                          child: Text(
                            '${(widget.voiceoverVolume * 100).toInt()}%',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 10,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (widget.attachedAudio != null) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.music_note,
                          size: 14,
                          color: colorScheme.secondary,
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 64,
                          child: Text(
                            'Music',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              value: widget.musicVolume,
                              min: 0.0,
                              max: 1.0,
                              activeColor: colorScheme.secondary,
                              inactiveColor: colorScheme.outline.withValues(
                                alpha: 0.2,
                              ),
                              onChanged: widget.onMusicVolumeChanged,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 38,
                          child: Text(
                            '${(widget.musicVolume * 100).toInt()}%',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 10,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
