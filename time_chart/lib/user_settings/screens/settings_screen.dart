import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart' hide ThemeMode;
import 'package:connectivity_plus/connectivity_plus.dart';
import '../../core/routes/app_routes.dart' as import_app_routes;
import 'package:provider/provider.dart';
import 'package:time_chart/user_settings/screens/storage_settings_screen.dart';
import '../../features/analytics/dashboard/providers/user_dashboard_provider.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../Authentication/provider/auth_provider.dart';
import '../../main.dart';
import '../models/settings_model.dart';
import '../providers/settings_provider.dart';
import '../widgets/settings_widgets.dart';
import 'ai_settings_screen.dart';
import 'appearance_settings_screen.dart';
import 'chat_settings_screen.dart';
import 'modules_settings_screen.dart';
import 'package:go_router/go_router.dart';
import '../../services/supabase_service.dart';
import '../../media_utility/media_display.dart';
import 'notification_settings_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/error_handler.dart';
import '../../widgets/logger.dart';
import 'social_settings_screen.dart';
import 'security_settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/powersync_service.dart';
import '../../media_utility/universal_media_service.dart';
import '../../subscription/models/subscription_models.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Settings'),
          centerTitle: true,
          elevation: 0,
        ),
        body: Consumer<SettingsProvider>(
          builder: (context, provider, child) {
            if (provider.isLoading && !provider.isInitialized) {
              return const Center(child: FuturisticLoadingIndicator());
            }

            if (provider.hasError) {
              return _buildErrorState(context, provider);
            }

            return _buildSettingsList(context, provider);
          },
        ),
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, SettingsProvider provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 64, color: colorScheme.error),
            const SizedBox(height: 16),
            Text(
              'Failed to load settings',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.error ?? 'An unexpected error occurred',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => provider.reload(),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsList(BuildContext context, SettingsProvider provider) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        // Profile Section
        _buildProfileCardCompact(context, provider),

        // All Plans & Rewards Section (Opens AllPlansScreen)
        _buildPlansAndMembershipsEntry(context),

        // Preferences
        SettingsSectionHeader(
          title: 'Preferences',
          subtitle: 'Manage Preferences',
          icon: Icons.tune,
        ),
        SettingsCard(
          children: [
            SettingsTile(
              icon: Icons.palette_outlined,
              title: 'Appearance',
              subtitle: _getThemeSubtitle(provider),
              onTap: () =>
                  _navigateTo(context, const AppearanceSettingsScreen()),
            ),
            SettingsTile(
              icon: Icons.notifications_outlined,
              title: 'Notifications',
              subtitle: 'System, sound & quiet hours',
              onTap: () =>
                  _navigateTo(context, const NotificationSettingsScreen()),
            ),
          ],
        ),

        // Features
        SettingsSectionHeader(
          title: 'Features',
          subtitle: 'Manage Features',
          icon: Icons.widgets_outlined,
        ),
        SettingsCard(
          children: [
            SettingsTile(
              icon: Icons.view_module_outlined,
              title: 'App Modules',
              subtitle: 'Tasks, Goals, Diary, Dashboard & more',
              onTap: () => _navigateTo(context, const ModulesSettingsScreen()),
            ),
            SettingsTile(
              icon: Icons.chat_outlined,
              title: 'Chat',
              subtitle: 'Messages, media & backup',
              onTap: () => _navigateTo(context, const ChatSettingsScreen()),
            ),
            SettingsTile(
              icon: Icons.auto_awesome_outlined,
              iconColor: Colors.purple,
              title: 'AI Assistant',
              subtitle: provider.ai.enabled ? 'Enabled' : 'Disabled',
              onTap: () => _navigateTo(context, const AiSettingsScreen()),
            ),
            SettingsTile(
              icon: Icons.people_outline,
              title: 'Social',
              subtitle: 'Feed visibility & muted content',
              onTap: () => _navigateTo(context, const SocialSettingsScreen()),
            ),
          ],
        ),

        // Security
        SettingsSectionHeader(
          title: 'Security & Privacy',
          subtitle: 'Manage Security & Privacy',
          icon: Icons.shield_outlined,
        ),
        SettingsCard(
          children: [
            SettingsTile(
              icon: Icons.lock_outline,
              title: 'App & Diary Lock',
              subtitle: 'PIN verification & app security',
              onTap: () => _navigateTo(context, const SecuritySettingsScreen()),
            ),
            SettingsTile(
              icon: Icons.password_outlined,
              title: 'Change Password',
              subtitle: 'Update your account password',
              onTap: () => _showChangePasswordDialog(context),
            ),
          ],
        ),

        // More Section (Storage, About, Terms)
        SettingsSectionHeader(
          title: 'More',
          subtitle: 'Manage More',
          icon: Icons.more_horiz,
        ),
        SettingsCard(
          children: [
            SettingsTile(
              icon: Icons.storage_outlined,
              title: 'Storage & Data',
              subtitle: 'Sync, backup & cache',
              onTap: () => _navigateTo(context, const StorageSettingsScreen()),
            ),
            SettingsTile(
              icon: Icons.feedback_outlined,
              title: 'App Feedback',
              subtitle: 'Report bugs or request features',
              onTap: () => context.pushNamed('feedbackScreen'),
            ),
            SettingsTile(
              icon: Icons.help_outline_rounded,
              title: 'About',
              subtitle: 'App version, licenses & credits',
              onTap: () => context.pushNamed('aboutScreen'),
            ),
            SettingsTile(
              icon: Icons.description_outlined,
              title: 'Terms & Conditions',
              subtitle: 'Legal agreements & policies',
              onTap: () => context.pushNamed('termsAndConditionsScreen'),
            ),
          ],
        ),

        // Danger Zone
        SettingsSectionHeader(
          title: 'Danger Zone',
          subtitle: 'Manage Danger Zone',
          icon: Icons.warning_amber_outlined,
        ),
        SettingsCard(
          children: [
            SettingsTile(
              icon: Icons.restore,
              iconColor: Colors.orange,
              title: 'Reset Settings',
              subtitle: 'Restore all settings to default',
              showChevron: false,
              onTap: () => _showResetConfirmation(context, provider),
            ),
            SettingsTile(
              icon: Icons.logout,
              iconColor: Colors.red,
              title: 'Sign Out',
              isDestructive: true,
              showChevron: false,
              onTap: () => _showSignOutConfirmation(context),
            ),
            SettingsTile(
              icon: Icons.delete_forever_outlined,
              iconColor: Colors.red,
              title: 'Delete Account',
              subtitle: 'Permanently delete account & all data',
              isDestructive: true,
              showChevron: false,
              onTap: () => _showDeleteAccountConfirmation(context),
            ),
          ],
        ),

        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildProfileCardCompact(
    BuildContext context,
    SettingsProvider provider,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final userProfileProvider = context.watch<ProfileProvider>();
    final profile = userProfileProvider.currentProfile;

    final displayName = profile?.username ?? 'Guest User';
    final email = profile?.email ?? '';
    final avatarUrl = profile?.profileUrl;

    return Card(
      margin: const EdgeInsets.all(16),
      elevation: isDark ? 2 : 4,
      shadowColor: colorScheme.primary.withValues(alpha: 0.2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: colorScheme.primary.withValues(alpha: 0.1),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: () => _navigateToProfile(context, profile),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Gradient Avatar Container
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [colorScheme.primary, colorScheme.secondary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: colorScheme.surface,
                  child: ClipOval(
                    child: SizedBox(
                      width: 60,
                      height: 60,
                      child: avatarUrl != null && avatarUrl.isNotEmpty
                          ? EnhancedMediaDisplay(
                              mediaFiles: [
                                EnhancedMediaFile.fromUrl(
                                  id: 'avatar',
                                  url: avatarUrl,
                                ),
                              ],
                              config: const MediaDisplayConfig(
                                layoutMode: MediaLayoutMode.single,
                                mediaBucket: MediaBucket.userAvatars,
                                showDate: false,
                                showFileName: false,
                                showFileSize: false,
                                allowDelete: false,
                                allowFullScreen: false,
                                enableAnimations: false,
                                borderRadius: 0,
                                transparentBackground: true,
                                maxHeight: 60,
                              ),
                            )
                          : Center(
                              child: Text(
                                _getInitials(displayName),
                                style: TextStyle(
                                  color: colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // User Info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        email,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),

              // Arrow Icon
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: colorScheme.primary,
                  size: 24,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlansAndMembershipsEntry(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final userProfileProvider = context.watch<ProfileProvider>();
    final profile =
        userProfileProvider.currentProfile ?? userProfileProvider.myProfile;
    final tier = SubscriptionTier.fromString(profile?.subscriptionTier);
    final entitlements = UserEntitlements.fromProfile(
      tierString: profile?.subscriptionTier,
      expiresAtIso: profile?.subscriptionExpiresAt?.toIso8601String(),
    );

    final isPaid = tier != SubscriptionTier.free;
    final accentColor = isPaid ? tier.badgeColor : colorScheme.primary;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: isDark ? 2 : 3,
      shadowColor: accentColor.withValues(alpha: isDark ? 0.25 : 0.15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: accentColor.withValues(alpha: isDark ? 0.4 : 0.25),
          width: isPaid ? 1.5 : 1.2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: () => context.pushNamed('allPlansScreen'),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? [
                        colorScheme.surface,
                        accentColor.withValues(alpha: isPaid ? 0.14 : 0.08),
                      ]
                    : [
                        colorScheme.surface,
                        accentColor.withValues(alpha: isPaid ? 0.09 : 0.05),
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.2 : 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: accentColor.withValues(alpha: isDark ? 0.5 : 0.35),
                      width: 1.2,
                    ),
                  ),
                  child: Icon(
                    isPaid
                        ? Icons.workspace_premium_rounded
                        : Icons.auto_awesome_rounded,
                    color: accentColor,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'Plans & Memberships',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: colorScheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(
                                alpha: isDark ? 0.25 : 0.15,
                              ),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: accentColor.withValues(
                                  alpha: isDark ? 0.6 : 0.45,
                                ),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              tier.badgeName.toUpperCase(),
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isPaid
                            ? '${tier.displayName} • ${entitlements.remainingTimeText}'
                            : 'Upgrade, Study Squad, & Free Pro Rewards',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isPaid
                              ? (isDark
                                    ? const Color(0xFF34D399)
                                    : const Color(0xFF059669))
                              : colorScheme.onSurfaceVariant,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: isDark
                      ? colorScheme.onSurfaceVariant
                      : colorScheme.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _getInitials(String name) {
    if (name.isEmpty) return 'G';

    final words = name.trim().split(RegExp(r'\s+'));
    if (words.length >= 2) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    return name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();
  }

  void _navigateToProfile(BuildContext context, dynamic profile) {
    if (profile?.id != null) {
      context.pushNamed('profileEdit');
    }
  }

  String _getThemeSubtitle(SettingsProvider provider) {
    switch (provider.themeMode) {
      case ThemeMode.light:
        return 'Light mode';
      case ThemeMode.dark:
        return 'Dark mode';
      case ThemeMode.system:
        return 'System default';
    }
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _showResetConfirmation(BuildContext context, SettingsProvider provider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.restore, color: Colors.orange),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Reset Settings',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: const Text(
          'This will restore all settings to their default values. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(context)) Navigator.pop(context);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (Navigator.canPop(context)) Navigator.pop(context);
              AppSnackbar.loading(title: 'Resetting settings...');
              try {
                final success = await provider.resetAllSettings();
                AppSnackbar.hideLoading();
                if (success) {
                  AppSnackbar.success('Settings restored to defaults');
                } else {
                  AppSnackbar.error('Failed to reset settings');
                }
              } catch (e, s) {
                AppSnackbar.hideLoading();
                logE('Error resetting settings', error: e, stackTrace: s);
                AppSnackbar.error(
                  'Error resetting settings',
                  description:
                      'Unable to restore settings to defaults. Please try again.',
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
            ),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
  }

  void _showSignOutConfirmation(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final parentContext = context;

    showDialog(
      context: parentContext,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.logout, color: colorScheme.error),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Sign Out',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: const Text(
          'Are you sure you want to sign out? You\'ll need to sign in again to access your data.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(dialogContext)) Navigator.pop(dialogContext);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (Navigator.canPop(dialogContext)) {
                Navigator.pop(dialogContext); // Close dialog
              }
              AppSnackbar.loading(title: 'Signing out...');

              try {
                // 1. Clear local settings cache fast
                if (parentContext.mounted) {
                  parentContext.read<SettingsProvider>().clearCache();
                  parentContext.read<UserDashboardProvider>().reset();
                }

                // 2. Perform complete clean sign out via AuthProvider
                if (parentContext.mounted) {
                  await parentContext.read<AuthProvider>().signOut();
                } else {
                  await PowerSyncService().clearLocalData(reinitialize: false);
                  await SupabaseService.instance.signOut();
                }
              } catch (e) {
                logW('Sign out notice: $e');
              }

              // 3. Restart provider tree and navigate
              AppSnackbar.hideLoading();
              if (parentContext.mounted) {
                RestartWidget.restartApp(parentContext);
              }
              import_app_routes.AppRoutes.router.go('/signIn');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  Future<void> _showChangePasswordDialog(BuildContext context) async {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final passwordController = TextEditingController();
    final confirmPasswordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool isLoading = false;

    final parentContext = context;

    try {
      await showDialog<void>(
        context: parentContext,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_reset_rounded,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Change Password',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ensure your new password is at least 6 characters long and includes a mix of characters.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // New Password Field
                    CustomTextField.password(
                      controller: passwordController,
                      label: 'New Password',
                      hint: 'Enter new password',
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter a password';
                        }
                        if (value.length < 6) {
                          return 'Minimum 6 characters required';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Confirm Password Field
                    CustomTextField.password(
                      controller: confirmPasswordController,
                      label: 'Confirm Password',
                      hint: 'Repeat your password',
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please confirm your password';
                        }
                        if (value != passwordController.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 12,
            ),
            actions: [
              TextButton(
                onPressed: isLoading
                    ? null
                    : () {
                        if (Navigator.canPop(dialogContext)) {
                          Navigator.pop(dialogContext);
                        }
                      },
                child: Text(
                  'Cancel',
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ),
              ElevatedButton(
                onPressed: isLoading
                    ? null
                    : () async {
                        if (formKey.currentState!.validate()) {
                          final connectivity = await Connectivity()
                              .checkConnectivity();
                          final hasInternet = connectivity.any(
                            (r) => r != ConnectivityResult.none,
                          );
                          if (!hasInternet) {
                            ErrorHandler.showErrorSnackbar(
                              'No internet connection. Please connect to the internet to update your password.',
                            );
                            if (dialogContext.mounted &&
                                Navigator.canPop(dialogContext)) {
                              Navigator.pop(dialogContext);
                            }
                            return;
                          }
                          setState(() => isLoading = true);
                          try {
                            await Supabase.instance.client.auth
                                .updateUser(
                                  UserAttributes(
                                    password: passwordController.text,
                                  ),
                                )
                                .timeout(const Duration(seconds: 15));
                            if (dialogContext.mounted &&
                                Navigator.canPop(dialogContext)) {
                              Navigator.pop(dialogContext);
                            }
                            ErrorHandler.showSuccessSnackbar(
                              'Password updated successfully',
                            );
                          } catch (e) {
                            if (dialogContext.mounted) {
                              setState(() => isLoading = false);
                            }
                            ErrorHandler.showErrorSnackbar(
                              'Failed to update password. Please verify your current password and try again.',
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: isLoading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2.5,
                          color: colorScheme.onPrimary,
                        ),
                      )
                    : const Text(
                        'Update Password',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
        ),
      );
    } finally {
      passwordController.dispose();
      confirmPasswordController.dispose();
    }
  }

  void _showDeleteAccountConfirmation(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final parentContext = context;

    showDialog(
      context: parentContext,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: colorScheme.error),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Delete Account',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This action is PERMANENT and cannot be undone.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 12),
              Text(
                'EVERYTHING will be deleted:\n'
                '• Your profile and account\n'
                '• All tasks, goals, and diary entries\n'
                '• All chat history and media\n'
                '• All cloud and local data',
              ),
              SizedBox(height: 16),
              Text('Are you absolutely sure you want to proceed?'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(dialogContext)) Navigator.pop(dialogContext);
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (Navigator.canPop(dialogContext)) Navigator.pop(dialogContext);
              _showFinalDeleteAccountConfirmation(parentContext);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );
  }

  void _showFinalDeleteAccountConfirmation(BuildContext context) {
    final parentContext = context;
    showDialog(
      context: parentContext,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Final Confirmation'),
        content: const Text(
          'Last chance: Do you really want to delete your entire account and all data forever?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(dialogContext)) Navigator.pop(dialogContext);
            },
            child: const Text('Go Back'),
          ),
          ElevatedButton(
            onPressed: () {
              if (Navigator.canPop(dialogContext)) Navigator.pop(dialogContext);
              _executeDeleteAccount(parentContext);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            child: const Text('YES, DELETE ALL'),
          ),
        ],
      ),
    );
  }

  Future<void> _executeDeleteAccount(BuildContext context) async {
    AppSnackbar.loading(title: 'Permanently deleting account...');

    try {
      final supabase = SupabaseService.instance;
      final powerSync = PowerSyncService();
      final mediaService = UniversalMediaService();

      // 1. Wipe remote files from Supabase Storage first while user session is active
      logI('Deleting user files from cloud storage...');
      try {
        await supabase
            .wipeAllUserStorage(includeProfile: true)
            .timeout(const Duration(seconds: 15));
      } catch (e) {
        logW('Cloud storage wipe warning: $e');
      }

      // 2. Execute delete_own_account RPC to delete user rows and auth.users record
      logI('Executing delete_own_account RPC...');
      try {
        await supabase
            .callRpc(functionName: 'delete_own_account')
            .timeout(const Duration(seconds: 15));
        logI('✓ Remote account and data deleted successfully');
      } catch (e) {
        logW('Account delete RPC warning: $e');
      }

      // 3. Clean up all local storage cleanly without deadlocks
      logI('Executing local database and cache wipe...');
      try {
        await Future.wait([
          powerSync.clearLocalData(reinitialize: false),
          mediaService.clearCache(),
          SharedPreferences.getInstance().then((prefs) => prefs.clear()),
        ]).timeout(const Duration(seconds: 10));
      } catch (e) {
        logW('Local cleanup partial warning: $e');
      }

      // 4. Reset settings provider cache
      if (context.mounted) {
        try {
          context.read<SettingsProvider>().clearCache();
          context.read<UserDashboardProvider>().reset();
        } catch (_) {}
      }

      // 5. Sign out Supabase auth session
      try {
        await supabase.signOut().timeout(const Duration(seconds: 3));
      } catch (_) {}

      // 6. Complete and navigate to sign-in screen
      AppSnackbar.hideLoading();
      AppSnackbar.success('Account and all data deleted forever');
      import_app_routes.AppRoutes.router.go('/signIn');
    } catch (e) {
      logE('Delete account failed', error: e);
      AppSnackbar.hideLoading();
      AppSnackbar.warning(
        'Account deletion processed',
        description: 'You have been signed out.',
      );
      import_app_routes.AppRoutes.router.go('/signIn');
    }
  }
}
