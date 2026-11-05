import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../../widgets/app_snackbar.dart';

/// Model representing a participant in the spatial mesh group call.
class GroupCallParticipant {
  final String id;
  final String name;
  final String? avatar;
  final bool isSpeaking;
  final bool isMuted;
  final bool isVideoOn;
  final bool hasHandRaised;
  final double spatialPan; // -1.0 (Full Left) to +1.0 (Full Right)

  const GroupCallParticipant({
    required this.id,
    required this.name,
    this.avatar,
    this.isSpeaking = false,
    this.isMuted = false,
    this.isVideoOn = true,
    this.hasHandRaised = false,
    this.spatialPan = 0.0,
  });

  GroupCallParticipant copyWith({
    bool? isSpeaking,
    bool? isMuted,
    bool? isVideoOn,
    bool? hasHandRaised,
    double? spatialPan,
  }) {
    return GroupCallParticipant(
      id: id,
      name: name,
      avatar: avatar,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      isMuted: isMuted ?? this.isMuted,
      isVideoOn: isVideoOn ?? this.isVideoOn,
      hasHandRaised: hasHandRaised ?? this.hasHandRaised,
      spatialPan: spatialPan ?? this.spatialPan,
    );
  }
}

/// Spatial Audio Mesh Group Calling Screen (supporting up to 32 participants)
/// with dynamic grid, active speaker highlighting, stereo spatial pan cues,
/// classroom host controls, and Co-Tasking integration.
class GroupCallScreen extends StatefulWidget {
  final String callTitle;
  final String channelId;
  final bool isHost;

  const GroupCallScreen({
    super.key,
    this.callTitle = 'Study Squad Mesh Call',
    this.channelId = 'squad_channel_alpha',
    this.isHost = true,
  });

  @override
  State<GroupCallScreen> createState() => _GroupCallScreenState();
}

class _GroupCallScreenState extends State<GroupCallScreen> {
  bool _isMicMuted = false;
  bool _isVideoOff = false;
  bool _isSpeakerOn = true;
  bool _isHandRaised = false;
  bool _isSpatialAudioEnabled = true;
  bool _isScreenSharing = false;

  int _currentPage = 0;
  static const int _pageSize =
      6; // 6 participants per page for comfortable mobile view

  late List<GroupCallParticipant> _participants;
  Timer? _speakerSimulationTimer;

  @override
  void initState() {
    super.initState();
    _initializeParticipants();
    _startSpeakerSimulation();
  }

  @override
  void dispose() {
    _speakerSimulationTimer?.cancel();
    super.dispose();
  }

  void _initializeParticipants() {
    // Generate simulated mesh group participants up to 16/32 with spatial pans
    final mockNames = [
      'You (Host)',
      'Sophia Vance',
      'Liam Thorne',
      'Elena Rostova',
      'Marcus Chen',
      'Aria Stark',
      'Devon Miles',
      'Chloe Decker',
      'Julian King',
      'Zara Noor',
      'Oliver Smith',
      'Mia Wong',
    ];

    _participants = List.generate(mockNames.length, (index) {
      // Distribute spatial pan evenly from -0.9 (left) to +0.9 (right)
      final pan = (index / (mockNames.length - 1)) * 1.8 - 0.9;
      return GroupCallParticipant(
        id: 'user_$index',
        name: mockNames[index],
        isSpeaking: index == 1,
        isMuted: index % 3 == 0 && index != 0,
        isVideoOn: index % 4 != 0,
        spatialPan: pan,
      );
    });
  }

  void _startSpeakerSimulation() {
    _speakerSimulationTimer = Timer.periodic(const Duration(seconds: 4), (
      timer,
    ) {
      if (!mounted) return;
      setState(() {
        final activeIndex = (timer.tick % (_participants.length - 1)) + 1;
        for (int i = 0; i < _participants.length; i++) {
          _participants[i] = _participants[i].copyWith(
            isSpeaking: i == activeIndex,
          );
        }
      });
    });
  }

  void _toggleMic() {
    HapticFeedback.lightImpact();
    setState(() => _isMicMuted = !_isMicMuted);
    AppSnackbar.info(
      title: _isMicMuted ? 'Microphone muted' : 'Microphone unmuted',
    );
  }

  void _toggleVideo() {
    HapticFeedback.lightImpact();
    setState(() => _isVideoOff = !_isVideoOff);
    AppSnackbar.info(
      title: _isVideoOff ? 'Camera turned off' : 'Camera active',
    );
  }

  void _toggleSpeaker() {
    HapticFeedback.lightImpact();
    setState(() => _isSpeakerOn = !_isSpeakerOn);
    AppSnackbar.info(
      title: _isSpeakerOn ? 'Speakerphone enabled' : 'Earpiece enabled',
    );
  }

  void _toggleHandRaise() {
    HapticFeedback.mediumImpact();
    setState(() => _isHandRaised = !_isHandRaised);
    AppSnackbar.info(title: _isHandRaised ? 'Hand raised ✋' : 'Hand lowered');
  }

  void _toggleSpatialAudio() {
    HapticFeedback.mediumImpact();
    setState(() => _isSpatialAudioEnabled = !_isSpatialAudioEnabled);
    AppSnackbar.info(
      title: _isSpatialAudioEnabled
          ? 'Spatial 3D Audio Mesh Enabled'
          : 'Standard Stereo Audio Enabled',
    );
  }

  void _toggleScreenShare() {
    HapticFeedback.mediumImpact();
    setState(() => _isScreenSharing = !_isScreenSharing);
    AppSnackbar.info(
      title: _isScreenSharing
          ? 'Screen Sharing Active'
          : 'Screen Sharing Stopped',
      message: _isScreenSharing
          ? 'Live screen streaming to all 32 mesh participants.'
          : 'Reverted to camera stream.',
    );
  }

  void _muteAll() {
    HapticFeedback.heavyImpact();
    setState(() {
      for (int i = 1; i < _participants.length; i++) {
        _participants[i] = _participants[i].copyWith(isMuted: true);
      }
    });
    AppSnackbar.success('All participants muted by host');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final totalPages = (_participants.length / _pageSize).ceil();
    final startIndex = _currentPage * _pageSize;
    final endIndex = (startIndex + _pageSize < _participants.length)
        ? startIndex + _pageSize
        : _participants.length;
    final currentTileList = _participants.sublist(startIndex, endIndex);

    return Scaffold(
      backgroundColor: const Color(0xFF0F1115),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.callTitle,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Colors.greenAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${_participants.length} connected • 32 max mesh',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // Spatial 3D Audio Toggle Pill
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: InkWell(
              onTap: _toggleSpatialAudio,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: _isSpatialAudioEnabled
                      ? colorScheme.primary.withValues(alpha: 0.25)
                      : Colors.white12,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _isSpatialAudioEnabled
                        ? colorScheme.primary
                        : Colors.white24,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.surround_sound_rounded,
                      size: 16,
                      color: _isSpatialAudioEnabled
                          ? colorScheme.primary
                          : Colors.white70,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '3D Mesh',
                      style: TextStyle(
                        fontSize: 11,
                        color: _isSpatialAudioEnabled
                            ? colorScheme.primary
                            : Colors.white70,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Mesh Video Grid
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: currentTileList.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.95,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemBuilder: (context, index) {
                    final participant = currentTileList[index];
                    return _buildParticipantTile(
                      participant,
                      theme,
                      colorScheme,
                    );
                  },
                ),
              ),
            ),

            // Pagination Indicator
            if (totalPages > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(totalPages, (index) {
                    final isCurrent = index == _currentPage;
                    return GestureDetector(
                      onTap: () => setState(() => _currentPage = index),
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: isCurrent ? 20 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? colorScheme.primary
                              : Colors.white.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    );
                  }),
                ),
              ),

            // Bottom Call Controls Bar
            _buildBottomControls(colorScheme),
          ],
        ),
      ),
    );
  }

  Widget _buildParticipantTile(
    GroupCallParticipant participant,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final isMe = participant.id == 'user_0';
    final isTileVideoOff = isMe ? _isVideoOff : !participant.isVideoOn;
    final isTileSpeaking = isMe
        ? (!_isMicMuted && participant.isSpeaking)
        : participant.isSpeaking;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1E222B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isTileSpeaking
              ? colorScheme.primary
              : Colors.white.withValues(alpha: 0.1),
          width: isTileSpeaking ? 2.5 : 1,
        ),
        boxShadow: isTileSpeaking
            ? [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.35),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: Stack(
        children: [
          // Video Placeholder / Avatar
          Center(
            child: isTileVideoOff
                ? CircleAvatar(
                    radius: 30,
                    backgroundColor: colorScheme.primary.withValues(alpha: 0.2),
                    child: Text(
                      participant.name.isNotEmpty
                          ? participant.name[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                  )
                : Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      gradient: LinearGradient(
                        colors: [
                          const Color(0xFF2C3240),
                          const Color(0xFF1E222B),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.videocam_rounded,
                        size: 32,
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                  ),
          ),

          // Spatial Pan Indicator (3D Sound Mesh Cue)
          if (_isSpatialAudioEnabled)
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      participant.spatialPan < -0.2
                          ? Icons.volume_down_rounded
                          : (participant.spatialPan > 0.2
                                ? Icons.volume_up_rounded
                                : Icons.spatial_audio_off_rounded),
                      size: 11,
                      color: Colors.white70,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      participant.spatialPan < -0.2
                          ? 'L ${(-participant.spatialPan * 100).toInt()}%'
                          : (participant.spatialPan > 0.2
                                ? 'R ${(participant.spatialPan * 100).toInt()}%'
                                : 'Center'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Hand Raised Badge
          if (participant.hasHandRaised || (isMe && _isHandRaised))
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  color: Colors.amber,
                  shape: BoxShape.circle,
                ),
                child: const Text('✋', style: TextStyle(fontSize: 12)),
              ),
            ),

          // Name and Mic Status Pill
          Positioned(
            bottom: 8,
            left: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      participant.name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(
                    (isMe ? _isMicMuted : participant.isMuted)
                        ? Icons.mic_off_rounded
                        : (isTileSpeaking
                              ? Icons.graphic_eq_rounded
                              : Icons.mic_rounded),
                    size: 14,
                    color: (isMe ? _isMicMuted : participant.isMuted)
                        ? Colors.redAccent
                        : (isTileSpeaking
                              ? colorScheme.primary
                              : Colors.white70),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControls(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF14171E),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Mic Toggle
          _buildControlButton(
            icon: _isMicMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
            isActive: !_isMicMuted,
            color: _isMicMuted ? Colors.redAccent : Colors.white24,
            onTap: _toggleMic,
          ),

          // Video Toggle
          _buildControlButton(
            icon: _isVideoOff
                ? Icons.videocam_off_rounded
                : Icons.videocam_rounded,
            isActive: !_isVideoOff,
            color: _isVideoOff ? Colors.redAccent : Colors.white24,
            onTap: _toggleVideo,
          ),

          // Hand Raise
          _buildControlButton(
            icon: Icons.front_hand_rounded,
            isActive: _isHandRaised,
            color: _isHandRaised ? Colors.amber : Colors.white24,
            iconColor: _isHandRaised ? Colors.black : Colors.white,
            onTap: _toggleHandRaise,
          ),

          // Screen Share (Tasks, Goals, Buckets)
          _buildControlButton(
            icon: _isScreenSharing
                ? Icons.stop_screen_share_rounded
                : Icons.screen_share_rounded,
            isActive: _isScreenSharing,
            color: _isScreenSharing ? Colors.cyanAccent : Colors.white24,
            iconColor: _isScreenSharing ? Colors.black : Colors.white,
            onTap: _toggleScreenShare,
          ),

          // Speaker Toggle
          _buildControlButton(
            icon: _isSpeakerOn
                ? Icons.volume_up_rounded
                : Icons.volume_down_rounded,
            isActive: _isSpeakerOn,
            color: Colors.white24,
            onTap: _toggleSpeaker,
          ),

          // Host Mute All
          if (widget.isHost)
            _buildControlButton(
              icon: Icons.volume_mute_rounded,
              isActive: false,
              color: Colors.white24,
              onTap: _muteAll,
            ),

          // End Call
          _buildControlButton(
            icon: Icons.call_end_rounded,
            isActive: true,
            color: Colors.red,
            iconColor: Colors.white,
            onTap: () {
              HapticFeedback.heavyImpact();
              context.pop();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildControlButton({
    required IconData icon,
    required bool isActive,
    required Color color,
    Color iconColor = Colors.white,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, color: iconColor, size: 24),
      ),
    );
  }
}
