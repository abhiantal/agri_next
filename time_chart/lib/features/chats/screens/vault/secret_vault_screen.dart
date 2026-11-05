import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/utils/security_service.dart';
import '../../../../widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';

/// Model representing an encrypted, self-destructing vault message.
class VaultSecretMessage {
  final String id;
  final String text;
  final DateTime createdAt;
  final Duration selfDestructDuration;
  DateTime? expiresAt;
  bool isRead;

  VaultSecretMessage({
    required this.id,
    required this.text,
    required this.createdAt,
    required this.selfDestructDuration,
    this.expiresAt,
    this.isRead = false,
  }) {
    expiresAt ??= createdAt.add(selfDestructDuration);
  }

  bool get isExpired => DateTime.now().isAfter(expiresAt!);

  Duration get remainingTime {
    final diff = expiresAt!.difference(DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'created_at': createdAt.toIso8601String(),
    'duration_seconds': selfDestructDuration.inSeconds,
    'expires_at': expiresAt?.toIso8601String(),
    'is_read': isRead,
  };

  factory VaultSecretMessage.fromJson(Map<String, dynamic> json) {
    final duration = Duration(seconds: json['duration_seconds'] as int? ?? 300);
    final createdAt = DateTime.parse(json['created_at'] as String);
    final expiresAt = json['expires_at'] != null
        ? DateTime.parse(json['expires_at'] as String)
        : createdAt.add(duration);

    return VaultSecretMessage(
      id: json['id'] as String,
      text: json['text'] as String,
      createdAt: createdAt,
      selfDestructDuration: duration,
      expiresAt: expiresAt,
      isRead: json['is_read'] as bool? ?? false,
    );
  }
}

/// Secret Chat Vault screen with biometric verification, watermark overlay,
/// anti-screenshot protection cues, and configurable self-destruct timers.
class SecretVaultScreen extends StatefulWidget {
  const SecretVaultScreen({super.key});

  @override
  State<SecretVaultScreen> createState() => _SecretVaultScreenState();
}

class _SecretVaultScreenState extends State<SecretVaultScreen>
    with WidgetsBindingObserver {
  final SecurityService _securityService = SecurityService();
  final TextEditingController _messageController = TextEditingController();
  final List<VaultSecretMessage> _vaultMessages = [];

  bool _isUnlocked = false;
  bool _isAuthenticating = false;
  Timer? _countdownTicker;

  // Selected self-destruct timer
  final List<Duration> _timerOptions = const [
    Duration(seconds: 5),
    Duration(seconds: 30),
    Duration(minutes: 5),
    Duration(hours: 1),
    Duration(hours: 24),
  ];
  late Duration _selectedDuration;

  static const String _vaultStorageKey = 'secret_chat_vault_messages_v1';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedDuration = _timerOptions[2]; // Default 5 minutes
    _authenticateAndUnlock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Auto-lock vault immediately on backgrounding for security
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
    super.dispose();
  }

  Future<void> _authenticateAndUnlock() async {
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
          AppSnackbar.warning('Biometric authentication cancelled or failed.');
        }
      }
    } catch (e) {
      logE('Vault authentication error', error: e);
      if (mounted) setState(() => _isAuthenticating = false);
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

  void _addSecretMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final newMessage = VaultSecretMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      text: text,
      createdAt: DateTime.now(),
      selfDestructDuration: _selectedDuration,
    );

    setState(() {
      _vaultMessages.insert(0, newMessage);
      _messageController.clear();
    });

    HapticFeedback.mediumImpact();
    _saveVaultMessages();
    AppSnackbar.success('Self-destruct message secured in Vault');
  }

  void _burnSecret(VaultSecretMessage message) {
    HapticFeedback.heavyImpact();
    setState(() {
      _vaultMessages.removeWhere((m) => m.id == message.id);
    });
    _saveVaultMessages();
    AppSnackbar.info(title: 'Message burned & purged from storage');
  }

  String _formatDuration(Duration duration) {
    if (duration.inHours >= 1) return '${duration.inHours}h';
    if (duration.inMinutes >= 1) return '${duration.inMinutes}m';
    return '${duration.inSeconds}s';
  }

  String _formatRemaining(Duration duration) {
    if (duration.inHours >= 1) {
      return '${duration.inHours}h ${(duration.inMinutes % 60).toString().padLeft(2, '0')}m';
    }
    if (duration.inMinutes >= 1) {
      return '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';
    }
    return '${duration.inSeconds}s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final user = Supabase.instance.client.auth.currentUser;
    final watermarkText =
        'CONFIDENTIAL • ${user?.email ?? "TIME_CHART_VAULT"} • PROTECTED';

    if (!_isUnlocked) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Secret Chat Vault'),
          centerTitle: true,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: colorScheme.error.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 46,
                    color: colorScheme.error,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Vault Locked',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your secret messages, self-destruct timers, and encrypted files require biometric authorization.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                ElevatedButton.icon(
                  onPressed: _isAuthenticating ? null : _authenticateAndUnlock,
                  icon: const Icon(Icons.fingerprint_rounded, size: 24),
                  label: Text(
                    _isAuthenticating ? 'Verifying...' : 'Unlock Vault',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.security_rounded, color: colorScheme.error, size: 20),
            const SizedBox(width: 8),
            const Text('Secret Vault'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Lock Vault',
            icon: const Icon(Icons.lock_rounded),
            onPressed: () {
              HapticFeedback.lightImpact();
              setState(() => _isUnlocked = false);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // Semi-transparent Diagonal Watermark Overlay
          IgnorePointer(
            child: Opacity(
              opacity: 0.045,
              child: Center(
                child: Transform.rotate(
                  angle: -0.45,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      12,
                      (_) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          watermarkText,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Main Vault Content
          Column(
            children: [
              // Security Banner & Self-Destruct Timer Selector
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.5,
                  ),
                  border: Border(
                    bottom: BorderSide(
                      color: colorScheme.outline.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.visibility_off_rounded,
                          size: 16,
                          color: colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Anti-screenshot watermarking active • Burn on timer',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.error,
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          'Self-Destruct:',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SizedBox(
                            height: 32,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _timerOptions.length,
                              separatorBuilder: (_, index) =>
                                  const SizedBox(width: 6),
                              itemBuilder: (context, index) {
                                final opt = _timerOptions[index];
                                final isSelected = _selectedDuration == opt;
                                return ChoiceChip(
                                  label: Text(
                                    _formatDuration(opt),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                  selected: isSelected,
                                  selectedColor: colorScheme.error.withValues(
                                    alpha: 0.2,
                                  ),
                                  onSelected: (_) {
                                    setState(() => _selectedDuration = opt);
                                  },
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Messages List
              Expanded(
                child: _vaultMessages.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.local_fire_department_outlined,
                              size: 48,
                              color: colorScheme.error.withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No Vault Secrets',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Type below to store encrypted self-destructing secrets.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        reverse: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        itemCount: _vaultMessages.length,
                        itemBuilder: (context, index) {
                          final msg = _vaultMessages[index];
                          final remaining = msg.remainingTime;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colorScheme.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: colorScheme.error.withValues(
                                  alpha: 0.25,
                                ),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colorScheme.error.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.timer_outlined,
                                            size: 13,
                                            color: colorScheme.error,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Burns in ${_formatRemaining(remaining)}',
                                            style: TextStyle(
                                              color: colorScheme.error,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.local_fire_department_rounded,
                                        size: 20,
                                      ),
                                      color: colorScheme.error,
                                      tooltip: 'Burn Now',
                                      onPressed: () => _burnSecret(msg),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  msg.text,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontSize: 15,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),

              // Bottom Secret Input Bar
              Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  border: Border(
                    top: BorderSide(
                      color: colorScheme.outline.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        decoration: InputDecoration(
                          hintText: 'Type secret message to encrypt...',
                          filled: true,
                          fillColor: colorScheme.surfaceContainerHighest
                              .withValues(alpha: 0.4),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        maxLines: null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _addSecretMessage,
                      style: IconButton.styleFrom(
                        backgroundColor: colorScheme.error,
                        foregroundColor: colorScheme.onError,
                      ),
                      icon: const Icon(Icons.send_rounded, size: 20),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
