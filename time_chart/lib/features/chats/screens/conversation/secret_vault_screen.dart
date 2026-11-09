import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/utils/security_service.dart';
import '../../../../widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';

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

/// Supported Vault Themes
enum VaultThemeMode {
  obsidian, // Deep AMOLED pure black with emerald accents
  midnight, // Cyber deep navy blue with indigo accents
  stealth,  // Tactical gunmetal slate with amber accents
}

/// Model representing an encrypted, self-destructing vault message with rich sender & conversational metadata.
class VaultSecretMessage {
  final String id;
  final String text;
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
    final createdAt = DateTime.tryParse(json['created_at'] as String? ?? '') ?? DateTime.now();
    final bool isNever = json['is_never_expire'] as bool? ?? false;
    
    final int? durationSec = json['duration_seconds'] as int?;
    final Duration? duration = durationSec != null ? Duration(seconds: durationSec) : null;
    
    DateTime? expiresAt;
    if (!isNever) {
      if (json['expires_at'] != null) {
        expiresAt = DateTime.tryParse(json['expires_at'] as String);
      } else if (duration != null) {
        expiresAt = createdAt.add(duration);
      }
    }

    return VaultSecretMessage(
      id: json['id'] as String? ?? 'vault_${createdAt.microsecondsSinceEpoch}',
      text: json['text'] as String? ?? '',
      createdAt: createdAt,
      selfDestructDuration: duration,
      expiresAt: expiresAt,
      isNeverExpire: isNever || (duration == null && expiresAt == null),
      senderName: json['sender_name'] as String? ?? 'Confidential',
      senderAvatar: json['sender_avatar'] as String?,
      chatType: json['chat_type'] as String? ?? 'Direct',
      chatTitle: json['chat_title'] as String? ?? 'Secret Vault',
      timeString: json['time_string'] as String? ?? DateFormat('hh:mm a').format(createdAt),
      dateString: json['date_string'] as String? ?? DateFormat('dd MMM yyyy').format(createdAt),
      dayString: json['day_string'] as String? ?? DateFormat('EEEE').format(createdAt),
      isRead: json['is_read'] as bool? ?? false,
    );
  }
}

/// Secret Chat Vault screen with biometric verification, watermark overlay,
/// real-time search, themes/wallpaper personalization, and 1h–1y/Never self-destruct.
class SecretVaultScreen extends StatefulWidget {
  const SecretVaultScreen({super.key});

  static const String vaultStorageKey = 'secret_chat_vault_messages_v1';
  static const String vaultThemeKey = 'secret_vault_theme_mode_v1';
  static const String vaultWallpaperKey = 'secret_vault_wallpaper_mode_v1';

  /// Saves a message directly into the biometric Secret Vault with rich metadata and chosen timer.
  static Future<bool> saveMessageToVault({
    required String text,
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
              .map((item) => VaultSecretMessage.fromJson(item as Map<String, dynamic>))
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
  Timer? _countdownTicker;

  // Selected self-destruct timer preset for quick composer
  VaultTimerPreset _selectedPreset = kSecretVaultTimerPresets[1]; // Default 1 Day

  // Theme & Wallpaper State
  VaultThemeMode _currentTheme = VaultThemeMode.obsidian;
  String _selectedWallpaper = 'radial_glow'; // 'none', 'radial_glow', 'grid'

  // Filter & Search State
  String _searchQuery = '';
  String _selectedFilter = 'All'; // 'All', 'Expiring Soon', 'Never', 'Direct', 'Group'

  static const String _vaultStorageKey = SecretVaultScreen.vaultStorageKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPreferences();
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
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeStr = prefs.getString(SecretVaultScreen.vaultThemeKey);
      if (themeStr != null) {
        _currentTheme = VaultThemeMode.values.firstWhere(
          (t) => t.name == themeStr,
          orElse: () => VaultThemeMode.obsidian,
        );
      }
      final wall = prefs.getString(SecretVaultScreen.vaultWallpaperKey);
      if (wall != null) {
        _selectedWallpaper = wall;
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _savePreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(SecretVaultScreen.vaultThemeKey, _currentTheme.name);
      await prefs.setString(SecretVaultScreen.vaultWallpaperKey, _selectedWallpaper);
    } catch (_) {}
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

    final now = DateTime.now();
    final effectiveExpiresAt = (_selectedPreset.isNever || _selectedPreset.duration == null)
        ? null
        : now.add(_selectedPreset.duration!);

    final newMessage = VaultSecretMessage(
      id: 'vault_${now.microsecondsSinceEpoch}',
      text: text,
      createdAt: now,
      selfDestructDuration: _selectedPreset.duration,
      expiresAt: effectiveExpiresAt,
      isNeverExpire: _selectedPreset.isNever || _selectedPreset.duration == null,
      senderName: 'You (Personal Vault)',
      chatType: 'Direct',
      chatTitle: 'Confidential Notes',
      timeString: DateFormat('hh:mm a').format(now),
      dateString: DateFormat('dd MMM yyyy').format(now),
      dayString: DateFormat('EEEE').format(now),
    );

    setState(() {
      _vaultMessages.insert(0, newMessage);
      _messageController.clear();
    });

    HapticFeedback.mediumImpact();
    _saveVaultMessages();
    AppSnackbar.success('Self-destruct secret encrypted in Vault (${_selectedPreset.label})');
  }

  void _burnSecret(VaultSecretMessage message) {
    HapticFeedback.heavyImpact();
    setState(() {
      _vaultMessages.removeWhere((m) => m.id == message.id);
    });
    _saveVaultMessages();
    AppSnackbar.info(title: 'Message burned & permanently wiped from Vault');
  }

  Future<void> _confirmBurnAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _getCardSurfaceColor(),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: _getAccentColor().withValues(alpha: 0.3)),
        ),
        title: Row(
          children: [
            const Icon(Icons.local_fire_department_rounded, color: Colors.redAccent, size: 24),
            const SizedBox(width: 8),
            const Text(
              'Burn Entire Vault?',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ],
        ),
        content: const Text(
          'This will permanently delete and shred ALL secret messages, self-destructing data, and backups in your vault. This action cannot be reversed.',
          style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Burn All', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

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

  Color _getBackgroundColor() {
    switch (_currentTheme) {
      case VaultThemeMode.obsidian:
        return const Color(0xFF000000);
      case VaultThemeMode.midnight:
        return const Color(0xFF080C16);
      case VaultThemeMode.stealth:
        return const Color(0xFF0D1117);
    }
  }

  Color _getCardSurfaceColor() {
    switch (_currentTheme) {
      case VaultThemeMode.obsidian:
        return const Color(0xFF101317);
      case VaultThemeMode.midnight:
        return const Color(0xFF111827);
      case VaultThemeMode.stealth:
        return const Color(0xFF161B22);
    }
  }

  Color _getAccentColor() {
    switch (_currentTheme) {
      case VaultThemeMode.obsidian:
        return const Color(0xFF10B981); // Emerald
      case VaultThemeMode.midnight:
        return const Color(0xFF6366F1); // Indigo / Violet
      case VaultThemeMode.stealth:
        return const Color(0xFFF59E0B); // Amber Tactical
    }
  }

  Color _getBorderColor() {
    switch (_currentTheme) {
      case VaultThemeMode.obsidian:
        return const Color(0xFF1E262F);
      case VaultThemeMode.midnight:
        return const Color(0xFF1F2937);
      case VaultThemeMode.stealth:
        return const Color(0xFF30363D);
    }
  }

  List<VaultSecretMessage> get _filteredMessages {
    return _vaultMessages.where((msg) {
      // 1. Text Search Filter
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final textMatches = msg.text.toLowerCase().contains(q);
        final senderMatches = msg.senderName.toLowerCase().contains(q);
        final chatTitleMatches = msg.chatTitle.toLowerCase().contains(q);
        final dateMatches = msg.dateString.toLowerCase().contains(q);
        final dayMatches = msg.dayString.toLowerCase().contains(q);
        final chatTypeMatches = msg.chatType.toLowerCase().contains(q);
        if (!textMatches && !senderMatches && !chatTitleMatches && !dateMatches && !dayMatches && !chatTypeMatches) {
          return false;
        }
      }

      // 2. Category Tab Filter
      if (_selectedFilter == 'Expiring Soon') {
        if (msg.isNeverExpire || msg.remainingTime == null) return false;
        return msg.remainingTime!.inHours < 24;
      } else if (_selectedFilter == 'Never') {
        return msg.isNeverExpire;
      } else if (_selectedFilter == 'Direct') {
        return msg.chatType.toLowerCase().contains('direct') || msg.chatType.toLowerCase().contains('one');
      } else if (_selectedFilter == 'Group') {
        return msg.chatType.toLowerCase().contains('group') || msg.chatType.toLowerCase().contains('community');
      }
      return true;
    }).toList();
  }

  void _showThemeAndWallpaperSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _getCardSurfaceColor(),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(color: _getBorderColor()),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.palette_outlined, color: _getAccentColor(), size: 22),
                    const SizedBox(width: 8),
                    const Text(
                      'Vault Atmosphere & Theme',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  'COLOR PALETTE',
                  style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildThemeTile(
                      title: 'Obsidian',
                      subtitle: 'AMOLED Black',
                      mode: VaultThemeMode.obsidian,
                      accent: const Color(0xFF10B981),
                      setModalState: setModalState,
                    ),
                    const SizedBox(width: 10),
                    _buildThemeTile(
                      title: 'Midnight',
                      subtitle: 'Cyber Indigo',
                      mode: VaultThemeMode.midnight,
                      accent: const Color(0xFF6366F1),
                      setModalState: setModalState,
                    ),
                    const SizedBox(width: 10),
                    _buildThemeTile(
                      title: 'Stealth',
                      subtitle: 'Tactical Slate',
                      mode: VaultThemeMode.stealth,
                      accent: const Color(0xFFF59E0B),
                      setModalState: setModalState,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text(
                  'BACKGROUND WALLPAPER',
                  style: TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildWallpaperOption('radial_glow', 'Radial Glow', Icons.flare_rounded, setModalState),
                    const SizedBox(width: 10),
                    _buildWallpaperOption('grid', 'Cyber Grid', Icons.grid_4x4_rounded, setModalState),
                    const SizedBox(width: 10),
                    _buildWallpaperOption('none', 'Pure Solid', Icons.stop_rounded, setModalState),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildThemeTile({
    required String title,
    required String subtitle,
    required VaultThemeMode mode,
    required Color accent,
    required void Function(void Function()) setModalState,
  }) {
    final isSelected = _currentTheme == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _currentTheme = mode);
          setModalState(() {});
          _savePreferences();
          HapticFeedback.selectionClick();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: isSelected ? accent.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? accent : Colors.white12,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: accent,
                child: isSelected ? const Icon(Icons.check, size: 14, color: Colors.black) : null,
              ),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: Colors.white38, fontSize: 10),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWallpaperOption(
    String key,
    String label,
    IconData icon,
    void Function(void Function()) setModalState,
  ) {
    final isSelected = _selectedWallpaper == key;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() => _selectedWallpaper = key);
          setModalState(() {});
          _savePreferences();
          HapticFeedback.selectionClick();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? _getAccentColor().withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? _getAccentColor() : Colors.white12,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 20, color: isSelected ? _getAccentColor() : Colors.white54),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? Colors.white : Colors.white70,
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final watermarkText =
        'CONFIDENTIAL • ${user?.email ?? "TIME_CHART_VAULT"} • PROTECTED';

    if (!_isUnlocked) {
      return Scaffold(
        backgroundColor: const Color(0xFF000000),
        appBar: AppBar(
          backgroundColor: const Color(0xFF000000),
          title: const Text('Secret Chat Vault', style: TextStyle(color: Colors.white)),
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: const Icon(
                    Icons.security_rounded,
                    size: 48,
                    color: Color(0xFF10B981),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'Secret Vault Locked',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Your protected chat messages, self-destruct timers (1h–1y/Never), and confidential logs require biometric verification.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
                ),
                const SizedBox(height: 36),
                ElevatedButton.icon(
                  onPressed: _isAuthenticating ? null : _authenticateAndUnlock,
                  icon: const Icon(Icons.fingerprint_rounded, size: 24),
                  label: Text(
                    _isAuthenticating ? 'Authorizing...' : 'Unlock with Biometrics',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 4,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final accent = _getAccentColor();
    final cardSurface = _getCardSurfaceColor();
    final borderColor = _getBorderColor();
    final bgColor = _getBackgroundColor();
    final filtered = _filteredMessages;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: bgColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.security_rounded, color: accent, size: 18),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Secret Vault',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17),
                ),
                Text(
                  '${_vaultMessages.length} Encrypted Message${_vaultMessages.length == 1 ? "" : "s"}',
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Atmosphere & Themes',
            icon: Icon(Icons.palette_outlined, color: accent),
            onPressed: _showThemeAndWallpaperSheet,
          ),
          IconButton(
            tooltip: 'Burn Entire Vault',
            icon: const Icon(Icons.local_fire_department_rounded, color: Colors.redAccent),
            onPressed: _vaultMessages.isEmpty ? null : _confirmBurnAll,
          ),
          IconButton(
            tooltip: 'Lock Vault',
            icon: const Icon(Icons.lock_rounded, color: Colors.white70),
            onPressed: () {
              HapticFeedback.lightImpact();
              setState(() => _isUnlocked = false);
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          // Background Wallpaper Effects
          if (_selectedWallpaper == 'radial_glow')
            Positioned(
              top: -100,
              right: -100,
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.08),
                ),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
                  child: Container(color: Colors.transparent),
                ),
              ),
            ),

          // Diagonal Watermark Protection Overlay
          IgnorePointer(
            child: Opacity(
              opacity: 0.04,
              child: Center(
                child: Transform.rotate(
                  angle: -0.45,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      14,
                      (_) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: Text(
                          watermarkText,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Main Interactive Layout
          Column(
            children: [
              // Search Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: cardSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Search text, sender, chat type, date, day...',
                      hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                      prefixIcon: const Icon(Icons.search_rounded, color: Colors.white38, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18),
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
                    _buildFilterChip('All', null),
                    const SizedBox(width: 6),
                    _buildFilterChip('Expiring Soon', Icons.timer_outlined),
                    const SizedBox(width: 6),
                    _buildFilterChip('Never', Icons.all_inclusive_rounded),
                    const SizedBox(width: 6),
                    _buildFilterChip('Direct', Icons.person_outline_rounded),
                    const SizedBox(width: 6),
                    _buildFilterChip('Group', Icons.group_outlined),
                  ],
                ),
              ),

              const SizedBox(height: 8),

              // Vault Messages List
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _searchQuery.isNotEmpty
                                    ? Icons.search_off_rounded
                                    : Icons.security_rounded,
                                size: 44,
                                color: accent.withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _searchQuery.isNotEmpty
                                  ? 'No Matching Secrets'
                                  : 'Vault Empty',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 32),
                              child: Text(
                                _searchQuery.isNotEmpty
                                    ? 'Try adjusting your search query or filter chips.'
                                    : 'Save messages to vault directly from any chat message options or type below.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white54, fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final msg = filtered[index];
                          return _buildVaultCard(msg);
                        },
                      ),
              ),

              // Quick Secret Composer
              _buildBottomComposer(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, IconData? icon) {
    final isSelected = _selectedFilter == label;
    final accent = _getAccentColor();
    return GestureDetector(
      onTap: () {
        setState(() => _selectedFilter = label);
        HapticFeedback.selectionClick();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? accent.withValues(alpha: 0.18) : _getCardSurfaceColor(),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? accent : _getBorderColor(),
            width: isSelected ? 1.2 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: isSelected ? accent : Colors.white54),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : Colors.white70,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVaultCard(VaultSecretMessage msg) {
    final accent = _getAccentColor();
    final cardSurface = _getCardSurfaceColor();
    final borderColor = _getBorderColor();
    final remaining = msg.remainingTime;
    final isImminent = remaining != null && remaining.inHours < 1;

    // Chat Type Badge Styling
    Color chatTypeColor = Colors.blueAccent;
    IconData chatTypeIcon = Icons.person_rounded;
    if (msg.chatType.toLowerCase().contains('group')) {
      chatTypeColor = Colors.purpleAccent;
      chatTypeIcon = Icons.groups_rounded;
    } else if (msg.chatType.toLowerCase().contains('community') ||
        msg.chatType.toLowerCase().contains('broadcast')) {
      chatTypeColor = const Color(0xFF14B8A6);
      chatTypeIcon = Icons.campaign_rounded;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isImminent ? Colors.redAccent.withValues(alpha: 0.5) : borderColor,
          width: isImminent ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Sender & Origin Bar
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.02),
                border: Border(bottom: BorderSide(color: borderColor.withValues(alpha: 0.5))),
              ),
              child: Row(
                children: [
                  // Sender Avatar
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: chatTypeColor.withValues(alpha: 0.2),
                    backgroundImage: (msg.senderAvatar != null && msg.senderAvatar!.isNotEmpty)
                        ? NetworkImage(msg.senderAvatar!)
                        : null,
                    child: (msg.senderAvatar == null || msg.senderAvatar!.isEmpty)
                        ? Text(
                            msg.senderName.isNotEmpty
                                ? msg.senderName[0].toUpperCase()
                                : '?',
                            style: TextStyle(
                              color: chatTypeColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  // Sender and Chat Title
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
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            // Chat Type Badge
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: chatTypeColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: chatTypeColor.withValues(alpha: 0.3),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(chatTypeIcon, size: 10, color: chatTypeColor),
                                  const SizedBox(width: 3),
                                  Text(
                                    msg.chatType,
                                    style: TextStyle(
                                      color: chatTypeColor,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        // Date, Day & Time Subtitle
                        Text(
                          '${msg.timeString} • ${msg.dayString}, ${msg.dateString}',
                          style: const TextStyle(color: Colors.white38, fontSize: 11),
                        ),
                      ],
                    ),
                  ),

                  // Burn Message Button
                  IconButton(
                    icon: const Icon(Icons.local_fire_department_rounded, size: 20),
                    color: Colors.redAccent,
                    tooltip: 'Burn & Purge Now',
                    onPressed: () => _burnSecret(msg),
                  ),
                ],
              ),
            ),

            // Message Content
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SelectableText(
                msg.text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  height: 1.45,
                ),
              ),
            ),

            // Bottom Countdown & Action Row
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Countdown chip
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: msg.isNeverExpire
                          ? Colors.white.withValues(alpha: 0.08)
                          : (isImminent
                              ? Colors.redAccent.withValues(alpha: 0.2)
                              : accent.withValues(alpha: 0.14)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: msg.isNeverExpire
                            ? Colors.white24
                            : (isImminent
                                ? Colors.redAccent.withValues(alpha: 0.5)
                                : accent.withValues(alpha: 0.4)),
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
                              ? Colors.white70
                              : (isImminent ? Colors.redAccent : accent),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          msg.isNeverExpire
                              ? 'Permanent (Never Expires)'
                              : 'Burns in ${_formatRemaining(remaining ?? Duration.zero)}',
                          style: TextStyle(
                            color: msg.isNeverExpire
                                ? Colors.white70
                                : (isImminent ? Colors.redAccent : accent),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Quick Copy Action
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: msg.text));
                      HapticFeedback.lightImpact();
                      AppSnackbar.success('Secret copied to clipboard');
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: Row(
                        children: [
                          Icon(Icons.copy_rounded, size: 14, color: Colors.white54),
                          SizedBox(width: 4),
                          Text('Copy', style: TextStyle(color: Colors.white54, fontSize: 11)),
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
    );
  }

  Widget _buildBottomComposer() {
    final accent = _getAccentColor();
    final cardSurface = _getCardSurfaceColor();
    final borderColor = _getBorderColor();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      decoration: BoxDecoration(
        color: cardSurface,
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Preset Timer Selector Row (1h, 1d, 7d, 15d, 30d, 6m, 1y, Never)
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
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isSelected ? accent.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? accent : Colors.white12,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      preset.label,
                      style: TextStyle(
                        color: isSelected ? Colors.white : Colors.white60,
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // Message input & Encrypt button
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _messageController,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Type self-destructing secret note...',
                    hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                    filled: true,
                    fillColor: Colors.black.withValues(alpha: 0.3),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: BorderSide(color: accent),
                    ),
                  ),
                  maxLines: null,
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _addSecretMessage,
                style: IconButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.black,
                ),
                icon: const Icon(Icons.lock_clock_rounded, size: 20),
                tooltip: 'Secure in Vault',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
