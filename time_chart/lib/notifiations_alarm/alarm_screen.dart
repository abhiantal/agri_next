// lib/notifiations_alarm/alarm_screen.dart
// HIGH PERFORMANCE - Instant Frame-1 Render without Shader Lag or Black Screen

import 'dart:async';
import 'dart:convert';
import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/core/Mode/navigation_bar_type.dart';
import 'package:time_chart/core/navigation/notification_navigation_handler.dart';
import 'package:time_chart/core/routes/app_routes.dart';
import 'package:time_chart/notifiations_alarm/alarm_manager_service.dart';
import 'package:time_chart/notifiations_alarm/tts_service.dart';
import 'package:time_chart/notifications/core/notification_content_builder.dart';
import 'package:time_chart/notifications/core/notification_text_registry.dart';
import 'package:time_chart/notifications/core/notification_tts_messages.dart';
import 'package:time_chart/notifications/core/notification_types.dart';
import 'package:time_chart/user_settings/providers/settings_provider.dart';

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
  late final String _cleanTitle;
  late final String _cleanBody;
  late final bool _isPomodoro;
  late final bool _isTtsMode;
  late final bool _isSnoozed;
  String? _avatarUrl;
  bool _avatarFailed = false;
  bool _isAlarmDismissed = false;
  bool _isSnoozing = false;
  Timer? _pomodoroTtsDelayTimer;

  @override
  void initState() {
    super.initState();
    _payloadMap = _decodePayload(widget.alarmSettings.payload);

    final typeValue = (_payloadMap['type'] ?? '').toString();
    _isPomodoro = typeValue == 'pomodoro';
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
    _isSnoozed = _payloadMap['is_snoozed'] == true;

    final notifSettings = SettingsProvider().notifications;
    _isTtsMode = _isPomodoro
        ? (_payloadMap['isTts'] == true && _payloadMap['isMuted'] != true)
        : ((_payloadMap['isTts'] == true) ||
              notifSettings.useTTS ||
              notifSettings.alarmSoundType == 'tts');

    _cleanTitle = _buildCleanHeadline();
    _cleanBody = _buildCleanBody();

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
    _pomodoroTtsDelayTimer?.cancel();
    _pomodoroTtsDelayTimer = null;
    unawaited(_ttsService.dispose());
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

  String _buildCleanHeadline() {
    final rawTitle = widget.alarmSettings.notificationSettings.title.trim();
    final rawBody = widget.alarmSettings.notificationSettings.body.trim();
    if (_notificationType != NotificationType.defaultType) {
      final formatted = NotificationContentBuilder.formatTitle(
        typeValue: _notificationType.value,
        itemName: rawTitle,
        extra: <String, dynamic>{
          ..._payloadMap,
          if (rawBody.isNotEmpty) 'body': rawBody,
        },
      );
      final stripped = NotificationContentBuilder.stripLeadingEmoji(formatted);
      return stripped.isNotEmpty ? stripped : formatted;
    }
    final stripped = NotificationContentBuilder.stripLeadingEmoji(rawTitle);
    if (stripped.isNotEmpty) return stripped;
    return rawTitle.isNotEmpty ? rawTitle : 'Scheduled Reminder';
  }

  String _buildCleanBody() {
    final rawBody = widget.alarmSettings.notificationSettings.body;
    final clean = NotificationContentBuilder.sanitizeContent(rawBody);
    if (clean.isNotEmpty) return clean;
    if (_notificationType != NotificationType.defaultType) {
      final settings = SettingsProvider().notifications;
      final fallback = NotificationTtsMessages.getStrings(
        typeValue: _notificationType.value,
        title: _cleanTitle,
        body: '',
        extra: _payloadMap,
        assistantName: settings.ttsAssistantName.isNotEmpty
            ? settings.ttsAssistantName
            : 'Nova',
      ).displayBody.trim();
      if (fallback.isNotEmpty) return fallback;
    }
    return 'Scheduled reminder is ready — open to view details or snooze for 10 minutes.';
  }

  void _triggerTtsIfNeeded() async {
    try {
      final settings = SettingsProvider().notifications;

      if (!_isTtsMode) {
        return;
      }

      final audioPath = (widget.alarmSettings.assetAudioPath ?? '')
          .toLowerCase();
      final isSynthesizedTts = audioPath.endsWith('.wav');
      if (isSynthesizedTts) {
        return;
      }

      if (_isPomodoro) {
        final bool hasActivePomodoroTune =
            audioPath.isNotEmpty &&
            !audioPath.endsWith('silence.mp3') &&
            _payloadMap['isMuted'] != true;

        Future<void> speakPomodoroPrompt() async {
          if (!mounted || _isAlarmDismissed) return;
          final customSentence = (_payloadMap['ttsSentence'] ?? '')
              .toString()
              .trim();
          final announcement = customSentence.isNotEmpty
              ? customSentence
              : NotificationTextRegistry.buildAnnouncement(
                  typeValue: 'pomodoro',
                  title: _cleanTitle,
                  body: _cleanBody,
                  assistantName: settings.ttsAssistantName.isNotEmpty
                      ? settings.ttsAssistantName
                      : 'Nova',
                  extra: _payloadMap,
                );

          await _ttsService.speakText(
            announcement,
            voiceType: (_payloadMap['ttsVoiceType'] ?? 'mentor').toString(),
            customVoiceName: _payloadMap['customTtsVoiceName']?.toString(),
            customVoiceLocale: _payloadMap['customTtsVoiceLocale']?.toString(),
            volume:
                (widget.alarmSettings.volumeSettings.volume ??
                        settings.alarmVolume)
                    .clamp(0.15, 1.0),
            useAlarmStream: true,
          );
        }

        // Preserve the user's chosen Pomodoro tune/song until dismissed. If
        // muted or silence-only, stop native audio first; otherwise wait briefly
        // so the tune is clearly heard before speaking the coach prompt once.
        if (!hasActivePomodoroTune) {
          try {
            await AlarmManagerService.stopAlarmAudio(widget.alarmSettings.id);
          } catch (_) {}
          await speakPomodoroPrompt();
        } else {
          _pomodoroTtsDelayTimer?.cancel();
          _pomodoroTtsDelayTimer = Timer(
            const Duration(milliseconds: 1800),
            () => unawaited(speakPomodoroPrompt()),
          );
        }
        return;
      }

      // Stop background alarm audio so TTS speaks with 100% clarity
      try {
        await AlarmManagerService.stopAlarmAudio(widget.alarmSettings.id);
      } catch (_) {}

      if (!mounted || _isAlarmDismissed) return;

      final typeValue = (_payloadMap['type'] ?? '').toString();

      final announcement = NotificationTextRegistry.buildAnnouncement(
        typeValue: typeValue,
        title: _cleanTitle,
        body: _cleanBody,
        assistantName: settings.ttsAssistantName.isNotEmpty
            ? settings.ttsAssistantName
            : 'Nova',
        extra: _payloadMap,
      );

      // Speak continuously 3 times over Android's Alarm volume stream
      for (int i = 0; i < 3; i++) {
        if (!mounted || _isAlarmDismissed) break;

        await _ttsService.speakText(
          announcement,
          voiceType: settings.ttsVoice,
          customVoiceName: settings.customTtsVoiceName,
          customVoiceLocale: settings.customTtsVoiceLocale,
          volume: settings.alarmVolume,
          useAlarmStream: true,
        );

        if (i < 2 && mounted && !_isAlarmDismissed) {
          await Future.delayed(const Duration(milliseconds: 1200));
        }
      }
    } catch (_) {}
  }

  Future<void> _snoozeAlarm(BuildContext _) async {
    if (_isAlarmDismissed || _isSnoozing) return;
    _isSnoozing = true;
    _isAlarmDismissed = true;
    _pomodoroTtsDelayTimer?.cancel();
    _pomodoroTtsDelayTimer = null;
    HapticFeedback.mediumImpact().ignore();
    unawaited(_ttsService.stop());
    await AlarmManagerService.snoozeAlarm(widget.alarmSettings);
    _popAlarmRoute();
  }

  Future<void> _disableAlarm(BuildContext _) async {
    if (_isAlarmDismissed) return;
    _isAlarmDismissed = true;
    _pomodoroTtsDelayTimer?.cancel();
    _pomodoroTtsDelayTimer = null;
    HapticFeedback.lightImpact().ignore();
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
    _pomodoroTtsDelayTimer?.cancel();
    _pomodoroTtsDelayTimer = null;
    AlarmManagerService.markAlarmDismissed(
      widget.alarmSettings.id,
      fromUser: true,
    );
    unawaited(_ttsService.stop());
    await AlarmManagerService.stopAlarm(widget.alarmSettings.id);
    await AlarmManagerService.setLockscreenVisibility(false, unlock: true);

    final typeValue = (_payloadMap['type'] ?? '').toString();
    final targetId = (_payloadMap['targetId'] ?? _payloadMap['target_id'])
        ?.toString();

    final notificationData = NotificationData(
      type: typeValue.isNotEmpty ? typeValue : _notificationType.value,
      title: _cleanTitle,
      body: _cleanBody,
      data: _payloadMap,
      targetId: targetId,
    );

    // 1. Pop AlarmScreen cleanly so it completely exits the view hierarchy
    _popAlarmRoute();

    // 2. Allow pop transition to finish so AlarmScreen is completely gone
    await Future.delayed(const Duration(milliseconds: 100));

    // 3. If app was cold-started directly into the alarm over /splash, establish
    // the home navigation shell before pushing the destination detail screen.
    try {
      final currentLoc = AppRoutes
          .router
          .routerDelegate
          .currentConfiguration
          .uri
          .toString();
      if (currentLoc.isEmpty || currentLoc == '/splash' || currentLoc == '/') {
        final isSocial =
            SettingsProvider().navigationBarType == NavigationBarType.social;
        AppRoutes.router.go(isSocial ? '/socialNav' : '/personalNav');
        await Future.delayed(const Duration(milliseconds: 120));
      }
    } catch (_) {}

    // 4. Navigate using the root context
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

            // 3. Main Alarm Content - 100% visible on Frame 1, overflow-free
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24.0,
                      vertical: 16.0,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 32.0).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Column(
                            children: [
                              const SizedBox(height: 8),
                              _buildTopStatusPills(),
                              const SizedBox(height: 16),
                              _LiveClockDisplay(accentColor: _accentColor),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Column(
                              children: [
                                _buildAvatarOrIcon(screenSize),
                                const SizedBox(height: 20),
                                Text(
                                  _cleanTitle,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: 0.2,
                                    height: 1.25,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.06),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.12,
                                      ),
                                      width: 1,
                                    ),
                                  ),
                                  child: Text(
                                    _cleanBody,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white.withValues(
                                        alpha: 0.88,
                                      ),
                                      height: 1.45,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _buildActionButtons(context),
                        ],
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

  Widget _buildTopStatusPills() {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildCategoryChip(),
        _buildModePill(),
        if (_isSnoozed) _buildSnoozedPill(),
      ],
    );
  }

  Widget _buildCategoryChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: _accentColor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _accentColor.withValues(alpha: 0.38),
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
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.2,
          color: _accentColor.computeLuminance() > 0.5
              ? _accentColor
              : Colors.white.withValues(alpha: 0.92),
        ),
      ),
    );
  }

  Widget _buildModePill() {
    final String label = _isTtsMode ? 'NOVA VOICE' : 'ALARM SOUND';
    final IconData icon = _isTtsMode
        ? Icons.record_voice_over_rounded
        : Icons.notifications_active_rounded;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white70),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSnoozedPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.snooze_rounded, size: 13, color: Color(0xFFFCD34D)),
          SizedBox(width: 5),
          Text(
            'SNOOZED',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: Color(0xFFFCD34D),
            ),
          ),
        ],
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
    final double dimension = (screenSize.width * 0.34).clamp(108.0, 168.0);
    final bool showAvatar = _isValidHttpUrl(_avatarUrl) && !_avatarFailed;

    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final t1 = Curves.easeInOutSine.transform(_pulseController.value);
        final t2 = Curves.easeInOutSine.transform(
          (_pulseController.value + 0.5) % 1.0,
        );
        return SizedBox(
          width: dimension + 68,
          height: dimension + 68,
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SnoozePillButton(
          label: 'Snooze · 10 mins',
          accentColor: _accentColor,
          onTap: () => _snoozeAlarm(context),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _GlassActionButton(
                label: 'Dismiss',
                icon: Icons.alarm_off_rounded,
                baseColor: Colors.white24,
                textColor: Colors.white,
                onTap: () => _disableAlarm(context),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _GlassActionButton(
                label: 'Open',
                icon: Icons.arrow_forward_rounded,
                baseColor: _accentColor,
                textColor: Colors.white,
                isPrimary: true,
                onTap: () => _navigateToRelatedScreen(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _SnoozePillButton extends StatelessWidget {
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  const _SnoozePillButton({
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        splashColor: accentColor.withValues(alpha: 0.25),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.18),
              width: 1,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.snooze_rounded, size: 18, color: accentColor),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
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

/// High-performance glass action button with zero BackdropFilter raster overhead
class _GlassActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color baseColor;
  final Color textColor;
  final bool isPrimary;
  final VoidCallback onTap;

  const _GlassActionButton({
    required this.label,
    required this.icon,
    required this.baseColor,
    required this.textColor,
    this.isPrimary = false,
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          decoration: BoxDecoration(
            color: isPrimary
                ? baseColor.withValues(alpha: 0.38)
                : baseColor.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isPrimary
                  ? baseColor.withValues(alpha: 0.78)
                  : baseColor.withValues(alpha: 0.40),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: baseColor.withValues(alpha: isPrimary ? 0.28 : 0.16),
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
                Icon(icon, color: textColor, size: 21),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    letterSpacing: 0.4,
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

/// Isolated hero live clock widget to avoid rebuilding the parent screen every second
class _LiveClockDisplay extends StatefulWidget {
  final Color accentColor;

  const _LiveClockDisplay({required this.accentColor});

  @override
  State<_LiveClockDisplay> createState() => _LiveClockDisplayState();
}

class _LiveClockDisplayState extends State<_LiveClockDisplay> {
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
    final bool use24Hour = MediaQuery.alwaysUse24HourFormatOf(context);
    final String timeStr = use24Hour
        ? DateFormat('HH:mm').format(_now)
        : DateFormat('h:mm').format(_now);
    final String amPm = use24Hour ? '' : DateFormat('a').format(_now);
    final String dateStr = DateFormat('EEEE, d MMM').format(_now);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                timeStr,
                style: const TextStyle(
                  fontSize: 54,
                  fontWeight: FontWeight.w200,
                  color: Colors.white,
                  letterSpacing: -1.5,
                  height: 1.0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (amPm.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  amPm,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: widget.accentColor.computeLuminance() > 0.5
                        ? widget.accentColor
                        : Colors.white70,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          dateStr,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.65),
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}
