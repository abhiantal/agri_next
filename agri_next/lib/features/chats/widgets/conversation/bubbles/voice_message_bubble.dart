// ============================================================
// FILE: lib/features/chat/widgets/conversation/bubbles/voice_message_bubble.dart
// PURPOSE: Voice message bubble with waveform and player
// STYLE: WhatsApp style
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:provider/provider.dart';
import 'package:nextgen_media_utility/nextgen_media_utility.dart';
import '../../../model/chat_attachment_model.dart';
import '../../../model/chat_message_model.dart';
import '../../../providers/chat_ui_provider.dart';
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
        : uiProvider.getIncomingTextColor(isDark, chatId: widget.message.chatId);
    final trackColor = onBubbleColor.withValues(alpha: 0.3);
    final activeColor = onBubbleColor;

    return MessageBubbleBase(
      message: widget.message,
      isMe: widget.isMe,
      onLongPress: widget.onLongPress,
      showName: widget.showName,
      showAvatar: widget.showAvatar, // Let base handle the avatar outside!
      senderName: widget.senderName,
      senderAvatar: widget.senderAvatar,
      padding: const EdgeInsets.only(left: 2, right: 8, top: 4, bottom: 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 230),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Play/Pause Button
            GestureDetector(
              onTap: _playPause,
              child: Icon(
                _playerState == PlayerState.playing
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 34,
                color: onBubbleColor,
              ),
            ),
            const SizedBox(width: 2),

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
                        enabledThumbRadius: 6.5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 14,
                      ),
                      activeTrackColor: activeColor,
                      inactiveTrackColor: trackColor,
                      thumbColor: activeColor,
                      trackShape: const RoundedRectSliderTrackShape(),
                    ),
                    child: Slider(
                      value: _position.inMilliseconds.toDouble(),
                      min: 0.0,
                      max: _duration.inMilliseconds > 0
                          ? _duration.inMilliseconds.toDouble()
                          : 1.0,
                      onChanged: (val) {
                        _audioPlayer.seek(Duration(milliseconds: val.toInt()));
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(
                      _playerState == PlayerState.playing
                          ? _formatDuration(_position)
                          : _formatDuration(_duration),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: onBubbleColor.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
