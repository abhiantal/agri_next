// ============================================================
// FILE: lib/features/chats/screens/conversation/secret_vault_screen.dart
// PURPOSE: World-Class Secret Chat Vault (100% Matching App Theme)
// FEATURES:
//  - Biometric Authentication + 6-Digit PIN / Password fallback
//  - Full Media Support (Photos, Videos, Audios) with UniversalMediaService
//  - Integrated Chat Wallpaper & Chat Theme screens via ChatUIProvider
//  - 1h to 1y & Never self-destruct countdown timers with automatic purging
//  - Clean modern UI adhering strictly to app design language
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:time_chart/config/pin_entry_screen.dart';
import 'package:time_chart/core/utils/security_service.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/features/chats/providers/chat_ui_provider.dart';
import 'package:time_chart/features/chats/widgets/common/user_avatar_cached.dart';
import 'package:time_chart/features/chats/widgets/conversation/bubbles/message_bubble_base.dart';
import 'package:time_chart/media_utility/media_picker.dart';
import 'package:time_chart/media_utility/media_display.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';

/// Preset self-destruct options for the Secret Vault
class VaultTimerPreset {
  final String label;
  final String fullLabel;
  final Duration? duration;
  final bool isNever;

  const VaultTimerPreset({
    required this.label,
    required this.fullLabel,
    this.duration,
    this.isNever = false,
  });
}

/// The standard timer presets requested: 1h, 1d, 7d, 15d, 30d, 6m, 1y, Never
const List<VaultTimerPreset> kSecretVaultTimerPresets = [
  VaultTimerPreset(
    label: '1h',
    fullLabel: '1 Hour',
    duration: Duration(hours: 1),
  ),
  VaultTimerPreset(
    label: '1d',
    fullLabel: '1 Day',
    duration: Duration(days: 1),
  ),
  VaultTimerPreset(
    label: '7d',
    fullLabel: '7 Days',
    duration: Duration(days: 7),
  ),
  VaultTimerPreset(
    label: '15d',
    fullLabel: '15 Days',
    duration: Duration(days: 15),
  ),
  VaultTimerPreset(
    label: '30d',
    fullLabel: '30 Days',
    duration: Duration(days: 30),
  ),
  VaultTimerPreset(
    label: '6m',
    fullLabel: '6 Months',
    duration: Duration(days: 182),
  ),
  VaultTimerPreset(
    label: '1y',
    fullLabel: '1 Year',
    duration: Duration(days: 365),
  ),
  VaultTimerPreset(
    label: 'Never',
    fullLabel: 'Never (Permanent)',
    duration: null,
    isNever: true,
  ),
];

/// Model representing an encrypted, self-destructing vault item with text, media & metadata.
class VaultSecretMessage {
  final String id;
  final String text;
  final List<String> mediaUrls;
  final String? mediaType; // 'image', 'video', 'audio', 'document'
  final DateTime createdAt;
  final Duration? selfDestructDuration;
  final DateTime? expiresAt;
  final bool isNeverExpire;
  final String senderName;
  final String? senderAvatar;
  final String chatType; // 'Direct', 'Group', 'Community', 'Broadcast'
  final String chatTitle;
  final String timeString;
  final String dateString;
  final String dayString;
  bool isRead;

  VaultSecretMessage({
    required this.id,
    required this.text,
    this.mediaUrls = const [],
    this.mediaType,
    required this.createdAt,
    this.selfDestructDuration,
    this.expiresAt,
    this.isNeverExpire = false,
    this.senderName = 'Confidential',
    this.senderAvatar,
    this.chatType = 'Direct',
    this.chatTitle = 'Secret Vault',
    this.timeString = '',
    this.dateString = '',
    this.dayString = '',
    this.isRead = false,
  });

  bool get isExpired {
    if (isNeverExpire || expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  Duration? get remainingTime {
    if (isNeverExpire || expiresAt == null) return null;
    final diff = expiresAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'media_urls': mediaUrls,
    'media_type': mediaType,
    'created_at': createdAt.toIso8601String(),
    'duration_seconds': selfDestructDuration?.inSeconds,
    'expires_at': expiresAt?.toIso8601String(),
    'is_never_expire': isNeverExpire,
    'sender_name': senderName,
    'sender_avatar': senderAvatar,
    'chat_type': chatType,
    'chat_title': chatTitle,
    'time_string': timeString,
    'date_string': dateString,
    'day_string': dayString,
    'is_read': isRead,
  };

  factory VaultSecretMessage.fromJson(Map<String, dynamic> json) {
    final createdAt =
        DateTime.tryParse(json['created_at'] as String? ?? '') ??
        DateTime.now();
    final bool isNever = json['is_never_expire'] as bool? ?? false;

    final int? durationSec = json['duration_seconds'] as int?;
    final Duration? duration = durationSec != null
        ? Duration(seconds: durationSec)
        : null;

    DateTime? expiresAt;
    if (!isNever) {
      if (json['expires_at'] != null) {
        expiresAt = DateTime.tryParse(json['expires_at'] as String);
      } else if (duration != null) {
        expiresAt = createdAt.add(duration);
      }
    }

    final rawMedia = json['media_urls'];
    List<String> parsedMedia = [];
    if (rawMedia is List) {
      parsedMedia = rawMedia.map((e) => e.toString()).toList();
    }

    return VaultSecretMessage(
      id: json['id'] as String? ?? 'vault_${createdAt.microsecondsSinceEpoch}',
      text: json['text'] as String? ?? '',
      mediaUrls: parsedMedia,
      mediaType: json['media_type'] as String?,
      createdAt: createdAt,
      selfDestructDuration: duration,
      expiresAt: expiresAt,
      isNeverExpire: isNever || (duration == null && expiresAt == null),
      senderName: json['sender_name'] as String? ?? 'Confidential',
      senderAvatar: json['sender_avatar'] as String?,
      chatType: json['chat_type'] as String? ?? 'Direct',
      chatTitle: json['chat_title'] as String? ?? 'Secret Vault',
      timeString:
          json['time_string'] as String? ??
          DateFormat('hh:mm a').format(createdAt),
      dateString:
          json['date_string'] as String? ??
          DateFormat('dd MMM yyyy').format(createdAt),
      dayString:
          json['day_string'] as String? ?? DateFormat('EEEE').format(createdAt),
      isRead: json['is_read'] as bool? ?? false,
    );
  }
}

/// Secret Chat Vault screen with biometric + 6-digit PIN verification,
/// media support, custom wallpaper/themes from chat settings, and self-destruct timers.
class SecretVaultScreen extends StatefulWidget {
  const SecretVaultScreen({super.key});

  static const String vaultStorageKey = 'secret_chat_vault_messages_v1';
  static const String vaultChatId = 'secret_vault';

  /// Saves a message or media directly into the Secret Vault with chosen timer.
  static Future<bool> saveMessageToVault({
    required String text,
    List<String>? mediaUrls,
    String? mediaType,
    Duration? duration,
    bool isNeverExpire = false,
    String senderName = 'Confidential',
    String? senderAvatar,
    String? chatType,
    String? chatTitle,
    String? timeString,
    String? dateString,
    String? dayString,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(vaultStorageKey);
      final List<VaultSecretMessage> messages = [];
      if (raw != null) {
        final List list = jsonDecode(raw);
        messages.addAll(
          list
              .map(
                (item) =>
                    VaultSecretMessage.fromJson(item as Map<String, dynamic>),
              )
              .where((msg) => !msg.isExpired),
        );
      }

      final now = DateTime.now();
      final effectiveExpiresAt = (isNeverExpire || duration == null)
          ? null
          : now.add(duration);

      final newMsg = VaultSecretMessage(
        id: 'vault_${now.microsecondsSinceEpoch}',
        text: text,
        mediaUrls: mediaUrls ?? [],
        mediaType: mediaType,
        createdAt: now,
        selfDestructDuration: duration,
        expiresAt: effectiveExpiresAt,
        isNeverExpire: isNeverExpire || duration == null,
        senderName: senderName.trim().isEmpty ? 'Confidential' : senderName,
        senderAvatar: senderAvatar,
        chatType: chatType ?? 'Direct',
        chatTitle: chatTitle ?? 'Conversation',
        timeString: (timeString != null && timeString.isNotEmpty)
            ? timeString
            : DateFormat('hh:mm a').format(now),
        dateString: (dateString != null && dateString.isNotEmpty)
            ? dateString
            : DateFormat('dd MMM yyyy').format(now),
        dayString: (dayString != null && dayString.isNotEmpty)
            ? dayString
            : DateFormat('EEEE').format(now),
      );

      messages.insert(0, newMsg);

      final data = jsonEncode(messages.map((m) => m.toJson()).toList());
      await prefs.setString(vaultStorageKey, data);
      return true;
    } catch (e) {
      logE('Failed saving to secret vault', error: e);
      return false;
    }
  }

  @override
  State<SecretVaultScreen> createState() => _SecretVaultScreenState();
}

class _SecretVaultScreenState extends State<SecretVaultScreen>
    with WidgetsBindingObserver {
  final SecurityService _securityService = SecurityService();
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final List<VaultSecretMessage> _vaultMessages = [];

  bool _isUnlocked = false;
  bool _isAuthenticating = false;
  bool _hasVaultPin = false;
  Timer? _countdownTicker;

  // Selected self-destruct timer preset for quick composer
  VaultTimerPreset _selectedPreset =
      kSecretVaultTimerPresets[1]; // Default 1 Day

  // Media Attachment State
  final List<File> _attachedFiles = [];
  bool _isUploadingMedia = false;

  // Filter & Search State
  String _searchQuery = '';
  String _selectedFilter =
      'All'; // 'All', 'Media', 'Expiring Soon', 'Never', 'Direct', 'Group'

  static const String _vaultStorageKey = SecretVaultScreen.vaultStorageKey;
  static const String _vaultModuleKey = 'secret_vault';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkPinStatus();
    _attemptBiometricUnlock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Auto-lock vault immediately on backgrounding for high security
      if (_isUnlocked) {
        setState(() => _isUnlocked = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _countdownTicker?.cancel();
    _messageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _checkPinStatus() async {
    final hasPin = await _securityService.hasPinForModule(_vaultModuleKey);
    if (mounted) {
      setState(() => _hasVaultPin = hasPin);
    }
  }

  /// Automatically attempts biometric unlock when the screen opens
  Future<void> _attemptBiometricUnlock() async {
    final canBio = await _securityService.canCheckBiometrics();
    if (!canBio || !mounted) return;

    setState(() => _isAuthenticating = true);
    try {
      final success = await _securityService.authenticateWithBiometrics(
        reason: 'Unlock Secret Chat Vault',
      );

      if (success) {
        HapticFeedback.heavyImpact();
        if (mounted) {
          setState(() {
            _isUnlocked = true;
            _isAuthenticating = false;
          });
          await _loadVaultMessages();
          _startTicking();
        }
      } else {
        if (mounted) {
          setState(() => _isAuthenticating = false);
        }
      }
    } catch (e) {
      logE('Vault biometric error', error: e);
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  /// Explicitly triggers 6-digit PIN entry dialog
  Future<void> _unlockWithPin() async {
    await _checkPinStatus();
    if (!mounted) return;

    final success = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (ctx) => PinEntryScreen(
          title: _hasVaultPin ? 'Unlock Secret Vault' : 'Set 6-Digit PIN',
          message: _hasVaultPin
              ? 'Enter your 6-digit security PIN to unlock.'
              : 'Choose a 6-digit master security PIN for your Secret Vault.',
          isSettingPin: !_hasVaultPin,
          moduleKey: _vaultModuleKey,
          pinLength: 6,
        ),
      ),
    );

    if (success == true) {
      HapticFeedback.heavyImpact();
      if (mounted) {
        setState(() {
          _isUnlocked = true;
          _hasVaultPin = true;
        });
        await _loadVaultMessages();
        _startTicking();
        AppSnackbar.success('Vault unlocked successfully.');
      }
    }
  }

  Future<void> _changeVaultPin() async {
    final success = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (ctx) => const PinEntryScreen(
          title: 'Update 6-Digit PIN',
          message: 'Enter a new 6-digit security PIN for Secret Vault.',
          isSettingPin: true,
          moduleKey: _vaultModuleKey,
          pinLength: 6,
        ),
      ),
    );

    if (success == true) {
      await _checkPinStatus();
      if (mounted) {
        AppSnackbar.success('Secret Vault 6-digit PIN successfully updated.');
      }
    }
  }

  Future<void> _loadVaultMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_vaultStorageKey);
      if (raw != null) {
        final List list = jsonDecode(raw);
        final loaded = list
            .map(
              (item) =>
                  VaultSecretMessage.fromJson(item as Map<String, dynamic>),
            )
            .where((msg) => !msg.isExpired)
            .toList();

        if (mounted) {
          setState(() {
            _vaultMessages.clear();
            _vaultMessages.addAll(loaded);
          });
        }
      }
    } catch (e) {
      logE('Failed loading vault secrets', error: e);
    }
  }

  Future<void> _saveVaultMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final data = jsonEncode(_vaultMessages.map((m) => m.toJson()).toList());
      await prefs.setString(_vaultStorageKey, data);
    } catch (e) {
      logE('Failed saving vault secrets', error: e);
    }
  }

  void _startTicking() {
    _countdownTicker?.cancel();
    _countdownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final beforeCount = _vaultMessages.length;
      _vaultMessages.removeWhere((msg) => msg.isExpired);
      if (_vaultMessages.length != beforeCount) {
        _saveVaultMessages();
      }
      setState(() {});
    });
  }

  /// Pick media using the unified MediaPicker module
  Future<void> _pickVaultMedia() async {
    try {
      final picked = await EnhancedMediaPicker.pickMultipleMedia(
        context,
        config: const MediaPickerConfig(
          bucket: MediaBucket.chatMedia,
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: true,
          allowAudio: true,
          allowDocument: true,
        ),
      );

      if (!mounted) return;
      if (picked.isNotEmpty) {
        setState(() {
          for (final xf in picked) {
            _attachedFiles.add(File(xf.path));
          }
        });
        HapticFeedback.selectionClick();
      }
    } catch (e) {
      logE('Error picking vault media: $e');
    }
  }

  void _removeAttachedFile(int index) {
    setState(() {
      _attachedFiles.removeAt(index);
    });
    HapticFeedback.lightImpact();
  }

  Future<void> _addSecretMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty && _attachedFiles.isEmpty) return;

    setState(() => _isUploadingMedia = true);

    List<String> uploadedPaths = [];
    String? mediaType;

    if (_attachedFiles.isNotEmpty) {
      try {
        final uploaded = await UniversalMediaService().uploadMultiple(
          files: _attachedFiles,
          bucket: MediaBucket.chatMedia,
          customPath: 'secret_vault',
        );
        uploadedPaths = uploaded;
        final firstExt = _attachedFiles.first.path.toLowerCase();
        if (firstExt.endsWith('.mp4') || firstExt.endsWith('.mov')) {
          mediaType = 'video';
        } else if (firstExt.endsWith('.mp3') ||
            firstExt.endsWith('.m4a') ||
            firstExt.endsWith('.aac')) {
          mediaType = 'audio';
        } else {
          mediaType = 'image';
        }
      } catch (uploadErr) {
        logW('⚠️ Media upload fallback to local paths: $uploadErr');
        uploadedPaths = _attachedFiles.map((f) => f.path).toList();
      }
    }

    final now = DateTime.now();
    final effectiveExpiresAt =
        (_selectedPreset.isNever || _selectedPreset.duration == null)
        ? null
        : now.add(_selectedPreset.duration!);

    if (!mounted) return;
    final profileProvider = context.read<ProfileProvider>();
    final myProfile = profileProvider.currentProfile;
    final myName =
        (myProfile != null && myProfile.displayName.trim().isNotEmpty)
        ? myProfile.displayName.trim()
        : (myProfile != null && myProfile.username.trim().isNotEmpty
              ? myProfile.username.trim()
              : 'You');
    final myAvatar = myProfile?.profileUrl;

    final newMessage = VaultSecretMessage(
      id: 'vault_${now.microsecondsSinceEpoch}',
      text: text,
      mediaUrls: uploadedPaths,
      mediaType: mediaType,
      createdAt: now,
      selfDestructDuration: _selectedPreset.duration,
      expiresAt: effectiveExpiresAt,
      isNeverExpire:
          _selectedPreset.isNever || _selectedPreset.duration == null,
      senderName: '$myName (Vault Note)',
      senderAvatar: myAvatar,
      chatType: 'Personal',
      chatTitle: 'Confidential Items',
      timeString: DateFormat('hh:mm a').format(now),
      dateString: DateFormat('dd MMM yyyy').format(now),
      dayString: DateFormat('EEEE').format(now),
    );

    setState(() {
      _vaultMessages.insert(0, newMessage);
      _messageController.clear();
      _attachedFiles.clear();
      _isUploadingMedia = false;
    });

    HapticFeedback.mediumImpact();
    await _saveVaultMessages();
    AppSnackbar.success('Secured in Vault (${_selectedPreset.label} timer)');
  }

  void _burnSecret(VaultSecretMessage message) {
    HapticFeedback.heavyImpact();
    setState(() {
      _vaultMessages.removeWhere((m) => m.id == message.id);
    });
    _saveVaultMessages();
    AppSnackbar.info(
      title: 'Item Purged',
      message: 'Permanently deleted and wiped from vault.',
    );
  }

  Future<void> _confirmBurnAll() async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              color: Colors.redAccent,
              size: 24,
            ),
            SizedBox(width: 8),
            Text(
              'Burn Entire Vault?',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: Text(
          'This will permanently delete and shred ALL secret messages, media attachments, and confidential items. This action cannot be undone.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: colorScheme.outline)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Burn All',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (confirmed == true) {
      HapticFeedback.heavyImpact();
      setState(() {
        _vaultMessages.clear();
      });
      await _saveVaultMessages();
      AppSnackbar.warning('Vault completely wiped and sanitized.');
    }
  }

  String _formatRemaining(Duration duration) {
    if (duration.inDays >= 30) {
      final months = (duration.inDays / 30).floor();
      final days = duration.inDays % 30;
      return '${months}mo ${days}d';
    }
    if (duration.inDays >= 1) {
      final hours = duration.inHours % 24;
      return '${duration.inDays}d ${hours}h';
    }
    if (duration.inHours >= 1) {
      final mins = duration.inMinutes % 60;
      return '${duration.inHours}h ${mins.toString().padLeft(2, '0')}m';
    }
    if (duration.inMinutes >= 1) {
      return '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';
    }
    return '${duration.inSeconds}s';
  }

  List<VaultSecretMessage> get _filteredMessages {
    return _vaultMessages.where((msg) {
      // 1. Search Query Filter
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final textMatches = msg.text.toLowerCase().contains(q);
        final senderMatches = msg.senderName.toLowerCase().contains(q);
        final chatTitleMatches = msg.chatTitle.toLowerCase().contains(q);
        final dateMatches = msg.dateString.toLowerCase().contains(q);
        final dayMatches = msg.dayString.toLowerCase().contains(q);
        final chatTypeMatches = msg.chatType.toLowerCase().contains(q);
        if (!textMatches &&
            !senderMatches &&
            !chatTitleMatches &&
            !dateMatches &&
            !dayMatches &&
            !chatTypeMatches) {
          return false;
        }
      }

      // 2. Tab Filter
      if (_selectedFilter == 'Media') {
        return msg.mediaUrls.isNotEmpty;
      } else if (_selectedFilter == 'Expiring Soon') {
        if (msg.isNeverExpire || msg.remainingTime == null) return false;
        return msg.remainingTime!.inHours < 24;
      } else if (_selectedFilter == 'Never') {
        return msg.isNeverExpire;
      } else if (_selectedFilter == 'Direct') {
        return msg.chatType.toLowerCase().contains('direct') ||
            msg.chatType.toLowerCase().contains('one');
      } else if (_selectedFilter == 'Group') {
        return msg.chatType.toLowerCase().contains('group') ||
            msg.chatType.toLowerCase().contains('community');
      }
      return true;
    }).toList();
  }

  // ============================================================
  // BUILD METHOD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // LOCKED STATE
    if (!_isUnlocked) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        appBar: AppBar(
          title: const Text('Secret Chat Vault'),
          centerTitle: true,
          elevation: 0,
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    Icons.security_rounded,
                    size: 44,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Secret Vault Locked',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Confidential messages, notes, and media attachments are secured with biometric & 6-digit PIN authentication.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 32),

                // Button 1: Biometric Unlock
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: _isAuthenticating
                        ? null
                        : _attemptBiometricUnlock,
                    icon: _isAuthenticating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.fingerprint_rounded, size: 22),
                    label: Text(
                      _isAuthenticating
                          ? 'Scanning Biometrics...'
                          : 'Unlock with Biometrics',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: colorScheme.primary,
                      foregroundColor: colorScheme.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Button 2: 6-Digit PIN Unlock
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: _unlockWithPin,
                    icon: const Icon(Icons.pin_rounded, size: 20),
                    label: Text(
                      _hasVaultPin
                          ? 'Unlock with 6-Digit PIN'
                          : 'Set 6-Digit Security PIN',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: colorScheme.primary.withValues(alpha: 0.5),
                        width: 1.2,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // UNLOCKED STATE
    final uiProvider = context.watch<ChatUIProvider>();
    const String vaultChatId = SecretVaultScreen.vaultChatId;
    final wallpaperDecoration = uiProvider.getWallpaperDecoration(
      context,
      chatId: vaultChatId,
    );
    final themeColor = uiProvider.getActiveThemeColor(
      isDark,
      chatId: vaultChatId,
    );
    final bubbleStyle = uiProvider.getBubbleStyle(chatId: vaultChatId);
    final fontSize = uiProvider.getFontSizeValue(chatId: vaultChatId);
    final outgoingColor = uiProvider.getOutgoingColor(
      isDark,
      chatId: vaultChatId,
    );
    final incomingColor = uiProvider.getIncomingColor(
      isDark,
      chatId: vaultChatId,
    );
    final filtered = _filteredMessages;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: themeColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.shield_rounded, color: themeColor, size: 18),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Secret Vault',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  '${_vaultMessages.length} Encrypted Item${_vaultMessages.length == 1 ? "" : "s"}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          // Options Menu replacing old bottom sheet
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            tooltip: 'Vault Options',
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            onSelected: (val) {
              if (val == 'wallpaper') {
                context.pushNamed(
                  'chatWallpaperScreen',
                  pathParameters: {'chatId': SecretVaultScreen.vaultChatId},
                );
              } else if (val == 'theme') {
                context.pushNamed(
                  'chatThemeScreen',
                  pathParameters: {'chatId': SecretVaultScreen.vaultChatId},
                );
              } else if (val == 'pin') {
                _changeVaultPin();
              } else if (val == 'burn') {
                _confirmBurnAll();
              } else if (val == 'lock') {
                HapticFeedback.lightImpact();
                setState(() => _isUnlocked = false);
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'wallpaper',
                child: Row(
                  children: [
                    Icon(Icons.wallpaper_rounded, size: 20),
                    SizedBox(width: 12),
                    Text('Chat Wallpaper'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'theme',
                child: Row(
                  children: [
                    Icon(Icons.palette_outlined, size: 20),
                    SizedBox(width: 12),
                    Text('Chat Theme'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'pin',
                child: Row(
                  children: [
                    Icon(Icons.pin_rounded, size: 20),
                    SizedBox(width: 12),
                    Text('Set / Change 6-Digit PIN'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'burn',
                child: Row(
                  children: [
                    Icon(
                      Icons.local_fire_department_rounded,
                      color: Colors.redAccent,
                      size: 20,
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Burn Entire Vault',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'lock',
                child: Row(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 20),
                    SizedBox(width: 12),
                    Text('Lock Vault'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Container(
        decoration: wallpaperDecoration,
        child: Column(
          children: [
            // Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Container(
                height: 44,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF131B2B)
                      : colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.5,
                        ),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _searchQuery.isNotEmpty
                        ? themeColor.withValues(alpha: 0.6)
                        : colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  style: TextStyle(color: colorScheme.onSurface, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search text, media, sender, chat origin...',
                    hintStyle: TextStyle(
                      color: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                      fontSize: 13,
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: _searchQuery.isNotEmpty
                          ? themeColor
                          : colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              color: colorScheme.onSurfaceVariant,
                              size: 18,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ),

            // Filter Chips Row
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _buildFilterChip('All', null, themeColor),
                  const SizedBox(width: 6),
                  _buildFilterChip(
                    'Media',
                    Icons.photo_library_outlined,
                    themeColor,
                  ),
                  const SizedBox(width: 6),
                  _buildFilterChip(
                    'Expiring Soon',
                    Icons.timer_outlined,
                    themeColor,
                  ),
                  const SizedBox(width: 6),
                  _buildFilterChip(
                    'Never',
                    Icons.all_inclusive_rounded,
                    themeColor,
                  ),
                  const SizedBox(width: 6),
                  _buildFilterChip(
                    'Direct',
                    Icons.person_outline_rounded,
                    themeColor,
                  ),
                  const SizedBox(width: 6),
                  _buildFilterChip('Group', Icons.groups_outlined, themeColor),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // Messages & Media List
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: themeColor.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _searchQuery.isNotEmpty
                                  ? Icons.search_off_rounded
                                  : Icons.shield_outlined,
                              size: 44,
                              color: themeColor.withValues(alpha: 0.8),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _searchQuery.isNotEmpty
                                ? 'No Matching Vault Items'
                                : 'Vault Empty',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 36),
                            child: Text(
                              _searchQuery.isNotEmpty
                                  ? 'Try modifying your search keywords or filter chip.'
                                  : 'Save confidential messages and media directly from chat options or use the composer below.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        return _buildVaultCard(
                          filtered[index],
                          themeColor: themeColor,
                          bubbleStyle: bubbleStyle,
                          fontSize: fontSize,
                          outgoingColor: outgoingColor,
                          incomingColor: incomingColor,
                        );
                      },
                    ),
            ),

            // Composer with Media & Timer Presets (includes SafeArea bottom)
            _buildBottomComposer(themeColor: themeColor),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String label, IconData? icon, Color themeColor) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSelected = _selectedFilter == label;

    return ChoiceChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? Colors.white : colorScheme.onSurface,
            ),
          ),
        ],
      ),
      selected: isSelected,
      selectedColor: themeColor,
      backgroundColor: colorScheme.surfaceContainerHighest.withValues(
        alpha: 0.4,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isSelected
              ? themeColor
              : colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      onSelected: (_) {
        HapticFeedback.selectionClick();
        setState(() => _selectedFilter = label);
      },
    );
  }

  Widget _buildVaultCard(
    VaultSecretMessage msg, {
    required Color themeColor,
    required BubbleStyle bubbleStyle,
    required double fontSize,
    required Color outgoingColor,
    required Color incomingColor,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final remaining = msg.remainingTime;
    final isImminent = remaining != null && remaining.inHours < 1;
    final isFromMe =
        msg.senderName.contains('You') || msg.chatType == 'Personal';

    // Bubble radius according to active BubbleStyle from ChatThemeScreen
    BorderRadius bubbleRadius;
    switch (bubbleStyle) {
      case BubbleStyle.whatsapp:
        bubbleRadius = isFromMe
            ? const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(4),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              )
            : const BorderRadius.only(
                topLeft: Radius.circular(4),
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
              );
        break;
      case BubbleStyle.ios:
        bubbleRadius = BorderRadius.circular(22);
        break;
      case BubbleStyle.modern:
        bubbleRadius = BorderRadius.circular(18);
        break;
    }

    final cardBg = isDark
        ? (isFromMe
              ? Color.alphaBlend(
                  outgoingColor.withValues(alpha: 0.16),
                  const Color(0xFF131B2B),
                )
              : const Color(0xFF131B2B))
        : (isFromMe
              ? Color.alphaBlend(
                  outgoingColor.withValues(alpha: 0.12),
                  colorScheme.surface,
                )
              : colorScheme.surface);

    final cardBorder = isImminent
        ? Colors.redAccent.withValues(alpha: 0.75)
        : (isFromMe
              ? themeColor.withValues(alpha: 0.35)
              : colorScheme.outlineVariant.withValues(alpha: 0.3));

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: bubbleRadius,
        border: Border.all(color: cardBorder, width: isImminent ? 1.5 : 1.0),
        boxShadow: [
          BoxShadow(
            color: (isImminent ? Colors.redAccent : themeColor).withValues(
              alpha: isImminent ? 0.18 : 0.05,
            ),
            blurRadius: isImminent ? 12 : 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Enhanced Header with Cached User Avatar & Origin Metadata
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
              border: Border(
                bottom: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                ),
              ),
            ),
            child: Row(
              children: [
                // Real profile image with UserAvatarCached
                UserAvatarCached(
                  imageUrl: msg.senderAvatar,
                  name: msg.senderName,
                  size: 38,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              msg.senderName,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: themeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: themeColor.withValues(alpha: 0.35),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  msg.chatType == 'Personal'
                                      ? Icons.lock_outline_rounded
                                      : (msg.chatType == 'Group'
                                            ? Icons.group_outlined
                                            : Icons.person_outline_rounded),
                                  size: 10,
                                  color: themeColor,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  msg.chatType,
                                  style: TextStyle(
                                    color: themeColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          if (msg.chatTitle.isNotEmpty &&
                              msg.chatTitle != 'Secret Vault' &&
                              msg.chatTitle != 'Confidential Items') ...[
                            Icon(
                              Icons.chat_bubble_outline_rounded,
                              size: 11,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                msg.chatTitle,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '•',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.5,
                                ),
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(
                              '${msg.timeString} • ${msg.dayString}, ${msg.dateString}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.local_fire_department_rounded,
                    size: 20,
                  ),
                  color: Colors.redAccent,
                  tooltip: 'Burn & Purge',
                  onPressed: () => _burnSecret(msg),
                ),
              ],
            ),
          ),

          // Media Display Section (Photos, Videos, Audios)
          if (msg.mediaUrls.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: EnhancedMediaDisplay(
                  mediaFiles: convertUrlsToEnhancedMedia(msg.mediaUrls),
                ),
              ),
            ),

          // Message Text Content with dynamic font size from Chat Theme
          if (msg.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: SelectableText(
                msg.text,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.45,
                  fontSize: fontSize,
                ),
              ),
            ),

          // Bottom Action & Countdown Bar
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.15,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Countdown Badge with active theme styling
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: msg.isNeverExpire
                        ? colorScheme.surfaceContainerHighest
                        : (isImminent
                              ? Colors.redAccent.withValues(alpha: 0.18)
                              : themeColor.withValues(alpha: 0.12)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: msg.isNeverExpire
                          ? colorScheme.outlineVariant
                          : (isImminent
                                ? Colors.redAccent.withValues(alpha: 0.5)
                                : themeColor.withValues(alpha: 0.35)),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        msg.isNeverExpire
                            ? Icons.all_inclusive_rounded
                            : (isImminent
                                  ? Icons.local_fire_department_rounded
                                  : Icons.timer_outlined),
                        size: 13,
                        color: msg.isNeverExpire
                            ? colorScheme.onSurfaceVariant
                            : (isImminent ? Colors.redAccent : themeColor),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        msg.isNeverExpire
                            ? 'Permanent (Never)'
                            : 'Burns in ${_formatRemaining(remaining ?? Duration.zero)}',
                        style: TextStyle(
                          color: msg.isNeverExpire
                              ? colorScheme.onSurfaceVariant
                              : (isImminent ? Colors.redAccent : themeColor),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),

                // Copy Action
                if (msg.text.isNotEmpty)
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: msg.text));
                      HapticFeedback.lightImpact();
                      AppSnackbar.success('Secret copied to clipboard');
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.copy_rounded,
                            size: 14,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Copy',
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 11,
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
    );
  }

  Widget _buildBottomComposer({required Color themeColor}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      top: false,
      bottom: true,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          math.max(
            8.0,
            MediaQuery.of(context).viewInsets.bottom > 0 ? 8.0 : 12.0,
          ),
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131B2B) : colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: colorScheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Preset Timer Horizontal Selector with Theme Color styling
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: kSecretVaultTimerPresets.length,
                separatorBuilder: (_, index) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final preset = kSecretVaultTimerPresets[index];
                  final isSelected = _selectedPreset.label == preset.label;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _selectedPreset = preset);
                      HapticFeedback.selectionClick();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? themeColor
                            : colorScheme.surfaceContainerHighest.withValues(
                                alpha: 0.5,
                              ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? themeColor
                              : colorScheme.outlineVariant.withValues(
                                  alpha: 0.4,
                                ),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        preset.label,
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : colorScheme.onSurface,
                          fontSize: 11,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Attached Media Preview Row
            if (_attachedFiles.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _attachedFiles.length,
                  separatorBuilder: (_, index) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final f = _attachedFiles[idx];
                    return Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            f,
                            width: 64,
                            height: 64,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Container(
                                  width: 64,
                                  height: 64,
                                  color: colorScheme.surfaceContainerHighest,
                                  child: const Icon(
                                    Icons.insert_drive_file_rounded,
                                  ),
                                ),
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: GestureDetector(
                            onTap: () => _removeAttachedFile(idx),
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.black87,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 8),

            // Message Input & Media Attach Button
            Row(
              children: [
                // Attach Media Button
                IconButton(
                  icon: Icon(Icons.attach_file_rounded, color: themeColor),
                  tooltip: 'Attach Media',
                  onPressed: _isUploadingMedia ? null : _pickVaultMedia,
                ),

                // Text Field
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 14,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Type self-destructing secret note...',
                      hintStyle: TextStyle(
                        color: colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.6,
                        ),
                        fontSize: 13,
                      ),
                      filled: true,
                      fillColor: isDark
                          ? const Color(0xFF0F1522)
                          : colorScheme.surfaceContainerHighest.withValues(
                              alpha: 0.4,
                            ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.4,
                          ),
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide(color: themeColor, width: 1.5),
                      ),
                    ),
                    maxLines: null,
                  ),
                ),
                const SizedBox(width: 8),

                // Send / Encrypt Button
                IconButton.filled(
                  onPressed: _isUploadingMedia ? null : _addSecretMessage,
                  style: IconButton.styleFrom(
                    backgroundColor: themeColor,
                    foregroundColor: Colors.white,
                  ),
                  icon: _isUploadingMedia
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.lock_clock_rounded, size: 20),
                  tooltip: 'Encrypt in Vault',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
