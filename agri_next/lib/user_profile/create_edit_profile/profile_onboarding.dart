import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../Authentication/provider/auth_provider.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_layout.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/custom_text_field.dart';
import 'profile_models.dart';
import 'profile_provider.dart';

class ProfileOnboardingScreen extends StatefulWidget {
  const ProfileOnboardingScreen({super.key});

  @override
  State<ProfileOnboardingScreen> createState() =>
      _ProfileOnboardingScreenState();
}

class _ProfileOnboardingScreenState extends State<ProfileOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _orgController = TextEditingController();
  final _stateController = TextEditingController();
  final _districtController = TextEditingController();
  final _addressController = TextEditingController();

  String _selectedRole = 'farmer';
  bool _kccVerified = false;

  final List<Map<String, dynamic>> _roles = [
    {
      'role': 'farmer',
      'title': 'Farmer / Producer',
      'icon': Icons.agriculture_rounded,
      'color': const Color(0xFF2E7D32),
      'subtitle': 'Sell crops, check mandi rates & AI diagnosis',
    },
    {
      'role': 'buyer',
      'title': 'Wholesale Buyer',
      'icon': Icons.store_rounded,
      'color': const Color(0xFF0284C7),
      'subtitle': 'Procure bulk produce directly from farmers',
    },
    {
      'role': 'service_provider',
      'title': 'Service Provider',
      'icon': Icons.handyman_rounded,
      'color': const Color(0xFFD97706),
      'subtitle': 'Rent tractors, harvesters, drones & labor',
    },
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _orgController.dispose();
    _stateController.dispose();
    _districtController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _submitProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final userId = auth.currentUser?.id ?? 'guest_user';
    final email = auth.currentUser?.email ?? 'farmer@agrinext.in';

    final newProfile = UserProfile(
      id: userId,
      userId: userId,
      email: email,
      fullName: _nameController.text.trim(),
      mobileNumber: _phoneController.text.trim(),
      organization: _orgController.text.trim(),
      role: _selectedRole,
      state: _stateController.text.trim(),
      district: _districtController.text.trim(),
      address: _addressController.text.trim(),
      kccVerified: _kccVerified,
      onboardingCompleted: true,
    );

    final success = await profileProvider.saveProfile(newProfile);
    if (success && mounted) {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileProvider = context.watch<ProfileProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Complete Your Profile'),
        automaticallyImplyLeading: false,
      ),
      body: ResponsivePageShell(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome to AgriNext!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Tell us about yourself so we can tailor the marketplace and mandi alerts for you.',
                style: TextStyle(fontSize: 14, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 20),

              // Role Selection Section
              const Text(
                'Select Your Role in Agriculture',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),

              Column(
                children: _roles.map((r) {
                  final isSelected = _selectedRole == r['role'];
                  final color = r['color'] as Color;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () => setState(() => _selectedRole = r['role'] as String),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? color.withValues(alpha: isDark ? 0.2 : 0.08)
                              : (isDark ? const Color(0xFF131A15) : Colors.white),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isSelected ? color : Colors.grey.shade300,
                            width: isSelected ? 2.0 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(r['icon'] as IconData, color: color, size: 24),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r['title'] as String,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected ? color : null,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    r['subtitle'] as String,
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              Icon(Icons.check_circle_rounded, color: color, size: 22),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),

              // Personal & Farm Details
              const Text(
                'Personal & Contact Details',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),

              CustomTextField(
                controller: _nameController,
                label: 'Full Name',
                hint: 'e.g. Ramesh Kumar Patel',
                prefixIcon: Icons.person_rounded,
                validator: (val) => val == null || val.isEmpty ? 'Please enter your name' : null,
              ),
              const SizedBox(height: 14),

              CustomTextField(
                controller: _phoneController,
                label: 'Mobile Number',
                hint: 'e.g. 9876543210',
                keyboardType: TextInputType.phone,
                prefixIcon: Icons.phone_rounded,
                validator: (val) => val == null || val.isEmpty ? 'Please enter your phone' : null,
              ),
              const SizedBox(height: 14),

              CustomTextField(
                controller: _orgController,
                label: 'Organization / Farm Name (Optional)',
                hint: 'e.g. Patel Organic Farms / Kisan Agro Traders',
                prefixIcon: Icons.business_rounded,
              ),
              const SizedBox(height: 14),

              AdaptiveFlex(
                spacing: 12,
                children: [
                  CustomTextField(
                    controller: _stateController,
                    label: 'State',
                    hint: 'e.g. Punjab / Gujarat',
                    validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                  ),
                  CustomTextField(
                    controller: _districtController,
                    label: 'District',
                    hint: 'e.g. Ludhiana / Anand',
                    validator: (val) => val == null || val.isEmpty ? 'Required' : null,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              CustomTextField(
                controller: _addressController,
                label: 'Village / Tehsil / Full Address',
                hint: 'e.g. Village Rampur, Near Main Mandi',
              ),
              const SizedBox(height: 14),

              if (_selectedRole == 'farmer')
                CheckboxListTile(
                  value: _kccVerified,
                  onChanged: (val) => setState(() => _kccVerified = val ?? false),
                  title: const Text('I have an active Kisan Credit Card (KCC)'),
                  subtitle: const Text('Enables priority trade badges and seasonal financing'),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.primaryGreen,
                ),

              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: profileProvider.isLoading ? null : _submitProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryGreen,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: profileProvider.isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'Save & Enter AgriNext',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
