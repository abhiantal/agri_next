import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../Authentication/provider/auth_provider.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../localization/providers/language_provider.dart';
import '../../localization/screens/language_selection_screen.dart';
import '../create_edit_profile/profile_provider.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final profileProvider = context.watch<ProfileProvider>();
    final auth = context.watch<AuthProvider>();
    final languageProvider = context.watch<LanguageProvider>();

    final profile = profileProvider.currentProfile;
    final name = profile?.fullName.isNotEmpty == true ? profile!.fullName : 'AgriNext Member';
    final role = profile?.role ?? 'farmer';
    final location = (profile?.district.isNotEmpty == true && profile?.state.isNotEmpty == true)
        ? '${profile!.district}, ${profile.state}'
        : 'India';

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        actions: [
          IconButton(
            onPressed: () => context.push(AppRoutes.profileOnboarding),
            icon: const Icon(Icons.edit_rounded, color: Colors.white),
            tooltip: 'Edit Profile',
          ),
        ],
      ),
      body: ResponsivePageShell(
        child: Column(
          children: [
            // User Profile Identity Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppTheme.agroHeroGradient,
                borderRadius: BorderRadius.circular(AppLayout.radiusXl),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.primaryGreen.withValues(alpha: 0.3),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 38,
                    backgroundColor: Colors.white,
                    child: CircleAvatar(
                      radius: 35,
                      backgroundColor: const Color(0xFFD1E7D1),
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : 'A',
                        style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryGreen,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          role.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (profile?.kccVerified == true) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppTheme.harvestGold,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.verified_rounded, size: 14, color: Colors.white),
                              SizedBox(width: 4),
                              Text(
                                'KCC VERIFIED',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.location_on_rounded, size: 16, color: Colors.white70),
                      const SizedBox(width: 4),
                      Text(
                        location,
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Profile Settings & Shortcuts
            _buildProfileOption(
              context,
              icon: Icons.language_rounded,
              iconColor: const Color(0xFF0284C7),
              title: 'App Language',
              subtitle: '${languageProvider.currentLanguage.flagEmoji} ${languageProvider.currentLanguage.nativeName}',
              onTap: () => LanguageSelectionScreen.show(context),
            ),
            const SizedBox(height: 10),
            _buildProfileOption(
              context,
              icon: Icons.edit_note_rounded,
              iconColor: const Color(0xFF2E7D32),
              title: 'Edit Agricultural Profile',
              subtitle: 'Update farm size, crops, role & contact info',
              onTap: () => context.push(AppRoutes.profileOnboarding),
            ),
            const SizedBox(height: 10),
            _buildProfileOption(
              context,
              icon: Icons.inventory_2_rounded,
              iconColor: const Color(0xFFD97706),
              title: 'My Crop Listings & Demands',
              subtitle: 'Manage posted produce and requirements',
              onTap: () => context.push(AppRoutes.agriConnect),
            ),
            const SizedBox(height: 10),
            _buildProfileOption(
              context,
              icon: Icons.support_agent_rounded,
              iconColor: const Color(0xFF7C3AED),
              title: 'Kisan Call Center / Helpline',
              subtitle: 'Toll-free 1800-180-1551 government advisory',
              onTap: () {},
            ),

            const SizedBox(height: 24),

            // Sign Out Button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () async {
                  await auth.signOut();
                  if (context.mounted) {
                    context.go(AppRoutes.signin);
                  }
                },
                icon: const Icon(Icons.logout_rounded, color: Color(0xFFDC2626)),
                label: const Text(
                  'Sign Out of AgriNext',
                  style: TextStyle(
                    color: Color(0xFFDC2626),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFFECACA), width: 1.5),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileOption(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF131A15) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF1F2E22) : Colors.grey.shade200,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }
}
