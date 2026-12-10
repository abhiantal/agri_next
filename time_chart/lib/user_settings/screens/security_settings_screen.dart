// lib/user_settings/screens/security_settings_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../../core/utils/security_service.dart';
import '../../config/pin_entry_screen.dart';
import '../../widgets/app_snackbar.dart';

class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  bool _hasCommonPin = false;
  bool _canCheckBiometrics = false;
  bool _isBiometricEnabled = false;
  bool _isVaultLockEnabled = true;
  final Map<String, bool> _hasModulePin = {
    'diary': false,
    'bucket': false,
    'chat': false,
    'battle': false,
    'mentoring': false,
    'secret_vault': false,
  };

  @override
  void initState() {
    super.initState();
    _refreshPinStatus();
  }

  Future<void> _refreshPinStatus() async {
    final hasCommon = await SecurityService().hasPinSet();
    final canBio = await SecurityService().canCheckBiometrics();
    final isBio = await SecurityService().isBiometricEnabled();
    final isVaultLocked = await SecurityService().isModuleLockEnabled(
      'secret_vault',
    );
    final Map<String, bool> modulePins = {};
    for (final key in _hasModulePin.keys) {
      modulePins[key] = await SecurityService().hasSeparatePinForModule(key);
    }

    if (mounted) {
      setState(() {
        _hasCommonPin = hasCommon;
        _canCheckBiometrics = canBio;
        _isBiometricEnabled = isBio;
        _isVaultLockEnabled = isVaultLocked;
        _hasModulePin.addAll(modulePins);
      });
    }
  }

  Future<bool> _ensureCommonPinSet() async {
    if (_hasCommonPin) return true;

    final setSuccess = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => const PinEntryScreen(
          title: 'Set Common Security PIN',
          message: 'Choose a 4-digit PIN for app & locked modules.',
          isSettingPin: true,
        ),
      ),
    );

    if (setSuccess == true) {
      await _refreshPinStatus();
      return true;
    }
    return false;
  }

  Future<void> _changeCommonPin() async {
    final success = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => const PinEntryScreen(
          title: 'Set Common 4-Digit PIN',
          message: 'Choose a master 4-digit PIN for your app.',
          isSettingPin: true,
        ),
      ),
    );

    if (success == true) {
      await _refreshPinStatus();
      if (mounted) {
        AppSnackbar.success('Common Security PIN successfully updated.');
      }
    }
  }

  Future<void> _setSeparatePinForModule(
    String moduleKey,
    String moduleName,
  ) async {
    final success = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PinEntryScreen(
          title: 'Set $moduleName PIN',
          message: moduleKey == 'secret_vault'
              ? 'Enter a separate 6-digit PIN exclusively for $moduleName.'
              : 'Enter a separate 4-digit PIN exclusively for $moduleName.',
          isSettingPin: true,
          moduleKey: moduleKey,
          pinLength: moduleKey == 'secret_vault' ? 6 : 4,
        ),
      ),
    );

    if (success == true) {
      await _refreshPinStatus();
      if (mounted) {
        AppSnackbar.success('Separate PIN set for $moduleName.');
      }
    }
  }

  Future<void> _removeSeparatePinForModule(
    String moduleKey,
    String moduleName,
  ) async {
    final verified = await SecurityService().verifyIdentity(
      context: context,
      title: 'Remove $moduleName PIN',
      message: 'Enter current PIN to switch back to Common PIN.',
      forcePrompt: true,
      moduleKey: moduleKey,
    );

    if (verified) {
      await SecurityService().removeModulePin(moduleKey);
      await _refreshPinStatus();
      if (mounted) {
        AppSnackbar.info(
          title: 'Separate PIN Removed',
          message: '$moduleName will now use the Common PIN.',
        );
      }
    }
  }

  Future<void> _removeAllPins(SettingsProvider provider) async {
    final verified = await SecurityService().verifyIdentity(
      context: context,
      title: 'Remove Master PIN',
      message: 'Enter your common PIN to remove all security locks.',
      forcePrompt: true,
    );

    if (verified) {
      await SecurityService().clearPin();
      await _refreshPinStatus();

      // Automatically disable all locks in provider
      final security = provider.security;
      final updatedRequireAuth = security.requireAuthFor.copyWith(
        diary: false,
        bucket: false,
        chat: false,
        battle: false,
        mentoring: false,
      );
      final updated = security.copyWith(
        appLockEnabled: false,
        requireAuthFor: updatedRequireAuth,
      );
      await provider.updateSecurity(updated);

      if (mounted) {
        AppSnackbar.info(
          title: 'All PINs Removed',
          message: 'Security PINs and all module locks have been disabled.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SettingsProvider>();
    final security = provider.security;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Security & Privacy'),
          centerTitle: true,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // 1. PIN STATUS CARD
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _hasCommonPin
                    ? colorScheme.primaryContainer.withValues(alpha: 0.3)
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.3,
                      ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _hasCommonPin
                      ? colorScheme.primary
                      : colorScheme.outlineVariant,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _hasCommonPin
                          ? Colors.green.withValues(alpha: 0.2)
                          : Colors.orange.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _hasCommonPin ? Icons.verified_user : Icons.gpp_maybe,
                      color: _hasCommonPin ? Colors.green : Colors.orange,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _hasCommonPin
                              ? 'Common Master PIN Active'
                              : 'No Master PIN Set',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _hasCommonPin
                              ? 'Protects app and default module locks. You can also assign separate PINs below.'
                              : 'Set a 4-digit PIN to enable App, Diary, Bucket, Chats & Arena locks.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // 2. COMMON PIN MANAGEMENT
            const Text(
              'Master / Common PIN',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.password),
                    title: Text(
                      _hasCommonPin
                          ? 'Change Common 4-Digit PIN'
                          : 'Set Common 4-Digit PIN',
                    ),
                    subtitle: Text(
                      _hasCommonPin
                          ? 'Used across app lock and all modules set to Common PIN'
                          : 'Create a common master PIN for lock features',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _changeCommonPin,
                  ),
                  if (_hasCommonPin) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.lock_open, color: Colors.red),
                      title: const Text(
                        'Clear All PINs & Disable Locks',
                        style: TextStyle(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: const Text(
                        'Disables App Lock and all module locks',
                      ),
                      onTap: () => _removeAllPins(provider),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 3. GLOBAL APP LOCK
            const Text(
              'App-Level Security',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  SwitchListTile(
                    title: const Text('App Lock'),
                    subtitle: const Text(
                      'Require Common PIN when opening Time Chart',
                    ),
                    secondary: const Icon(Icons.phonelink_lock),
                    value: security.appLockEnabled && _hasCommonPin,
                    onChanged: (val) async {
                      if (val) {
                        final hasPinNow = await _ensureCommonPinSet();
                        if (!hasPinNow) return;
                      }
                      await SecurityService().setAppLockEnabled(val);
                      final updated = security.copyWith(appLockEnabled: val);
                      await provider.updateSecurity(updated);
                    },
                  ),
                  if (_canCheckBiometrics && _hasCommonPin) ...[
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text('Fingerprint / Biometric Unlock'),
                      subtitle: const Text(
                        'Unlock app and locked modules with your fingerprint',
                      ),
                      secondary: const Icon(Icons.fingerprint_rounded),
                      value: _isBiometricEnabled,
                      onChanged: (val) async {
                        if (val) {
                          final authenticated = await SecurityService()
                              .authenticateWithBiometrics(
                                reason:
                                    'Scan fingerprint to verify biometric setup',
                              );
                          if (!authenticated) {
                            if (mounted) {
                              AppSnackbar.error(
                                'Fingerprint verification failed',
                              );
                            }
                            return;
                          }
                        }
                        await SecurityService().setBiometricEnabled(val);
                        if (!mounted) return;
                        setState(() {
                          _isBiometricEnabled = val;
                        });
                        if (mounted) {
                          AppSnackbar.success(
                            val
                                ? 'Fingerprint unlock enabled'
                                : 'Fingerprint unlock disabled',
                          );
                        }
                      },
                    ),
                  ],
                  if (security.appLockEnabled && _hasCommonPin) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.timer_outlined),
                      title: const Text('App Lock Timeout'),
                      subtitle: const Text('When resuming app from background'),
                      trailing: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: security.appLockTimeout,
                          isDense: true,
                          items: const [
                            DropdownMenuItem(
                              value: 0,
                              child: Text('Immediately'),
                            ),
                            DropdownMenuItem(
                              value: 60,
                              child: Text('After 1 min'),
                            ),
                            DropdownMenuItem(
                              value: 300,
                              child: Text('After 5 min'),
                            ),
                          ],
                          onChanged: (newTimeout) async {
                            if (newTimeout != null) {
                              final updated = security.copyWith(
                                appLockTimeout: newTimeout,
                              );
                              await provider.updateSecurity(updated);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 4. MODULE LOCKS & SEPARATE / COMMON PIN CONTROLS
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Module Security',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey,
                    ),
                  ),
                ),
                if (_hasCommonPin)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Per-Module PIN',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // A) DIARY LOCK
            _buildModuleLockCard(
              moduleKey: 'diary',
              moduleName: 'Diary',
              description: 'Private personal journal & mood reflections',
              icon: Icons.book_online_rounded,
              isLocked: security.requireAuthFor.diary,
              hasSeparatePin: _hasModulePin['diary'] ?? false,
              provider: provider,
              onToggle: (val) async {
                if (val) {
                  final hasPin = await _ensureModuleOrCommonPin('diary');
                  if (!hasPin) return;
                }
                await SecurityService().setModuleLockEnabled('diary', val);
                await SecurityService().setDiaryLockEnabled(val);
                final updated = security.copyWith(
                  requireAuthFor: security.requireAuthFor.copyWith(diary: val),
                );
                await provider.updateSecurity(updated);
              },
            ),
            const SizedBox(height: 12),

            // B) BUCKET LIST LOCK
            _buildModuleLockCard(
              moduleKey: 'bucket',
              moduleName: 'Bucket List',
              description: 'Lifetime goals, dreams & personal aspirations',
              icon: Icons.shopping_bag_outlined,
              isLocked: security.requireAuthFor.bucket,
              hasSeparatePin: _hasModulePin['bucket'] ?? false,
              provider: provider,
              onToggle: (val) async {
                if (val) {
                  final hasPin = await _ensureModuleOrCommonPin('bucket');
                  if (!hasPin) return;
                }
                await SecurityService().setModuleLockEnabled('bucket', val);
                final updated = security.copyWith(
                  requireAuthFor: security.requireAuthFor.copyWith(bucket: val),
                );
                await provider.updateSecurity(updated);
              },
            ),
            const SizedBox(height: 12),

            // C) CHAT LOCK
            _buildModuleLockCard(
              moduleKey: 'chat',
              moduleName: 'Chats',
              description: 'Direct messages, group channels & community feeds',
              icon: Icons.chat_outlined,
              isLocked: security.requireAuthFor.chat,
              hasSeparatePin: _hasModulePin['chat'] ?? false,
              provider: provider,
              onToggle: (val) async {
                if (val) {
                  final hasPin = await _ensureModuleOrCommonPin('chat');
                  if (!hasPin) return;
                }
                await SecurityService().setModuleLockEnabled('chat', val);
                final updated = security.copyWith(
                  requireAuthFor: security.requireAuthFor.copyWith(chat: val),
                );
                await provider.updateSecurity(updated);
              },
            ),
            const SizedBox(height: 12),

            // D) BATTLE ARENA LOCK
            _buildModuleLockCard(
              moduleKey: 'battle',
              moduleName: 'Battle Arena',
              description:
                  'Head-to-head competitions, rivalry scores & arena stats',
              icon: Icons.sports_kabaddi_rounded,
              isLocked: security.requireAuthFor.battle,
              hasSeparatePin: _hasModulePin['battle'] ?? false,
              provider: provider,
              onToggle: (val) async {
                if (val) {
                  final hasPin = await _ensureModuleOrCommonPin('battle');
                  if (!hasPin) return;
                }
                await SecurityService().setModuleLockEnabled('battle', val);
                final updated = security.copyWith(
                  requireAuthFor: security.requireAuthFor.copyWith(battle: val),
                );
                await provider.updateSecurity(updated);
              },
            ),
            const SizedBox(height: 12),

            // E) MENTORING HUB LOCK
            _buildModuleLockCard(
              moduleKey: 'mentoring',
              moduleName: 'Mentoring Hub',
              description: 'Mentor-mentee relationships, access logs & reviews',
              icon: Icons.school_outlined,
              isLocked: security.requireAuthFor.mentoring,
              hasSeparatePin: _hasModulePin['mentoring'] ?? false,
              provider: provider,
              onToggle: (val) async {
                if (val) {
                  final hasPin = await _ensureModuleOrCommonPin('mentoring');
                  if (!hasPin) return;
                }
                await SecurityService().setModuleLockEnabled('mentoring', val);
                final updated = security.copyWith(
                  requireAuthFor: security.requireAuthFor.copyWith(
                    mentoring: val,
                  ),
                );
                await provider.updateSecurity(updated);
              },
            ),
            const SizedBox(height: 12),

            // F) SECRET VAULT LOCK
            _buildModuleLockCard(
              moduleKey: 'secret_vault',
              moduleName: 'Secret Vault',
              description:
                  'Confidential self-destructing messages, notes & media',
              icon: Icons.shield_rounded,
              isLocked: _isVaultLockEnabled,
              hasSeparatePin: _hasModulePin['secret_vault'] ?? false,
              provider: provider,
              onToggle: (val) async {
                if (val) {
                  final hasPin = await _ensureModuleOrCommonPin('secret_vault');
                  if (!hasPin) return;
                }
                await SecurityService().setModuleLockEnabled(
                  'secret_vault',
                  val,
                );
                if (!mounted) return;
                setState(() => _isVaultLockEnabled = val);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _ensureModuleOrCommonPin(String moduleKey) async {
    final hasModulePin = _hasModulePin[moduleKey] ?? false;
    if (hasModulePin || _hasCommonPin) return true;
    return await _ensureCommonPinSet();
  }

  Widget _buildModuleLockCard({
    required String moduleKey,
    required String moduleName,
    required String description,
    required IconData icon,
    required bool isLocked,
    required bool hasSeparatePin,
    required SettingsProvider provider,
    required ValueChanged<bool> onToggle,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bool activeLock = isLocked && (_hasCommonPin || hasSeparatePin);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: activeLock
              ? colorScheme.primary.withValues(alpha: 0.4)
              : colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 2,
            ),
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: activeLock
                    ? colorScheme.primaryContainer.withValues(alpha: 0.5)
                    : colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.4,
                      ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: activeLock
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ),
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    moduleName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: hasSeparatePin
                        ? Colors.purple.withValues(alpha: 0.15)
                        : Colors.blue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    hasSeparatePin ? 'Separate PIN' : 'Common PIN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: hasSeparatePin ? Colors.purple : Colors.blue,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Text(description),
            value: activeLock,
            onChanged: onToggle,
          ),
          if (activeLock) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    hasSeparatePin ? Icons.pin_drop : Icons.lock_outline,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hasSeparatePin
                          ? 'Protected by unique PIN'
                          : 'Unlocked using Common PIN',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    icon: Icon(
                      hasSeparatePin
                          ? Icons.sync
                          : Icons.add_moderator_outlined,
                      size: 15,
                    ),
                    label: Text(
                      hasSeparatePin ? 'Change' : 'Separate PIN',
                      style: const TextStyle(fontSize: 11),
                    ),
                    onPressed: () =>
                        _setSeparatePinForModule(moduleKey, moduleName),
                  ),
                  if (hasSeparatePin) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Use Common PIN instead',
                      icon: const Icon(
                        Icons.clear,
                        size: 16,
                        color: Colors.grey,
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () =>
                          _removeSeparatePinForModule(moduleKey, moduleName),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
