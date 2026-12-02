// lib/alarm/alarm_screen.dart
// HIGH PERFORMANCE - Instant Frame-1 Render without Shader Lag or Black Screen

import 'dart:async';
import 'dart:convert';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';
import 'package:time_chart/notifications/core/notification_text_registry.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';
import 'package:time_chart/core/navigation/notification_navigation_handler.dart';
import 'package:alarm/alarm.dart';

class AlarmScreen extends StatefulWidget {
  final AlarmSettings alarmSettings;

  const AlarmScreen({super.key, required this.alarmSettings});

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen>
    with SingleTickerProviderStateMixin {
  final TtsService _ttsService = TtsService();
  late final Map<String, dynamic> _payloadMap;
  late final AnimationController _pulseController;

  late final NotificationType _notificationType;
  late final Color _accentColor;
  late final String _emoji;
  late final String _categoryLabel;
  String? _avatarUrl;
  bool _avatarFailed = false;
  bool _isAlarmDismissed = false;

  @override
  void initState() {
    super.initState();
    _payloadMap = _decodePayload(widget.alarmSettings.payload);

    final typeValue = (_payloadMap['type'] ?? '').toString();
    _notificationType = NotificationType.fromString(typeValue);
    final displayData = NotificationTextRegistry.getDisplayData(
      _notificationType,
    );

    _accentColor =
        _parseColor(displayData?.colorHex) ??
        const Color(0xFF6366F1); // Indigo default
    _emoji = (displayData?.emoji.isNotEmpty ?? false)
        ? displayData!.emoji
        : '🔔';
    _categoryLabel = _notificationType.categoryLabel;
    _avatarUrl = (_payloadMap['sender_avatar'] ?? _payloadMap['avatar_url'])
        ?.toString();

    // Energetic pulsing rings on the avatar/emblem
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    _triggerTtsIfNeeded();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_pulseController.isAnimating) {
        _pulseController.stop();
        _pulseController.value = 0.0;
      }
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat();
    }
  }

  @override
  void dispose() {
    final wasAlreadyDismissed = _isAlarmDismissed;
    _isAlarmDismissed = true;
    _ttsService.stop();
    _pulseController.dispose();
    if (!wasAlreadyDismissed) {
      AlarmManagerService.markAlarmDismissed(
        widget.alarmSettings.id,
        fromUser: true,
      );
      AlarmManagerService.stopAlarm(widget.alarmSettings.id).ignore();
    }
    super.dispose();
  }

  Color? _parseColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    var value = hex.replaceAll('#', '');
    if (value.length == 6) value = 'FF$value';
    try {
      final parsed = Color(int.parse(value, radix: 16));
      if (parsed.toARGB32() == 0xFF000000) return null;
      return parsed;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> _decodePayload(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }

  void _triggerTtsIfNeeded() async {
    try {
      final settings = SettingsProvider().notifications;

      final bool isTtsMode =
          (_payloadMap['isTts'] == true) ||
          (settings.useTTS || settings.alarmSoundType == 'tts');

      if (!isTtsMode) {
        return;
      }

      final audioPath = (widget.alarmSettings.assetAudioPath ?? '')
          .toLowerCase();
      final isSynthesizedTts = audioPath.endsWith('.wav');
      if (isSynthesizedTts) {
        return;
      }

      // Stop background alarm audio so TTS speaks with 100% clarity
      try {
        await AlarmManagerService.stopAlarmAudio(widget.alarmSettings.id);
      } catch (_) {}

      if (!mounted || _isAlarmDismissed) return;

      final title = widget.alarmSettings.notificationSettings.title;
      final body = widget.alarmSettings.notificationSettings.body;
      final typeValue = (_payloadMap['type'] ?? '').toString();

      final announcement = NotificationTextRegistry.buildAnnouncement(
        typeValue: typeValue,
        title: title,
        body: body,
        assistantName: settings.ttsAssistantName.isNotEmpty
            ? settings.ttsAssistantName
            : 'Nova',
        extra: _payloadMap,
      );

      // Speak continuously 3 times
      for (int i = 0; i < 3; i++) {
        if (!mounted || _isAlarmDismissed) break;

        await _ttsService.speakText(
          announcement,
          voiceType: settings.ttsVoice,
          customVoiceName: settings.customTtsVoiceName,
          customVoiceLocale: settings.customTtsVoiceLocale,
          volume: settings.alarmVolume,
        );

        if (i < 2 && mounted && !_isAlarmDismissed) {
          await Future.delayed(const Duration(milliseconds: 1200));
        }
      }
    } catch (_) {}
  }

  Future<void> _disableAlarm(BuildContext _) async {
    if (_isAlarmDismissed) return;
    _isAlarmDismissed = true;
    AlarmManagerService.markAlarmDismissed(
      widget.alarmSettings.id,
      fromUser: true,
    );
    unawaited(_ttsService.stop());
    await AlarmManagerService.stopAlarm(widget.alarmSettings.id);
    _popAlarmRoute();
  }

  void _popAlarmRoute() {
    if (mounted) {
      final rootNav = Navigator.maybeOf(context, rootNavigator: true);
      if (rootNav != null && rootNav.canPop()) {
        rootNav.pop();
        return;
      }
      final localNav = Navigator.maybeOf(context);
      if (localNav != null && localNav.canPop()) {
        localNav.pop();
        return;
      }
    }
    final nav = AppRoutes.router.routerDelegate.navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  Future<void> _navigateToRelatedScreen(BuildContext _) async {
    if (_isAlarmDismissed) return;
    _isAlarmDismissed = true;
    AlarmManagerService.markAlarmDismissed(
      widget.alarmSettings.id,
      fromUser: true,
    );
    unawaited(_ttsService.stop());
    await AlarmManagerService.stopAlarm(widget.alarmSettings.id);

    final typeValue = (_payloadMap['type'] ?? '').toString();
    final targetId = _payloadMap['targetId']?.toString();

    final notificationData = NotificationData(
      type: typeValue.isNotEmpty ? typeValue : _notificationType.value,
      title: widget.alarmSettings.notificationSettings.title,
      body: widget.alarmSettings.notificationSettings.body,
      data: _payloadMap,
      targetId: targetId,
    );

    // 1. Pop AlarmScreen cleanly so it completely exits the view hierarchy
    _popAlarmRoute();

    // 2. Allow pop transition to finish so AlarmScreen is completely gone
    await Future.delayed(const Duration(milliseconds: 100));

    // 3. Navigate using the root context
    final rootContext =
        AppRoutes.router.routerDelegate.navigatorKey.currentContext;

    if (rootContext != null && rootContext.mounted) {
      await NotificationNavigationHandler.instance.navigateForNotification(
        rootContext,
        notificationData,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _disableAlarm(context);
      },
      child: Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Deep slate background
      body: Stack(
        children: [
          // 1. Top-left ambient radial aura (0ms GPU shader overhead, zero raster lag)
          Positioned(
            top: -screenSize.height * 0.12,
            left: -screenSize.width * 0.25,
            child: IgnorePointer(
              child: Container(
                width: screenSize.width * 0.95,
                height: screenSize.width * 0.95,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _accentColor.withValues(alpha: 0.35),
                      _accentColor.withValues(alpha: 0.12),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // 2. Bottom-right ambient radial aura
          Positioned(
            bottom: -screenSize.height * 0.12,
            right: -screenSize.width * 0.25,
            child: IgnorePointer(
              child: Container(
                width: screenSize.width * 1.1,
                height: screenSize.width * 1.1,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _accentColor.withValues(alpha: 0.25),
                      _accentColor.withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),

          // 3. Main Alarm Content - 100% visible on Frame 1
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(height: 16),
                          // Isolated live clock (never re-renders whole screen)
                          const _LiveClockText(),
                          const SizedBox(height: 16),
                          _buildCategoryChip(),
                          const Spacer(),
                          const SizedBox(height: 12),
                          _buildAvatarOrIcon(screenSize),
                          const SizedBox(height: 12),
                          const Spacer(),
                          Text(
                            widget.alarmSettings.notificationSettings.title,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: 0.3,
                              height: 1.2,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            widget.alarmSettings.notificationSettings.body,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.85),
                              height: 1.4,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const Spacer(flex: 2),
                          const SizedBox(height: 24),
                          _buildActionButtons(context),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildCategoryChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: _accentColor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _accentColor.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _accentColor.withValues(alpha: 0.15),
            blurRadius: 10,
          ),
        ],
      ),
      child: Text(
        _categoryLabel.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
          color: _accentColor.computeLuminance() > 0.5
              ? _accentColor
              : _accentColor.withValues(alpha: 0.9),
        ),
      ),
    );
  }

  bool _isValidHttpUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    final uri = Uri.tryParse(raw.trim());
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  Widget _buildAvatarOrIcon(Size screenSize) {
    final double dimension = screenSize.width * 0.42;
    final bool showAvatar = _isValidHttpUrl(_avatarUrl) && !_avatarFailed;

    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final t1 = Curves.easeInOutSine.transform(_pulseController.value);
        final t2 = Curves.easeInOutSine.transform(
          (_pulseController.value + 0.5) % 1.0,
        );
        return SizedBox(
          width: dimension + 80,
          height: dimension + 80,
          child: Stack(
            alignment: Alignment.center,
            children: [_ring(dimension, t1), _ring(dimension, t2), child!],
          ),
        );
      },
      child: showAvatar ? _buildAvatar(dimension) : _buildIconBubble(dimension),
    );
  }

  Widget _ring(double dimension, double t) {
    final scale = 1.0 + t * 0.8;
    final opacity = (1.0 - t).clamp(0.0, 1.0) * 0.4;
    return Opacity(
      opacity: opacity,
      child: Transform.scale(
        scale: scale,
        child: Container(
          width: dimension,
          height: dimension,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: _accentColor.withValues(alpha: 0.5),
              width: 3,
            ),
            boxShadow: [
              BoxShadow(
                color: _accentColor.withValues(alpha: 0.2),
                blurRadius: 20,
                spreadRadius: 5,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconBubble(double dimension) {
    return Container(
      width: dimension,
      height: dimension,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _accentColor.withValues(alpha: 0.4),
            _accentColor.withValues(alpha: 0.1),
          ],
        ),
        border: Border.all(
          color: _accentColor.withValues(alpha: 0.6),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: _accentColor.withValues(alpha: 0.3),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(_emoji, style: TextStyle(fontSize: dimension * 0.45)),
    );
  }

  Widget _buildAvatar(double dimension) {
    return Container(
      width: dimension,
      height: dimension,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: _accentColor.withValues(alpha: 0.8),
          width: 3,
        ),
        boxShadow: [
          BoxShadow(
            color: _accentColor.withValues(alpha: 0.3),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipOval(
        child: Image.network(
          _avatarUrl!,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _avatarFailed = true);
            });
            return _buildIconBubble(dimension);
          },
        ),
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _GlassActionButton(
            label: 'Dismiss',
            icon: Icons.close_rounded,
            baseColor: Colors.white24,
            textColor: Colors.white,
            onTap: () => _disableAlarm(context),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _GlassActionButton(
            label: 'Open',
            icon: Icons.arrow_forward_rounded,
            baseColor: _accentColor,
            textColor: Colors.white,
            onTap: () => _navigateToRelatedScreen(context),
          ),
        ),
      ],
    );
  }
}

/// High-performance glass action button with zero BackdropFilter raster overhead
class _GlassActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color baseColor;
  final Color textColor;
  final VoidCallback onTap;

  const _GlassActionButton({
    required this.label,
    required this.icon,
    required this.baseColor,
    required this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        highlightColor: Colors.white10,
        splashColor: Colors.white24,
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            color: baseColor.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: baseColor.withValues(alpha: 0.45),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: baseColor.withValues(alpha: 0.20),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: textColor, size: 22),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Isolated live clock widget to avoid rebuilding the parent screen every second
class _LiveClockText extends StatefulWidget {
  const _LiveClockText();

  @override
  State<_LiveClockText> createState() => _LiveClockTextState();
}

class _LiveClockTextState extends State<_LiveClockText> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      TimeOfDay.fromDateTime(_now).format(context),
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: Colors.white70,
        letterSpacing: 1.5,
      ),
    );
  }
}
