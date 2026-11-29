// ============================================================
// FILE: lib/features/chat/widgets/conversation/bubbles/voice_message_bubble.dart
// PURPOSE: Voice message bubble with waveform and player
// STYLE: WhatsApp style
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/models/day_task_model.dart';
import 'package:time_chart/features/personal/task_model/day_tasks/repositories/day_task_repository.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import '../../../model/chat_attachment_model.dart';
import '../../../model/chat_message_model.dart';
import '../../../providers/chat_ui_provider.dart';
import 'package:time_chart/ai_services/features/social/chat_ai_service.dart';
import 'message_bubble_base.dart';

class VoiceMessageBubble extends StatefulWidget {
  final ChatMessageModel message;
  final bool isMe;
  final VoidCallback? onLongPress;
  final String? senderName;
  final String? senderAvatar;
  final bool showName;
  final bool showAvatar;
  final ChatMessageAttachmentModel attachment;

  const VoiceMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.onLongPress,
    this.senderName,
    this.senderAvatar,
    this.showName = false,
    this.showAvatar = false,
    required this.attachment,
  });

  @override
  State<VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends State<VoiceMessageBubble> {
  final AudioPlayer _audioPlayer = AudioPlayer();
  PlayerState _playerState = PlayerState.stopped;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;

  StreamSubscription? _durationSubscription;
  StreamSubscription? _positionSubscription;
  StreamSubscription? _playerCompleteSubscription;
  StreamSubscription? _playerStateSubscription;

  bool _isLoaded = false;
  bool _hasError = false;

  // Futuristic WhatsApp/Telegram replacement superpowers:
  double _playbackRate = 1.0;
  bool _isTranscribing = false;
  String? _transcription;
  bool _showTranscription = false;
  String? _extractedAction;
  bool _isActionAdded = false;

  @override
  void initState() {
    super.initState();
    _initAudio();
  }

  Future<void> _initAudio() async {
    try {
      _durationSubscription = _audioPlayer.onDurationChanged.listen((duration) {
        if (mounted) {
          setState(() {
            _duration = duration;
            _isLoaded = true;
          });
        }
      });

      _positionSubscription = _audioPlayer.onPositionChanged.listen((p) {
        if (mounted) setState(() => _position = p);
      });

      _playerCompleteSubscription = _audioPlayer.onPlayerComplete.listen((
        event,
      ) {
        if (mounted) {
          setState(() {
            _playerState = PlayerState.stopped;
            _position = Duration.zero;
          });
        }
      });

      _playerStateSubscription = _audioPlayer.onPlayerStateChanged.listen((
        state,
      ) {
        if (mounted) setState(() => _playerState = state);
      });

      String finalUrl = widget.attachment.url;
      final resolved = await UniversalMediaService().getValidSignedUrl(
        finalUrl,
      );
      if (!mounted) return;
      if (resolved != null) {
        finalUrl = resolved;
      }

      final source = !finalUrl.startsWith('http')
          ? DeviceFileSource(finalUrl)
          : UrlSource(finalUrl);
      await _audioPlayer.setSource(source);
    } catch (e) {
      if (mounted) setState(() => _hasError = true);
    }
  }

  @override
  void dispose() {
    _durationSubscription?.cancel();
    _positionSubscription?.cancel();
    _playerCompleteSubscription?.cancel();
    _playerStateSubscription?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _cyclePlaybackRate() async {
    if (_playbackRate == 1.0) {
      _playbackRate = 1.5;
    } else if (_playbackRate == 1.5) {
      _playbackRate = 2.0;
    } else {
      _playbackRate = 1.0;
    }
    await _audioPlayer.setPlaybackRate(_playbackRate);
    if (mounted) setState(() {});
  }

  Future<void> _toggleTranscription() async {
    if (_transcription != null) {
      setState(() => _showTranscription = !_showTranscription);
      return;
    }

    setState(() {
      _isTranscribing = true;
      _showTranscription = true;
    });

    try {
      final res = await ChatAIService().transcribeVoiceNote(
        voiceUrl: widget.attachment.url,
        durationSeconds: widget.attachment.duration ?? _duration.inSeconds,
        senderName: widget.senderName,
      );
      if (mounted) {
        setState(() {
          _transcription =
              res['transcript'] as String? ?? 'Audio transcript available.';
          _extractActionFromText(_transcription!);
          _isTranscribing = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _transcription = 'Voice note preview (${_duration.inSeconds}s)';
          _isTranscribing = false;
        });
      }
    }
  }

  void _extractActionFromText(String text) {
    if (text.isEmpty) return;
    final lower = text.toLowerCase();
    final actionKeywords = [
      'meet',
      'meeting',
      'call',
      'send',
      'finish',
      'submit',
      'complete',
      'review',
      'buy',
      'prepare',
      'discuss',
      'project',
      'schedule',
      'deadline',
      'work on',
      'task',
      'tomorrow',
      'at ',
    ];
    final hasKeyword = actionKeywords.any((k) => lower.contains(k));
    if (hasKeyword) {
      final sentences = text.split(RegExp(r'[.!?\n]'));
      for (final s in sentences) {
        if (actionKeywords.any((k) => s.toLowerCase().contains(k))) {
          var clean = s.trim();
          if (clean.length > 55) {
            clean = '${clean.substring(0, 52)}...';
          }
          _extractedAction = clean;
          break;
        }
      }
      _extractedAction ??= text.length > 50
          ? '${text.substring(0, 47)}...'
          : text;
    }
  }

  Future<void> _createDayTaskFromVoice(BuildContext context) async {
    if (_extractedAction == null || _isActionAdded) return;
    HapticFeedback.mediumImpact();
    setState(() => _isActionAdded = true);

    try {
      final now = DateTime.now();
      final startTime = now.add(const Duration(hours: 1));
      final endTime = startTime.add(const Duration(hours: 1));

      final newTask = DayTaskModel.fromJson({
        'id': const Uuid().v4(),
        'user_id': PowerSyncService().currentUserId ?? '',
        'category_id': 'general',
        'category_type': 'Work',
        'sub_types': '',
        'about_task': {
          'task_name': _extractedAction!,
          'task_description':
              'Extracted by Nova AI from voice note by ${widget.senderName ?? "friend"}',
          'checklist': {'items': []},
        },
        'indicators': {
          'priority': 'medium',
          'status': 'pending',
          'efficiency': 0,
        },
        'timeline': {
          'starting_time': startTime.toIso8601String(),
          'ending_time': endTime.toIso8601String(),
          'task_date': now.toIso8601String().split('T')[0],
          'overdue': false,
        },
        'feedback': {
          'comments': {'items': []},
        },
        'metadata': {'is_complete': false},
        'social_info': {'post_status': 'not_posted'},
        'share_info': {},
        'created_at': now.toIso8601String(),
        'updated_at': now.toIso8601String(),
      });

      await DayTaskRepository().createTask(newTask);

      AppSnackbar.success(
        'Task Added to Day Tasks!',
        description: _extractedAction!,
      );
    } catch (e) {
      logE('Failed to create task from voice note: $e');
      AppSnackbar.error(
        'Could not create task',
        description: 'Please check your connection and try again.',
      );
      if (mounted) setState(() => _isActionAdded = false);
    }
  }

  Future<void> _playPause() async {
    if (_hasError) return;
    if (_playerState == PlayerState.playing) {
      await _audioPlayer.pause();
    } else {
      if (!_isLoaded) {
        String finalUrl = widget.attachment.url;
        final source = !finalUrl.startsWith('http')
            ? DeviceFileSource(finalUrl)
            : UrlSource(finalUrl);
        await _audioPlayer.play(source);
      } else {
        await _audioPlayer.resume();
      }
    }
  }

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60);
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final uiProvider = context.watch<ChatUIProvider>();

    final onBubbleColor = widget.isMe
        ? uiProvider.getOutgoingTextColor(isDark, chatId: widget.message.chatId)
        : uiProvider.getIncomingTextColor(
            isDark,
            chatId: widget.message.chatId,
          );
    final trackColor = onBubbleColor.withValues(alpha: 0.3);
    final activeColor = onBubbleColor;

    return MessageBubbleBase(
      message: widget.message,
      isMe: widget.isMe,
      onLongPress: widget.onLongPress,
      showName: widget.showName,
      showAvatar: widget.showAvatar,
      senderName: widget.senderName,
      senderAvatar: widget.senderAvatar,
      padding: const EdgeInsets.only(left: 4, right: 8, top: 6, bottom: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 270),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Play/Pause Button
                GestureDetector(
                  onTap: _playPause,
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: onBubbleColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _playerState == PlayerState.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 26,
                      color: onBubbleColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // Scrubber and Duration
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SliderTheme(
                        data: SliderThemeData(
                          trackHeight: 3,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 12,
                          ),
                          activeTrackColor: activeColor,
                          inactiveTrackColor: trackColor,
                          thumbColor: activeColor,
                          trackShape: const RoundedRectSliderTrackShape(),
                        ),
                        child: Builder(
                          builder: (context) {
                            final maxMs = _duration.inMilliseconds > 0
                                ? _duration.inMilliseconds.toDouble()
                                : 1.0;
                            final posMs = _position.inMilliseconds
                                .toDouble()
                                .clamp(0.0, maxMs);
                            return Slider(
                              value: posMs,
                              min: 0.0,
                              max: maxMs,
                              onChanged: (val) {
                                _audioPlayer.seek(
                                  Duration(milliseconds: val.toInt()),
                                );
                              },
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _playerState == PlayerState.playing
                                  ? _formatDuration(_position)
                                  : _formatDuration(_duration),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: onBubbleColor.withValues(alpha: 0.8),
                              ),
                            ),
                            // Speed Badge (1x, 1.5x, 2x)
                            GestureDetector(
                              onTap: _cyclePlaybackRate,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: onBubbleColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${_playbackRate == 1.0
                                      ? '1'
                                      : _playbackRate == 1.5
                                      ? '1.5'
                                      : '2'}x',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: onBubbleColor,
                                  ),
                                ),
                              ),
                            ),
                            // Nova AI Speech-to-Text Button
                            GestureDetector(
                              onTap: _toggleTranscription,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (widget.isMe
                                              ? onBubbleColor
                                              : theme.colorScheme.primary)
                                          .withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color:
                                        (widget.isMe
                                                ? onBubbleColor
                                                : theme.colorScheme.primary)
                                            .withValues(alpha: 0.4),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 11,
                                      color: widget.isMe
                                          ? onBubbleColor
                                          : theme.colorScheme.primary,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      'AI CC',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: widget.isMe
                                            ? onBubbleColor
                                            : theme.colorScheme.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // AI Transcription Dropdown Panel
            if (_showTranscription)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.only(top: 8, left: 4, right: 4),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: onBubbleColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: onBubbleColor.withValues(alpha: 0.15),
                    width: 0.7,
                  ),
                ),
                child: _isTranscribing
                    ? Row(
                        children: [
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: onBubbleColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Nova is transcribing voice...',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: onBubbleColor.withValues(alpha: 0.8),
                              ),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.format_quote_rounded,
                                size: 14,
                                color: onBubbleColor.withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Nova Voice Transcript',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: onBubbleColor.withValues(alpha: 0.8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _transcription ?? '',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.3,
                              color: onBubbleColor,
                            ),
                          ),

                          // Nova 1-Tap Action Extractor Button
                          if (_extractedAction != null) ...[
                            const SizedBox(height: 8),
                            InkWell(
                              onTap: _isActionAdded
                                  ? null
                                  : () => _createDayTaskFromVoice(context),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _isActionAdded
                                      ? Colors.green.withValues(alpha: 0.2)
                                      : theme.colorScheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _isActionAdded
                                        ? Colors.green
                                        : theme.colorScheme.primary.withValues(
                                            alpha: 0.5,
                                          ),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _isActionAdded
                                          ? Icons.check_circle_rounded
                                          : Icons.add_task_rounded,
                                      size: 14,
                                      color: _isActionAdded
                                          ? Colors.green
                                          : theme
                                                .colorScheme
                                                .onPrimaryContainer,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        _isActionAdded
                                            ? 'Added to Day Tasks'
                                            : 'Add to Tasks: "$_extractedAction"',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: _isActionAdded
                                              ? Colors.green
                                              : theme
                                                    .colorScheme
                                                    .onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
