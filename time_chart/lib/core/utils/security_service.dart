import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_auth/local_auth.dart';
import '../../../widgets/logger.dart';
import '../../config/pin_entry_screen.dart';

/// Service to handle security operations like biometric auth or PIN verification.
class SecurityService {
  static final SecurityService _instance = SecurityService._internal();
  factory SecurityService() => _instance;
  SecurityService._internal();

  final LocalAuthentication _localAuth = LocalAuthentication();

  static const String _pinKey = 'user_secure_pin';
  static const String _appLockKey = 'user_app_lock_enabled';
  static const String _diaryLockKey = 'user_diary_lock_enabled';
  static const String _biometricEnabledKey = 'user_biometric_enabled';

  // Module keys
  static const String _bucketLockKey = 'user_bucket_lock_enabled';
  static const String _chatLockKey = 'user_chat_lock_enabled';
  static const String _battleLockKey = 'user_battle_lock_enabled';
  static const String _mentoringLockKey = 'user_mentoring_lock_enabled';

  // Separate PIN storage keys
  static const String _diaryPinKey = 'user_secure_pin_diary';
  static const String _bucketPinKey = 'user_secure_pin_bucket';
  static const String _chatPinKey = 'user_secure_pin_chat';
  static const String _battlePinKey = 'user_secure_pin_battle';
  static const String _mentoringPinKey = 'user_mentoring_pin_key';

  bool _isUnlocked = false;
  final Set<String> _unlockedModules = <String>{};

  /// Checks if the physical device supports biometric / fingerprint authentication.
  Future<bool> canCheckBiometrics() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (e) {
      logE('Error checking biometrics availability: $e');
      return false;
    }
  }

  /// Returns whether user enabled biometric/fingerprint unlock in settings.
  Future<bool> isBiometricEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_biometricEnabledKey) ?? false;
  }

  /// Enables or disables biometric/fingerprint unlock.
  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_biometricEnabledKey, enabled);
  }

  /// Triggers the native fingerprint / biometric prompt.
  Future<bool> authenticateWithBiometrics({
    String reason = 'Scan fingerprint to authenticate',
  }) async {
    try {
      final available = await canCheckBiometrics();
      if (!available) return false;

      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
          useErrorDialogs: true,
        ),
      );
    } on PlatformException catch (e) {
      logW('Biometric authentication failed or cancelled: $e');
      return false;
    } catch (e) {
      logE('Unexpected error in biometric authentication: $e');
      return false;
    }
  }

  /// Temporarily ignore the next AppLifecycleState.resumed event or next app boot.
  /// Useful when launching external intents like native file pickers.
  Future<void> ignoreNextLifecycle() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ignore_next_lifecycle', true);
  }

  /// Checks if the current lifecycle event should be ignored, and resets the flag.
  Future<bool> shouldIgnoreLifecycle() async {
    final prefs = await SharedPreferences.getInstance();
    final shouldIgnore = prefs.getBool('ignore_next_lifecycle') ?? false;
    if (shouldIgnore) {
      await prefs.setBool('ignore_next_lifecycle', false);
      return true;
    }
    return false;
  }

  /// Returns true if a primary/common PIN has been set by the user.
  Future<bool> hasPinSet() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_pinKey) != null;
  }

  /// Returns true if either a common PIN or separate PIN is set for [moduleKey].
  Future<bool> hasPinForModule(String moduleKey) async {
    final prefs = await SharedPreferences.getInstance();
    final sepPin = prefs.getString(_getModulePinKey(moduleKey));
    if (sepPin != null && sepPin.isNotEmpty) return true;
    return prefs.getString(_pinKey) != null;
  }

  /// Returns true if a separate PIN is explicitly configured for [moduleKey].
  Future<bool> hasSeparatePinForModule(String moduleKey) async {
    final prefs = await SharedPreferences.getInstance();
    final sepPin = prefs.getString(_getModulePinKey(moduleKey));
    return sepPin != null && sepPin.isNotEmpty;
  }

  String _getModulePinKey(String moduleKey) {
    switch (moduleKey.toLowerCase()) {
      case 'diary':
        return _diaryPinKey;
      case 'bucket':
        return _bucketPinKey;
      case 'chat':
      case 'chats':
        return _chatPinKey;
      case 'battle':
      case 'competition':
        return _battlePinKey;
      case 'mentoring':
        return _mentoringPinKey;
      case 'secret_vault':
      case 'vault':
        return 'user_secure_pin_secret_vault';
      default:
        return 'user_secure_pin_$moduleKey';
    }
  }

  String _getModuleLockPrefKey(String moduleKey) {
    switch (moduleKey.toLowerCase()) {
      case 'diary':
        return _diaryLockKey;
      case 'bucket':
        return _bucketLockKey;
      case 'chat':
      case 'chats':
        return _chatLockKey;
      case 'battle':
      case 'competition':
        return _battleLockKey;
      case 'mentoring':
        return _mentoringLockKey;
      case 'secret_vault':
      case 'vault':
        return 'user_secret_vault_lock_enabled';
      default:
        return 'user_${moduleKey}_lock_enabled';
    }
  }

  Future<bool> isAppLockEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_appLockKey) ?? false;
  }

  Future<void> setAppLockEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_appLockKey, enabled);
  }

  Future<bool> isDiaryLockEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_diaryLockKey) ?? false;
  }

  Future<void> setDiaryLockEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_diaryLockKey, enabled);
  }

  Future<bool> isModuleLockEnabled(String moduleKey) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_getModuleLockPrefKey(moduleKey)) ?? false;
  }

  Future<void> setModuleLockEnabled(String moduleKey, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_getModuleLockPrefKey(moduleKey), enabled);
  }

  static const String _hashPrefix = 'sha256\$';
  static final Random _secureRandom = Random.secure();

  String _hashPin(String pin) {
    final saltBytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    final saltHex = saltBytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final digest = sha256.convert(utf8.encode('$saltHex:$pin')).toString();
    return '$_hashPrefix$saltHex\$$digest';
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  bool _verifyStoredPin(String rawPin, String stored) {
    if (stored.startsWith(_hashPrefix)) {
      final parts = stored.split('\$');
      if (parts.length != 3) return false;
      final saltHex = parts[1];
      final expectedHex = parts[2];
      final actualHex = sha256
          .convert(utf8.encode('$saltHex:$rawPin'))
          .toString();
      return _constantTimeEquals(actualHex, expectedHex);
    }
    // Legacy base64 migration path
    final encodedInput = base64Encode(utf8.encode(rawPin));
    return _constantTimeEquals(encodedInput, stored);
  }

  /// Sets a new primary / common PIN (stored as salted SHA-256).
  Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinKey, _hashPin(pin));
    logI('🔐 SecurityService: Master/Common PIN has been set');
  }

  /// Sets a separate PIN specifically for [moduleKey] (stored as salted SHA-256).
  Future<void> setModulePin(String moduleKey, String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_getModulePinKey(moduleKey), _hashPin(pin));
    logI('🔐 SecurityService: Separate PIN has been set for $moduleKey');
  }

  /// Removes the separate PIN for [moduleKey] so it falls back to the common PIN.
  Future<void> removeModulePin(String moduleKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_getModulePinKey(moduleKey));
    logI(
      '🔓 SecurityService: Separate PIN removed for $moduleKey (now using Common PIN)',
    );
  }

  /// Clears all PINs and disables all locks.
  Future<void> clearPin() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().toList()) {
      if (key == _pinKey ||
          key.startsWith('${_pinKey}_') ||
          key == _mentoringPinKey) {
        await prefs.remove(key);
      } else if (key.startsWith('user_') && key.endsWith('_lock_enabled')) {
        await prefs.setBool(key, false);
      }
    }

    _isUnlocked = false;
    _unlockedModules.clear();
    logI('🔓 SecurityService: All PINs and locks have been cleared');
  }

  /// Temporarily unlocks the entire session so global app lock passes.
  void unlockSession() {
    _isUnlocked = true;
  }

  /// Relocks the session.
  void lockSession() {
    _isUnlocked = false;
    _unlockedModules.clear();
  }

  /// Checks if [moduleKey] has already been unlocked in this session.
  bool isModuleUnlocked(String moduleKey) {
    return _unlockedModules.contains(moduleKey.toLowerCase());
  }

  /// Marks [moduleKey] as unlocked for this session.
  void unlockModule(String moduleKey) {
    _unlockedModules.add(moduleKey.toLowerCase());
  }

  /// Relocks a specific module.
  void lockModule(String moduleKey) {
    _unlockedModules.remove(moduleKey.toLowerCase());
  }

  /// Verifies user identity using the set PIN (master PIN or module-specific PIN).
  Future<bool> verifyIdentity({
    String title = 'Authentication Required',
    String message = 'Please enter your PIN to continue.',
    bool forcePrompt = false,
    String? moduleKey,
    required BuildContext context,
  }) async {
    if (moduleKey != null && !forcePrompt && isModuleUnlocked(moduleKey)) {
      return true;
    }

    if (moduleKey == null && !forcePrompt && _isUnlocked) {
      return true;
    }

    final hasPin = moduleKey != null
        ? await hasPinForModule(moduleKey)
        : await hasPinSet();

    if (!hasPin) {
      logI('🔓 SecurityService: No PIN set, allowing access.');
      return true;
    }

    logI('🔐 Initiating PIN verification: $title (module: $moduleKey)');

    if (!context.mounted) return false;

    final result = await Navigator.push<bool>(
      context,
      PageRouteBuilder(
        opaque: false,
        pageBuilder: (context, _, _) => PinEntryScreen(
          title: title,
          message: message,
          isSettingPin: false,
          moduleKey: moduleKey,
        ),
      ),
    );

    if (result == true) {
      if (moduleKey != null) {
        unlockModule(moduleKey);
      } else {
        _isUnlocked = true;
      }
      logI('✅ Identity verified successfully');
      return true;
    } else {
      logW('❌ Identity verification failed or cancelled');
      return false;
    }
  }

  /// Validates a given raw PIN against the stored PIN.
  /// If [moduleKey] is given, first checks if a separate PIN is set for that module.
  /// If no separate PIN is set, validates against the master common PIN.
  /// Transparently upgrades legacy base64-encoded PINs to salted SHA-256 on success.
  Future<bool> validatePinRaw(String rawPin, {String? moduleKey}) async {
    final prefs = await SharedPreferences.getInstance();

    if (moduleKey != null) {
      final modKey = _getModulePinKey(moduleKey);
      final sepPin = prefs.getString(modKey);
      if (sepPin != null && sepPin.isNotEmpty) {
        final matched = _verifyStoredPin(rawPin, sepPin);
        if (matched && !sepPin.startsWith(_hashPrefix)) {
          await prefs.setString(modKey, _hashPin(rawPin));
        }
        return matched;
      }
    }

    final storedPin = prefs.getString(_pinKey);
    if (storedPin == null || storedPin.isEmpty) return false;

    final matched = _verifyStoredPin(rawPin, storedPin);
    if (matched && !storedPin.startsWith(_hashPrefix)) {
      await prefs.setString(_pinKey, _hashPin(rawPin));
    }
    return matched;
  }

  /// Authenticates using biometrics first if available and desired,
  /// with an integrated 6-digit PIN/password option for 100% security and reliability.
  Future<bool> authenticateWithBiometricsOrPin({
    required BuildContext context,
    String title = 'Unlock Secret Vault',
    String message = 'Enter your 6-digit PIN to unlock.',
    String moduleKey = 'secret_vault',
    int pinLength = 6,
    bool tryBiometricsFirst = true,
  }) async {
    if (tryBiometricsFirst) {
      final canBio = await canCheckBiometrics();
      if (canBio) {
        final bioSuccess = await authenticateWithBiometrics(
          reason: 'Scan fingerprint to unlock $title',
        );
        if (bioSuccess) {
          unlockModule(moduleKey);
          return true;
        }
      }
    }

    if (!context.mounted) return false;

    // Check if separate or common PIN is already set
    final hasPin = await hasPinForModule(moduleKey);

    if (!context.mounted) return false;

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (ctx) => PinEntryScreen(
          title: hasPin ? title : 'Set 6-Digit PIN',
          message: hasPin
              ? message
              : 'Choose a master 6-digit security PIN for $title.',
          isSettingPin: !hasPin,
          moduleKey: moduleKey,
          pinLength: pinLength,
        ),
      ),
    );

    if (result == true) {
      unlockModule(moduleKey);
      return true;
    }
    return false;
  }
}
