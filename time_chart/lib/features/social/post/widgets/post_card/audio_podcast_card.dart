// ============================================================
// FILE: lib/features/social/post/widgets/post_card/audio_podcast_card.dart
// PURPOSE: Dedicated Audio & Podcast Card with High-End Futuristic UI
//          matching the app's Core Theme (AppTheme) and Real Working Playback Engine
// ============================================================

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/post_model.dart';
import '../base_post_card.dart';
import '../helper/nova_media_summary_sheet.dart';
import '../helper/post_caption.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../widgets/app_snackbar.dart';
import '../../../../../widgets/logger.dart';
import '../../../../../media_utility/universal_media_service.dart';

/// Standalone, reusable Audio Player Widget styled strictly with AppTheme
class AudioPlayerWidget extends StatefulWidget {
  final String audioUrl;
  final FeedPost? post;
  final String? title;
  final String? author;
  final bool compact;

  const AudioPlayerWidget({
    super.key,
    required this.audioUrl,
    this.post,
    this.title,
    this.author,
    this.compact = false,
  });

  @override
  State<AudioPlayerWidget> createState() => _AudioPlayerWidgetState();
}

class _AudioPlayerWidgetState extends State<AudioPlayerWidget>
    with SingleTickerProviderStateMixin {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlaying = false;
  bool _isLoading = false;
  bool _isSourceLoaded = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _playbackSpeed = 1.0;
  String? _resolvedUrl;

  late AnimationController _waveAnimController;

  final List<double> _speeds = [1.0, 1.25, 1.5, 2.0];

  StreamSubscription? _playerStateSubscription;
  StreamSubscription? _positionSubscription;
  StreamSubscription? _durationSubscription;
  StreamSubscription? _playerCompleteSubscription;

  // Normalized waveform height profile (36 varied bars)
  static const List<double> _waveformHeights = [
    0.35,
    0.55,
    0.85,
    0.45,
    0.95,
    0.65,
    0.40,
    0.80,
    1.00,
    0.70,
    0.45,
    0.90,
    0.55,
    0.75,
    0.95,
    0.60,
    0.50,
    0.85,
    0.40,
    0.90,
    0.60,
    0.75,
    0.45,
    0.85,
    0.65,
    0.80,
    0.50,
    0.95,
    0.45,
    0.65,
    0.40,
    0.55,
    0.80,
    0.60,
    0.75,
    0.45,
  ];

  @override
  void initState() {
    super.initState();

    _waveAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    _playerStateSubscription = _audioPlayer.onPlayerStateChanged.listen((
      state,
    ) {
      if (mounted) {
        final isPlaying = state == PlayerState.playing;
        setState(() {
          _isPlaying = isPlaying;
          if (isPlaying) _isLoading = false;
        });
        if (isPlaying) {
          if (!(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) {
            _waveAnimController.repeat(reverse: true);
          }
        } else {
          _waveAnimController.stop();
        }
      }
    });

    _positionSubscription = _audioPlayer.onPositionChanged.listen((pos) {
      if (mounted) {
        setState(() => _position = pos);
      }
    });

    _durationSubscription = _audioPlayer.onDurationChanged.listen((dur) {
      if (mounted && dur > Duration.zero) {
        setState(() => _duration = dur);
      }
    });

    _playerCompleteSubscription = _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _position = Duration.zero;
        });
        _waveAnimController.stop();
      }
    });

    // Eagerly resolve & prepare audio source to load duration immediately
    _preloadAudioSource();
  }

  Future<void> _preloadAudioSource() async {
    try {
      final target = await _resolvePlaybackUrl();
      if (target != null && target.isNotEmpty && !_isSourceLoaded && mounted) {
        Source source;
        if (target.startsWith('http://') || target.startsWith('https://')) {
          source = UrlSource(target);
        } else if (target.startsWith('assets/')) {
          source = AssetSource(target.replaceFirst('assets/', ''));
        } else {
          final f = File(target);
          if (f.existsSync()) {
            source = DeviceFileSource(target);
          } else {
            final pub = Supabase.instance.client.storage
                .from(MediaBucket.socialMedia.bucketName)
                .getPublicUrl(widget.audioUrl);
            source = UrlSource(pub);
          }
        }
        await _audioPlayer.setSource(source);
        _isSourceLoaded = true;
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant AudioPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audioUrl != widget.audioUrl) {
      _resolvedUrl = null;
      _isSourceLoaded = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      _audioPlayer.stop();
      _preloadAudioSource();
    }
  }

  @override
  void dispose() {
    _playerStateSubscription?.cancel();
    _positionSubscription?.cancel();
    _durationSubscription?.cancel();
    _playerCompleteSubscription?.cancel();
    _audioPlayer.dispose();
    _waveAnimController.dispose();
    super.dispose();
  }

  /// Resolve real playable audio URL (local cache, signed URL, or public URL)
  Future<String?> _resolvePlaybackUrl() async {
    final rawUrl = widget.audioUrl.trim();
    if (rawUrl.isEmpty) return null;

    if (_resolvedUrl != null && _resolvedUrl!.isNotEmpty) {
      return _resolvedUrl;
    }

    // 1. Direct local file on device
    final localFile = File(rawUrl);
    if (localFile.existsSync()) {
      _resolvedUrl = localFile.path;
      return _resolvedUrl;
    }

    // 2. Direct HTTP / HTTPS stream
    if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) {
      _resolvedUrl = rawUrl;
      return _resolvedUrl;
    }

    // 3. Asset
    if (rawUrl.startsWith('assets/')) {
      _resolvedUrl = rawUrl;
      return _resolvedUrl;
    }

    // 4. Resolve via UniversalMediaService (checks local disk cache first)
    try {
      final cachedOrSigned = await UniversalMediaService().resolveUrl(
        rawUrl,
        MediaBucket.socialMedia,
      );
      if (cachedOrSigned != null && cachedOrSigned.isNotEmpty) {
        _resolvedUrl = cachedOrSigned;
        return _resolvedUrl;
      }
    } catch (e) {
      logW('UniversalMediaService resolve error: $e');
    }

    // 5. Fallback directly to Supabase storage signed URL or public URL
    try {
      final signedUrl = await Supabase.instance.client.storage
          .from(MediaBucket.socialMedia.bucketName)
          .createSignedUrl(rawUrl, 7200);
      _resolvedUrl = signedUrl;
      return _resolvedUrl;
    } catch (_) {
      final publicUrl = Supabase.instance.client.storage
          .from(MediaBucket.socialMedia.bucketName)
          .getPublicUrl(rawUrl);
      _resolvedUrl = publicUrl;
      return _resolvedUrl;
    }
  }

  Future<void> _togglePlayPause() async {
    HapticFeedback.mediumImpact();

    if (_isPlaying) {
      try {
        await _audioPlayer.pause().timeout(const Duration(seconds: 3));
      } catch (_) {}
      return;
    }

    setState(() => _isLoading = true);

    try {
      if (_position > Duration.zero && _isSourceLoaded) {
        await _audioPlayer.resume().timeout(const Duration(seconds: 3));
        try {
          await _audioPlayer.setPlaybackRate(_playbackSpeed);
        } catch (_) {}
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      final resolved = await _resolvePlaybackUrl();
      if (!mounted) return;
      if (resolved == null || resolved.isEmpty) {
        setState(() => _isLoading = false);
        AppSnackbar.error(
          'Audio Unavailable',
          description: 'Could not load the audio recording.',
        );
        return;
      }

      Source source;
      if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
        source = UrlSource(resolved);
      } else if (resolved.startsWith('assets/')) {
        source = AssetSource(resolved.replaceFirst('assets/', ''));
      } else {
        final f = File(resolved);
        if (f.existsSync()) {
          source = DeviceFileSource(resolved);
        } else {
          final pub = Supabase.instance.client.storage
              .from(MediaBucket.socialMedia.bucketName)
              .getPublicUrl(widget.audioUrl);
          source = UrlSource(pub);
        }
      }

      await _audioPlayer
          .play(source, position: _position > Duration.zero ? _position : null)
          .timeout(const Duration(seconds: 6));
      await _audioPlayer.setPlaybackRate(_playbackSpeed);
      _isSourceLoaded = true;
    } catch (e, st) {
      logE('Audio playback error', error: e, stackTrace: st);
      if (mounted) {
        AppSnackbar.error(
          'Playback Error',
          description: 'Failed to play audio source. Please check connection.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _seekToFraction(double fraction) async {
    final clampedFrac = fraction.clamp(0.0, 1.0);
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final target = Duration(milliseconds: (clampedFrac * totalMs).round());

    setState(() => _position = target);

    try {
      if (!_isSourceLoaded) {
        final resolved = await _resolvePlaybackUrl();
        if (resolved != null && resolved.isNotEmpty) {
          Source source =
              (resolved.startsWith('http://') ||
                  resolved.startsWith('https://'))
              ? UrlSource(resolved)
              : (resolved.startsWith('assets/')
                    ? AssetSource(resolved.replaceFirst('assets/', ''))
                    : DeviceFileSource(resolved));
          await _audioPlayer.setSource(source);
          _isSourceLoaded = true;
        }
      }
      await _audioPlayer.seek(target);
    } catch (_) {}
  }

  Future<void> _seekRelative(int seconds) async {
    HapticFeedback.selectionClick();
    final newPosition = _position + Duration(seconds: seconds);
    final totalMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds : 1;
    final clamped = Duration(
      milliseconds: newPosition.inMilliseconds.clamp(0, totalMs),
    );
    setState(() => _position = clamped);
    try {
      await _audioPlayer.seek(clamped);
    } catch (_) {}
  }

  Future<void> _cycleSpeed() async {
    HapticFeedback.selectionClick();
    final currentIndex = _speeds.indexOf(_playbackSpeed);
    final nextIndex = (currentIndex + 1) % _speeds.length;
    final newSpeed = _speeds[nextIndex];
    setState(() => _playbackSpeed = newSpeed);
    try {
      await _audioPlayer.setPlaybackRate(newSpeed);
    } catch (_) {}
  }

  void _openNovaMediaIntel() {
    final post = widget.post;
    if (post == null) return;
    final title = post.post.caption?.trim().isNotEmpty == true
        ? post.post.caption!.split('\n').first
        : (widget.title ?? 'Audio Session');
    final author = post.post.displayName ?? post.post.username ?? 'Creator';

    NovaMediaSummarySheet.show(
      context,
      mediaTitle: title,
      authorName: author,
      caption: post.post.caption,
      mediaUrl: widget.audioUrl,
      isPodcast: true,
      onSeekToTimestamp: (seconds) {
        _seekToFraction(
          _duration.inSeconds > 0 ? seconds / _duration.inSeconds : 0.0,
        );
      },
    );
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final titleText = widget.title ?? widget.author;

    final double progress = (_duration.inMilliseconds > 0)
        ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? AppTheme.brandPrimary.withValues(alpha: 0.3)
              : theme.colorScheme.outlineVariant,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? AppTheme.brandPrimary.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Row: Theme-Aligned Audio Pill + Author + AI Summary chip
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.brandPrimary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.brandPrimary.withValues(alpha: 0.35),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _isPlaying ? Icons.graphic_eq_rounded : Icons.mic_rounded,
                      size: 13,
                      color: AppTheme.brandPrimary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _duration > Duration.zero
                          ? 'AUDIO • ${_formatDuration(_duration)}'
                          : 'AUDIO NOTE',
                      style: GoogleFonts.poppins(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: AppTheme.brandPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              if (titleText != null && titleText.isNotEmpty) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    titleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              // AI Summary chip (if attached to post)
              if (widget.post != null)
                InkWell(
                  onTap: _openNovaMediaIntel,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.brandPrimary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome,
                          size: 11,
                          color: AppTheme.brandPrimary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Summary',
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.brandPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Interactive Responsive Soundwave (Rich, aesthetic bars)
          LayoutBuilder(
            builder: (context, constraints) {
              final totalWidth = constraints.maxWidth;
              const barCount = 36;

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) {
                  if (totalWidth <= 0) return;
                  final frac = (details.localPosition.dx / totalWidth).clamp(
                    0.0,
                    1.0,
                  );
                  _seekToFraction(frac);
                },
                onHorizontalDragUpdate: (details) {
                  if (totalWidth <= 0) return;
                  final frac = (details.localPosition.dx / totalWidth).clamp(
                    0.0,
                    1.0,
                  );
                  _seekToFraction(frac);
                },
                child: SizedBox(
                  height: 42,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(barCount, (index) {
                      final barProgress = index / barCount;
                      final isPlayed = barProgress <= progress;

                      return AnimatedBuilder(
                        animation: _waveAnimController,
                        builder: (context, _) {
                          final rawProfile =
                              _waveformHeights[index % _waveformHeights.length];
                          double dynamicMultiplier = 1.0;

                          if (_isPlaying && isPlayed) {
                            final wave = math.sin(
                              (index * 0.45) +
                                  (_waveAnimController.value * 2 * math.pi),
                            );
                            dynamicMultiplier = 0.85 + (wave.abs() * 0.35);
                          }

                          final barHeight =
                              (rawProfile * 34.0 * dynamicMultiplier).clamp(
                                6.0,
                                38.0,
                              );

                          return Container(
                            width: 3.6,
                            height: barHeight,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(3),
                              gradient: isPlayed ? AppTheme.heroGradient : null,
                              color: isPlayed
                                  ? null
                                  : (isDark
                                        ? theme.colorScheme.onSurface
                                              .withValues(alpha: 0.18)
                                        : Colors.black.withValues(alpha: 0.12)),
                              boxShadow: (isPlayed && _isPlaying)
                                  ? [
                                      BoxShadow(
                                        color: AppTheme.brandPrimary.withValues(
                                          alpha: 0.4,
                                        ),
                                        blurRadius: 5,
                                        offset: const Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                          );
                        },
                      );
                    }),
                  ),
                ),
              );
            },
          ),

          const SizedBox(height: 14),

          // Controls Row: Play/Pause (Hero Gradient) + Time Tracker + Skip Buttons + Speed
          Row(
            children: [
              // Signature Play/Pause Button with AppTheme.heroGradient
              GestureDetector(
                onTap: _togglePlayPause,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AppTheme.heroGradient,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.brandPrimary.withValues(alpha: 0.45),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Center(
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : Icon(
                            _isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 26,
                            color: Colors.white,
                          ),
                  ),
                ),
              ),

              const SizedBox(width: 14),

              // Time elapsed / Total duration
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatDuration(_position),
                    style: GoogleFonts.poppins(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    _duration > Duration.zero
                        ? _formatDuration(_duration)
                        : 'Audio Track',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),

              const Spacer(),

              // -10s Skip Back
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.replay_10_rounded, size: 22),
                color: theme.colorScheme.onSurfaceVariant,
                tooltip: 'Rewind 10s',
                onPressed: () => _seekRelative(-10),
              ),

              // +10s Skip Forward
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.forward_10_rounded, size: 22),
                color: theme.colorScheme.onSurfaceVariant,
                tooltip: 'Forward 10s',
                onPressed: () => _seekRelative(10),
              ),

              const SizedBox(width: 4),

              // Speed Toggle Chip
              InkWell(
                onTap: _cycleSpeed,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.brandPrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.brandPrimary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    '${_playbackSpeed}x',
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.brandPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Standalone Audio Podcast Post Card
class AudioPodcastCard extends StatefulWidget {
  final FeedPost post;
  final String currentUserId;
  final bool isInDetailView;
  final VoidCallback? onTap;
  final VoidCallback? onCommentPressed;
  final VoidCallback? onMenuPressed;

  const AudioPodcastCard({
    super.key,
    required this.post,
    required this.currentUserId,
    this.isInDetailView = false,
    this.onTap,
    this.onCommentPressed,
    this.onMenuPressed,
  });

  @override
  State<AudioPodcastCard> createState() => _AudioPodcastCardState();
}

class _AudioPodcastCardState extends State<AudioPodcastCard> {
  bool _isExpanded = false;

  String _getAudioUrl() {
    final mediaList = widget.post.post.media.items;
    final audioItem =
        mediaList.where((m) => m.isAudio).firstOrNull ?? mediaList.firstOrNull;
    return audioItem?.url ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final audioUrl = _getAudioUrl();

    return BasePostCard(
      post: widget.post,
      currentUserId: widget.currentUserId,
      onTap: widget.onTap,
      onCommentPressed: widget.onCommentPressed,
      onMenuPressed: widget.onMenuPressed,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Post caption if present
          if (widget.post.post.caption?.isNotEmpty == true)
            PostCaption(
              text: widget.post.post.caption!,
              hashtags: widget.post.post.hashtags,
              mentions: widget.post.post.mentionedUsernames,
              isExpanded: _isExpanded,
              onExpandToggle: () => setState(() => _isExpanded = !_isExpanded),
              maxLines: widget.isInDetailView ? null : 2,
            ),

          // AppTheme-styled Audio Player Widget
          AudioPlayerWidget(audioUrl: audioUrl, post: widget.post),
        ],
      ),
    );
  }
}
