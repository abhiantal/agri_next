// ============================================================
// FILE: lib/user_profile/profile_onboarding.dart
// Single file for profile creation AND editing
// Features: Multi-step flow, validation, offline support, animations
// ============================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../media_utility/media_picker.dart';
import '../../media_utility/universal_media_service.dart';
import '../../services/supabase_service.dart';
import '../../Authentication/widgets/auth_navigation_helper.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/logger.dart';
import 'profile_models.dart';
import 'profile_provider.dart';
import 'profile_widgets.dart';
import '../../core/utils/location_timezone_service.dart';
import '../../features/personal/shared_widgets/location/location_picker_sheet.dart';
import '../../user_settings/providers/settings_provider.dart';
import '../../core/Mode/navigation_bar_type.dart';
import '../../subscription/screens/subscription_plan_screen.dart';
import '../../subscription/models/subscription_models.dart';
import '../../subscription/services/gamified_reward_service.dart';

// ============================================================
// ONBOARDING MODE ENUM
// ============================================================

enum ProfileOnboardingMode { create, edit }

// ============================================================
// MAIN ONBOARDING SCREEN
// ============================================================

class ProfileOnboardingScreen extends StatefulWidget {
  /// Mode: create new profile or edit existing
  final ProfileOnboardingMode mode;

  /// Existing profile for editing (optional)
  final UserProfile? existingProfile;

  /// Initial step to show (for deep linking)
  final int initialStep;

  /// Callback when onboarding completes
  final VoidCallback? onComplete;

  const ProfileOnboardingScreen({
    super.key,
    this.mode = ProfileOnboardingMode.create,
    this.existingProfile,
    this.initialStep = 0,
    this.onComplete,
  });

  /// Create mode constructor
  factory ProfileOnboardingScreen.create({
    int initialStep = 0,
    VoidCallback? onComplete,
  }) {
    return ProfileOnboardingScreen(
      mode: ProfileOnboardingMode.create,
      initialStep: initialStep,
      onComplete: onComplete,
    );
  }

  /// Edit mode constructor
  factory ProfileOnboardingScreen.edit({
    required UserProfile profile,
    int initialStep = 0,
    VoidCallback? onComplete,
  }) {
    return ProfileOnboardingScreen(
      mode: ProfileOnboardingMode.edit,
      existingProfile: profile,
      initialStep: initialStep,
      onComplete: onComplete,
    );
  }

  @override
  State<ProfileOnboardingScreen> createState() =>
      _ProfileOnboardingScreenState();
}

class _ProfileOnboardingScreenState extends State<ProfileOnboardingScreen>
    with TickerProviderStateMixin {
  // ============================================================
  // CONTROLLERS
  // ============================================================

  late PageController _pageController;
  late AnimationController _progressAnimationController;
  late Animation<double> _progressAnimation;

  // Form Controllers
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _addressController = TextEditingController();
  final _orgNameController = TextEditingController();
  final _orgLocationController = TextEditingController();
  final _orgRoleController = TextEditingController();
  final _aboutController = TextEditingController();
  final _referralCodeController = TextEditingController();

  // ============================================================
  // STATE
  // ============================================================

  int _currentStep = 0;
  final bool _isLoading = false;
  bool _isSaving = false;

  // Profile Data
  String _affiliationType = 'organization';
  XFile? _selectedImage;
  String? _existingImageUrl;
  bool _isProfilePublic = true;
  bool _openToChat = true;
  String _subscriptionTier = 'free';

  // Instagram-Style Username Verification & Suggestions State
  bool _isCheckingUsername = false;
  bool? _isUsernameAvailable;
  String? _usernameFeedbackText;
  List<String> _usernameSuggestions = [];
  Timer? _usernameDebounceTimer;

  // Steps configuration
  late List<_OnboardingStep> _steps;

  // ============================================================
  // GETTERS
  // ============================================================

  bool get _isCreateMode => widget.mode == ProfileOnboardingMode.create;
  bool get _isEditMode => widget.mode == ProfileOnboardingMode.edit;
  bool get _isLastStep => _currentStep == _steps.length - 1;
  bool get _isFirstStep => _currentStep == 0;

  double get _progress => (_currentStep + 1) / _steps.length;

  String get _nextButtonText {
    if (_isLastStep) {
      return _isEditMode ? 'Save Changes' : 'Complete';
    }
    return 'Continue';
  }

  // ============================================================
  // LIFECYCLE
  // ============================================================

  @override
  void initState() {
    super.initState();
    _initializeSteps();
    _initializeControllers();
    _loadExistingProfile();
    _usernameController.addListener(_onUsernameChanged);
    _displayNameController.addListener(_onDisplayNameChanged);
  }

  void _initializeSteps() {
    if (_isCreateMode) {
      _steps = [
        _OnboardingStep(
          title: 'Welcome',
          subtitle: 'Let\'s get started',
          icon: Icons.waving_hand_rounded,
        ),
        _OnboardingStep(
          title: 'Basic Info',
          subtitle: 'Tell us about yourself',
          icon: Icons.person_rounded,
        ),
        _OnboardingStep(
          title: 'Profile Picture',
          subtitle: 'Add a photo',
          icon: Icons.camera_alt_rounded,
        ),
        _OnboardingStep(
          title: 'Goals',
          subtitle: 'What drives you?',
          icon: Icons.flag_rounded,
        ),
        _OnboardingStep(
          title: 'Settings',
          subtitle: 'Final touches',
          icon: Icons.settings_rounded,
        ),
      ];
    } else {
      // Edit mode - skip welcome
      _steps = [
        _OnboardingStep(
          title: 'Basic Info',
          subtitle: 'Your details',
          icon: Icons.person_rounded,
        ),
        _OnboardingStep(
          title: 'Profile Picture',
          subtitle: 'Your photo',
          icon: Icons.camera_alt_rounded,
        ),
        _OnboardingStep(
          title: 'Goals',
          subtitle: 'Your aspirations',
          icon: Icons.flag_rounded,
        ),
        _OnboardingStep(
          title: 'Settings',
          subtitle: 'Preferences',
          icon: Icons.settings_rounded,
        ),
      ];
    }
  }

  void _initializeControllers() {
    _currentStep = widget.initialStep.clamp(0, _steps.length - 1);
    _pageController = PageController(initialPage: _currentStep);

    _progressAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    _progressAnimation = Tween<double>(begin: 0, end: _progress).animate(
      CurvedAnimation(
        parent: _progressAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );

    if (WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _progressAnimationController.value = 1.0;
    } else {
      _progressAnimationController.forward();
    }
  }

  void _loadExistingProfile() {
    final provider = context.read<ProfileProvider>();
    final profile =
        widget.existingProfile ?? provider.currentProfile ?? provider.myProfile;

    if (profile != null) {
      _populateFromProfile(profile);
    } else {
      // Fallback to auth metadata for initial pre-fill
      final authName = provider.authDisplayName;
      final authUser = provider.authUsername.isNotEmpty
          ? provider.authUsername
          : (authName.isNotEmpty
                ? authName
                      .toLowerCase()
                      .replaceAll(RegExp(r'\s+'), '_')
                      .replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '')
                : '');
      _displayNameController.text = authName;
      _usernameController.text = authUser;
      _existingImageUrl = provider.authAvatarUrl;

      // Async fallback: If profile was still loading in background, populate when ready
      provider
          .loadMyProfile(silent: true)
          .then((_) {
            if (!mounted) return;
            final loadedProfile = provider.currentProfile ?? provider.myProfile;
            if (loadedProfile != null) {
              setState(() {
                _populateFromProfile(loadedProfile);
              });
            }
          })
          .catchError((e) {
            logW('ProfileOnboarding: Async profile load warning: $e');
          });
    }
  }

  void _populateFromProfile(UserProfile profile) {
    _usernameController.text = profile.username;
    _displayNameController.text = profile.displayName;
    _addressController.text = profile.address ?? '';
    _affiliationType =
        profile.affiliationType ??
        ((profile.organizationName != null &&
                profile.organizationName!.isNotEmpty)
            ? 'organization'
            : (profile.organizationRole != null &&
                      profile.organizationRole!.isNotEmpty
                  ? 'freelance'
                  : 'individual'));
    _orgNameController.text = profile.organizationName ?? '';
    _orgLocationController.text = profile.organizationLocation ?? '';
    _orgRoleController.text = profile.organizationRole ?? '';
    _aboutController.text = profile.about ?? '';

    _existingImageUrl =
        (profile.profileUrl != null &&
            !UserProfile.isLocalPath(profile.profileUrl!))
        ? profile.profileUrl
        : null;
    _isProfilePublic = profile.isProfilePublic;
    _openToChat = profile.openToChat;
    _subscriptionTier = profile.subscriptionTier;
  }

  @override
  void dispose() {
    _usernameDebounceTimer?.cancel();
    _usernameController.removeListener(_onUsernameChanged);
    _displayNameController.removeListener(_onDisplayNameChanged);
    _pageController.dispose();
    _progressAnimationController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    _addressController.dispose();
    _orgNameController.dispose();
    _orgLocationController.dispose();
    _orgRoleController.dispose();
    _aboutController.dispose();
    _referralCodeController.dispose();
    super.dispose();
  }

  // ============================================================
  // NAVIGATION
  // ============================================================

  void _nextStep() {
    if (_isLoading || _isSaving) return;

    // Validate current step
    if (!_validateCurrentStep()) return;

    if (_isLastStep) {
      _saveProfile();
    } else {
      _goToStep(_currentStep + 1);
    }
  }

  void _previousStep() {
    if (_isLoading || _isSaving) return;

    if (_isFirstStep) {
      _handleBack();
    } else {
      _goToStep(_currentStep - 1);
    }
  }

  void _goToStep(int step) {
    if (step < 0 || step >= _steps.length) return;

    setState(() => _currentStep = step);

    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );

    // Animate progress
    _progressAnimation =
        Tween<double>(
          begin: _progressAnimation.value,
          end: (step + 1) / _steps.length,
        ).animate(
          CurvedAnimation(
            parent: _progressAnimationController,
            curve: Curves.easeOutCubic,
          ),
        );

    if (WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _progressAnimationController.value = 1.0;
    } else {
      _progressAnimationController.forward(from: 0);
    }
  }

  void _handleBack() {
    if (_isEditMode) {
      if (context.canPop()) {
        context.pop();
      } else {
        context.goNamed('personalNav');
      }
    } else {
      // Show confirmation for create mode
      _showExitConfirmation();
    }
  }

  /// Opens the live map location picker bottom sheet for onboarding
  Future<void> _pickLocationOnMap({bool forOrganization = false}) async {
    HapticFeedback.selectionClick();
    final result = await LocationPickerSheet.show(
      context,
      title: forOrganization
          ? 'Pin Organization Location'
          : 'Pin Your Location',
    );

    if (result != null && mounted) {
      final locText = result.address?.trim().isNotEmpty == true
          ? result.address!.trim()
          : (result.name.trim().isNotEmpty ? result.name.trim() : '');

      if (locText.isNotEmpty) {
        setState(() {
          if (forOrganization) {
            _orgLocationController.text = locText;
          } else {
            _addressController.text = locText;
          }
        });
        HapticFeedback.mediumImpact();
        AppSnackbar.success('Location locked: $locText');
      }
    }
  }

  Future<void> _showExitConfirmation() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 12),
            Flexible(
              child: Text('Exit Setup?', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        content: const Text(
          'Your progress will be lost. Are you sure you want to exit?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Exit'),
          ),
        ],
      ),
    );

    if (shouldExit == true && mounted) {
      if (Navigator.of(context).canPop()) {
        context.pop();
      } else {
        context.goNamed('signIn');
      }
    }
  }

  // ============================================================
  // INSTAGRAM-STYLE USERNAME METHODS & SUGGESTIONS
  // ============================================================

  void _onUsernameChanged() {
    final text = _usernameController.text.trim();
    _usernameDebounceTimer?.cancel();

    if (text.isEmpty) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = null;
        _usernameFeedbackText = null;
      });
      if (_displayNameController.text.trim().isNotEmpty) {
        _fetchSuggestions(_displayNameController.text.trim());
      }
      return;
    }

    if (text.length < ProfileConstants.minUsernameLength) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = false;
        _usernameFeedbackText =
            'At least ${ProfileConstants.minUsernameLength} characters';
      });
      return;
    }

    if (!ProfileConstants.usernamePattern.hasMatch(text)) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = false;
        _usernameFeedbackText = 'Only letters, numbers, and underscores';
      });
      return;
    }

    final myProfile = context.read<ProfileProvider>().currentProfile;
    if (!_isCreateMode &&
        myProfile != null &&
        myProfile.username.toLowerCase() == text.toLowerCase()) {
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = true;
        _usernameFeedbackText = 'Current username';
      });
      return;
    }

    setState(() {
      _isCheckingUsername = true;
      _usernameFeedbackText = null;
    });

    _usernameDebounceTimer = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted) return;
      final available = await context
          .read<ProfileProvider>()
          .checkUsernameAvailable(text, excludeUserId: myProfile?.userId);
      if (!mounted) return;
      setState(() {
        _isCheckingUsername = false;
        _isUsernameAvailable = available;
        _usernameFeedbackText = available
            ? '✓ @$text is available'
            : '✕ @$text is already taken';
      });

      if (!available) {
        _fetchSuggestions(text);
      }
    });
  }

  void _onDisplayNameChanged() {
    if (_usernameController.text.trim().isEmpty &&
        _displayNameController.text.trim().isNotEmpty) {
      _fetchSuggestions(_displayNameController.text.trim());
    }
  }

  Future<void> _fetchSuggestions(String base) async {
    final suggestions = await context.read<ProfileProvider>().suggestUsernames(
      baseInput: base,
      displayName: _displayNameController.text.trim(),
      limit: 5,
    );
    if (mounted) {
      setState(() => _usernameSuggestions = suggestions);
    }
  }

  Widget? _buildUsernameSuffix(ThemeData theme) {
    if (_isCheckingUsername) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: theme.colorScheme.primary,
          ),
        ),
      );
    }
    if (_usernameController.text.trim().isNotEmpty &&
        _isUsernameAvailable != null) {
      if (_isUsernameAvailable == true) {
        return const Padding(
          padding: EdgeInsets.only(right: 12),
          child: Icon(
            Icons.check_circle_rounded,
            color: Color(0xFF10B981),
            size: 20,
          ),
        );
      } else {
        return const Padding(
          padding: EdgeInsets.only(right: 12),
          child: Icon(Icons.cancel_rounded, color: Color(0xFFEF4444), size: 20),
        );
      }
    }
    return null;
  }

  Widget _buildUsernameSuggestionsWidget(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4)
            : theme.colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.18),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 15,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 7),
              Text(
                'Suggestions',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.primary,
                  letterSpacing: 0.3,
                ),
              ),
              const Spacer(),
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  final base = _usernameController.text.isNotEmpty
                      ? _usernameController.text
                      : _displayNameController.text;
                  _fetchSuggestions(base);
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.refresh_rounded,
                        size: 13,
                        color: theme.colorScheme.primary.withValues(alpha: 0.8),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Refresh',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _usernameSuggestions.map((suggestion) {
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    setState(() {
                      _usernameController.text = suggestion;
                      _isUsernameAvailable = true;
                      _usernameFeedbackText = '✓ @$suggestion is available';
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2A2D3A) : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(
                          alpha: isDark ? 0.3 : 0.25,
                        ),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.2 : 0.04,
                          ),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '@',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        Text(
                          suggestion,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // VALIDATION
  // ============================================================

  bool _validateCurrentStep() {
    final stepIndex = _isCreateMode ? _currentStep : _currentStep + 1;

    switch (stepIndex) {
      case 0: // Welcome (create mode only)
        return true;

      case 1: // Basic Info
        return _validateBasicInfo();

      case 2: // Profile Picture
        return true; // Optional

      case 3: // About
        return true; // Optional

      case 4: // Settings
        return true;

      default:
        return true;
    }
  }

  bool _validateBasicInfo() {
    final username = _usernameController.text.trim();
    final displayName = _displayNameController.text.trim();

    if (displayName.isEmpty) {
      AppSnackbar.error('Please enter a display name');
      return false;
    }

    if (username.isEmpty) {
      AppSnackbar.error('Please enter a username');
      return false;
    }

    if (username.length < ProfileConstants.minUsernameLength) {
      AppSnackbar.error(
        'Username too short',
        description:
            'Must be at least ${ProfileConstants.minUsernameLength} characters',
      );
      return false;
    }

    if (username.length > ProfileConstants.maxUsernameLength) {
      AppSnackbar.error(
        'Username too long',
        description:
            'Must be at most ${ProfileConstants.maxUsernameLength} characters',
      );
      return false;
    }

    if (!ProfileConstants.usernamePattern.hasMatch(username)) {
      AppSnackbar.error(
        'Invalid username',
        description: 'Only letters, numbers, and underscores allowed',
      );
      return false;
    }

    if (_isUsernameAvailable == false) {
      AppSnackbar.error(
        'Username is already taken',
        description:
            'Please choose an available username or pick from the suggestions below',
      );
      return false;
    }

    return true;
  }

  // ============================================================
  // SAVE PROFILE
  // ============================================================

  Future<void> _saveProfile() async {
    if (_isSaving) return;

    setState(() => _isSaving = true);
    AppSnackbar.loading(
      title: _isEditMode ? 'Saving changes...' : 'Completing setup...',
    );

    try {
      final provider = context.read<ProfileProvider>();

      String? detectedTimezone;
      final addressToUse = _addressController.text.trim().isNotEmpty
          ? _addressController.text.trim()
          : _orgLocationController.text.trim();

      if (addressToUse.isNotEmpty) {
        try {
          detectedTimezone =
              await LocationTimezoneService.getTimezoneFromAddress(
                addressToUse,
              );
          if (detectedTimezone != null && mounted) {
            final settingsProvider = context.read<SettingsProvider>();
            final currentLocal = settingsProvider.localization;
            if (currentLocal.timezone != detectedTimezone) {
              await settingsProvider.updateLocalization(
                currentLocal.copyWith(timezone: detectedTimezone),
              );
              logI(
                'Auto-updated timezone to $detectedTimezone based on location',
              );
            }
          }
        } catch (e) {
          logW('Failed to auto-update timezone: $e');
        }
      }

      final isInd = _affiliationType == 'individual';
      final Map<String, dynamic> profileData = {
        'address': _addressController.text.trim().isNotEmpty
            ? _addressController.text.trim()
            : null,
        'affiliation_type': _affiliationType,
        'organization_name':
            (!isInd && _orgNameController.text.trim().isNotEmpty)
            ? _orgNameController.text.trim()
            : null,
        'organization_location':
            (!isInd && _orgLocationController.text.trim().isNotEmpty)
            ? _orgLocationController.text.trim()
            : null,
        'organization_role': _orgRoleController.text.trim().isNotEmpty
            ? _orgRoleController.text.trim()
            : null,
        'about': _aboutController.text.trim().isNotEmpty
            ? _aboutController.text.trim()
            : null,
        'is_profile_public': _isProfilePublic,
        'open_to_chat': _openToChat,
        // All new profiles always begin on the free tier until verified payment
        'subscription_tier': 'free',
        'onboarding_completed': true,
        'timezone': detectedTimezone,
      };

      bool success;

      if (_isCreateMode) {
        // Fast parallel creation (Avatar + Metadata)
        success = await provider.createProfileWithAvatar(
          username: _usernameController.text.trim(),
          displayName: _displayNameController.text.trim(),
          avatarFile: _selectedImage,
          additionalData: profileData,
        );

        // Apply referral code if provided
        final refCode = _referralCodeController.text.trim();
        if (success && refCode.isNotEmpty) {
          try {
            await GamifiedRewardService.applyReferralCode(refCode);
          } catch (e) {
            logW('Failed to apply referral code during onboarding: $e');
          }
        }
      } else {
        // Update mode - handle avatar upload or explicit removal
        if (_selectedImage != null) {
          await provider.uploadAvatar(_selectedImage!);
        } else if ((_existingImageUrl == null || _existingImageUrl!.isEmpty) &&
            (widget.existingProfile?.profileUrl?.isNotEmpty ?? false)) {
          await provider.deleteAvatar();
        }

        success = await provider.updateProfile(
          ProfileUpdateDto(
            username: _usernameController.text.trim(),
            displayName: _displayNameController.text.trim(),
            address: profileData['address'],
            affiliationType: profileData['affiliation_type'],
            orgName: profileData['organization_name'],
            orgLocation: profileData['organization_location'],
            orgRole: profileData['organization_role'],
            about: profileData['about'],
            isProfilePublic: _isProfilePublic,
            openToChat: _openToChat,
            // Do not pass or modify subscriptionTier in general profile updates
            onboardingCompleted: true,
            timezone: detectedTimezone,
          ),
        );
      }

      // Timezone Auto-Detection previously done before saving

      AppSnackbar.hideLoading();

      if (success && mounted) {
        final currentUid =
            SupabaseService().currentUserId ??
            AuthNavigationHelper.activeUserIdOrCached;
        if (currentUid != null && currentUid.isNotEmpty) {
          AuthNavigationHelper.saveLoginSession(
            currentUid,
            onboardingCompleted: true,
          ).ignore();
          SharedPreferences.getInstance().then((prefs) {
            prefs.setBool('onboarding_completed_$currentUid', true);
          }).ignore();
        }

        HapticFeedback.mediumImpact();
        AppSnackbar.success(
          _isEditMode ? 'Profile updated! ✨' : 'Welcome aboard! 🎉',
        );

        if (widget.onComplete != null) {
          final settingsProvider = context.read<SettingsProvider>();
          await settingsProvider.setNavigationBarType(
            NavigationBarType.personal,
          );
          if (!mounted) return;
          widget.onComplete!();
        } else if (_isEditMode) {
          if (context.canPop()) {
            context.pop();
          } else {
            context.goNamed('personalNav');
          }
        } else {
          // First time signup / onboarding completion: Always set and navigate to Personal Nav
          final settingsProvider = context.read<SettingsProvider>();
          await settingsProvider.setNavigationBarType(
            NavigationBarType.personal,
          );
          if (!mounted) return;
          context.goNamed('personalNav');
        }
      }
    } catch (e, s) {
      logE('Failed to save profile', error: e, stackTrace: s);
      AppSnackbar.hideLoading();
      AppSnackbar.error(
        'Failed to save profile',
        description: 'Profile setup could not be completed. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // ============================================================
  // IMAGE PICKER
  // ============================================================

  Future<void> _pickImage() async {
    try {
      final XFile? image = await EnhancedMediaPicker.pickMedia(
        context,
        config: const MediaPickerConfig(
          bucket: MediaBucket.userAvatars,
          allowVideo: false,
          allowImage: true,
          allowCamera: true,
          allowGallery: true,
          autoCompress: true,
          imageQuality: 85,
        ),
      );

      if (image != null) {
        final file = File(image.path);
        if (await file.exists() && mounted) {
          setState(() => _selectedImage = image);
          HapticFeedback.lightImpact();
          AppSnackbar.success('Photo selected!');
        }
      }
    } catch (e) {
      logE('Failed to pick image', error: e);
      AppSnackbar.error('Failed to select photo');
    }
  }

  void _removeImage() {
    setState(() {
      _selectedImage = null;
      _existingImageUrl = null;
    });
    HapticFeedback.lightImpact();
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: _isEditMode,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isCreateMode) {
          _showExitConfirmation();
        }
      },
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: _buildAppBar(theme),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              // Content
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (index) {
                    setState(() => _currentStep = index);
                  },
                  children: _buildStepPages(),
                ),
              ),

              // Bottom Navigation
              _buildBottomNavigation(theme),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // APP BAR
  // ============================================================

  PreferredSizeWidget _buildAppBar(ThemeData theme) {
    return AppBar(
      backgroundColor: theme.appBarTheme.backgroundColor,
      foregroundColor: theme.appBarTheme.foregroundColor,
      elevation: 0,
      scrolledUnderElevation: 2,
      surfaceTintColor: theme.colorScheme.primary,
      centerTitle: true,
      leading: IconButton(
        onPressed: _previousStep,
        icon: Icon(
          _isFirstStep ? Icons.close_rounded : Icons.arrow_back_rounded,
        ),
        tooltip: _isFirstStep ? 'Exit' : 'Back',
      ),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _steps[_currentStep].title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              fontSize: 17,
              letterSpacing: -0.2,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 1),
          Text(
            _steps[_currentStep].subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              fontSize: 12,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
      actions: [
        Center(
          child: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Text(
                '${_currentStep + 1}/${_steps.length}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(3.5),
        child: AnimatedBuilder(
          animation: _progressAnimation,
          builder: (context, child) {
            return FuturisticLinearLoadingIndicator(
              value: _progressAnimation.value,
              minHeight: 3.5,
              backgroundColor: theme.colorScheme.outlineVariant.withValues(
                alpha: 0.15,
              ),
              color: theme.colorScheme.primary,
            );
          },
        ),
      ),
    );
  }

  // ============================================================
  // STEP PAGES
  // ============================================================

  List<Widget> _buildStepPages() {
    if (_isCreateMode) {
      return [
        _buildWelcomeStep(),
        _buildBasicInfoStep(),
        _buildProfilePictureStep(),
        _buildAboutStep(),
        _buildSettingsStep(),
      ];
    } else {
      return [
        _buildBasicInfoStep(),
        _buildProfilePictureStep(),
        _buildAboutStep(),
        _buildSettingsStep(),
      ];
    }
  }

  // ============================================================
  // STEP 1: WELCOME (Create mode only)
  // ============================================================

  Widget _buildWelcomeStep() {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 40),

          // Animated icon (respects reduced motion)
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.maybeDisableAnimationsOf(context) == true
                ? Duration.zero
                : const Duration(milliseconds: 800),
            curve: Curves.elasticOut,
            builder: (context, value, child) {
              return Transform.scale(scale: value, child: child);
            },
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    theme.colorScheme.primary,
                    theme.colorScheme.secondary,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.4),
                    blurRadius: 30,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: const Icon(
                Icons.waving_hand_rounded,
                size: 70,
                color: Colors.white,
              ),
            ),
          ),

          const SizedBox(height: 40),

          Text(
            'Welcome to Time Chart!',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 16),

          Text(
            'Let\'s set up your profile in a few quick steps. '
            'This will help you connect with others and get the most out of the app.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.6,
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 48),

          // Features
          FeatureItem(
            icon: Icons.groups_rounded,
            title: 'Connect',
            description: 'Find and connect with people in your organization',
            iconColor: theme.colorScheme.primary,
          ),
          const SizedBox(height: 16),
          FeatureItem(
            icon: Icons.trending_up_rounded,
            title: 'Grow',
            description: 'Track your goals and compete with others',
            iconColor: theme.colorScheme.secondary,
          ),
          const SizedBox(height: 16),
          FeatureItem(
            icon: Icons.shield_rounded,
            title: 'Private',
            description: 'Your data is secure and always under your control',
            iconColor: theme.colorScheme.tertiary,
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ============================================================
  // STEP 2: BASIC INFO
  // ============================================================

  Widget _buildBasicInfoStep() {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),

            // Section: Personal
            const SectionHeader(
              title: 'Personal Information',
              subtitle: 'Required fields are marked with *',
            ),
            const SizedBox(height: 20),

            // Display Name
            CustomTextField.singleline(
              controller: _displayNameController,
              label: 'Display Name',
              hint: 'Your Name or Nickname',
              prefixIcon: Icons.badge_rounded,
              required: true,
              maxLength: ProfileConstants.maxDisplayNameLength,
            ),

            const SizedBox(height: 20),

            // Username (with Instagram-style real-time check & suggestions)
            CustomTextField(
              controller: _usernameController,
              label: 'Username',
              hint: 'your_username',
              prefixIcon: Icons.alternate_email_rounded,
              required: true,
              maxLength: ProfileConstants.maxUsernameLength,
              helperText: _usernameFeedbackText == null
                  ? 'Letters, numbers, and underscores only'
                  : null,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_]')),
              ],
              suffix: _buildUsernameSuffix(theme),
            ),

            if (_usernameFeedbackText != null) ...[
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Row(
                  children: [
                    Icon(
                      _isUsernameAvailable == true
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      size: 14,
                      color: _isUsernameAvailable == true
                          ? const Color(0xFF10B981)
                          : const Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _usernameFeedbackText!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _isUsernameAvailable == true
                            ? const Color(0xFF10B981)
                            : const Color(0xFFEF4444),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (_usernameSuggestions.isNotEmpty) ...[
              _buildUsernameSuggestionsWidget(theme),
            ],

            const SizedBox(height: 20),

            // Address / Location
            CustomTextField(
              controller: _addressController,
              label: 'Location',
              hint: 'City, State, Country or pin on map',
              prefixIcon: Icons.location_on_rounded,
              suffixIcon: Icons.map_rounded,
              onSuffixIconTap: () => _pickLocationOnMap(forOrganization: false),
              maxLines: 2,
              minLines: 1,
              maxLength: ProfileConstants.maxAddressLength,
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _pickLocationOnMap(forOrganization: false),
                icon: Icon(
                  Icons.pin_drop_rounded,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                label: Text(
                  'Pin on Live Map',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Section: Work & Affiliation
            const SectionHeader(
              title: 'Work & Affiliation',
              subtitle: 'Select your status and organizational affiliation',
            ),
            const SizedBox(height: 16),

            // Affiliation Choice Chips
            _buildAffiliationSelector(theme),
            const SizedBox(height: 20),

            // Dynamic fields based on affiliation
            ..._buildAffiliationFields(theme),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  /// Builds the modern affiliation type selector chips
  Widget _buildAffiliationSelector(ThemeData theme) {
    final types = [
      (
        code: 'organization',
        label: 'Company / School',
        icon: Icons.business_rounded,
      ),
      (
        code: 'freelance',
        label: 'Freelancer',
        icon: Icons.work_outline_rounded,
      ),
      (
        code: 'creator',
        label: 'Solo Creator',
        icon: Icons.rocket_launch_rounded,
      ),
      (code: 'student', label: 'Student', icon: Icons.school_rounded),
      (
        code: 'individual',
        label: 'Independent / Personal',
        icon: Icons.person_outline_rounded,
      ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: types.map((item) {
        final isSelected = _affiliationType == item.code;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              setState(() {
                _affiliationType = item.code;
              });
            },
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? theme.colorScheme.primary.withValues(alpha: 0.12)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.35,
                      ),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                  width: isSelected ? 1.5 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.icon,
                    size: 16,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  /// Helper to render the location field with map pin button
  Widget _buildOrgLocationField(
    ThemeData theme, {
    required String label,
    required String hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CustomTextField(
          controller: _orgLocationController,
          label: label,
          hint: hint,
          prefixIcon: Icons.location_on_rounded,
          suffixIcon: Icons.map_rounded,
          onSuffixIconTap: () => _pickLocationOnMap(forOrganization: true),
          maxLines: 1,
          maxLength: ProfileConstants.maxOrgLocationLength,
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _pickLocationOnMap(forOrganization: true),
            icon: Icon(
              Icons.pin_drop_rounded,
              size: 16,
              color: theme.colorScheme.primary,
            ),
            label: Text(
              'Pin on Live Map',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            ),
          ),
        ),
      ],
    );
  }

  /// Builds context-aware affiliation fields
  List<Widget> _buildAffiliationFields(ThemeData theme) {
    switch (_affiliationType) {
      case 'individual':
        return [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: theme.colorScheme.primary,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Independent & Personal Profile',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'You are setting up an individual profile without any corporate affiliation. No organization name or campus location is required for 100% profile completion.',
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          CustomTextField.singleline(
            controller: _orgRoleController,
            label: 'Headline or Primary Focus (Optional)',
            hint:
                'e.g. Tech Enthusiast, Lifelong Learner, Productivity Hacker...',
            prefixIcon: Icons.tag_rounded,
            maxLength: ProfileConstants.maxOrgRoleLength,
          ),
        ];

      case 'freelance':
        return [
          CustomTextField.singleline(
            controller: _orgRoleController,
            label: 'Professional Role / Specialty',
            hint: 'e.g. Senior Mobile Engineer, UI/UX Designer, Consultant...',
            prefixIcon: Icons.badge_rounded,
            maxLength: ProfileConstants.maxOrgRoleLength,
          ),
          const SizedBox(height: 16),
          CustomTextField.singleline(
            controller: _orgNameController,
            label: 'Studio or Agency Name (Optional)',
            hint: 'e.g. Solo Studio, Acme Digital, or leave blank...',
            prefixIcon: Icons.work_outline_rounded,
            maxLength: ProfileConstants.maxOrgNameLength,
          ),
          const SizedBox(height: 16),
          _buildOrgLocationField(
            theme,
            label: 'Base Location or Remote',
            hint: 'e.g. Remote, Berlin, or pin on map',
          ),
        ];

      case 'creator':
        return [
          CustomTextField.singleline(
            controller: _orgRoleController,
            label: 'Creator Role / Focus',
            hint: 'e.g. Solo Founder, Indie Hacker, Podcaster, Artist...',
            prefixIcon: Icons.rocket_launch_rounded,
            maxLength: ProfileConstants.maxOrgRoleLength,
          ),
          const SizedBox(height: 16),
          CustomTextField.singleline(
            controller: _orgNameController,
            label: 'Project or Brand Name (Optional)',
            hint: 'e.g. TimeForge, TechCast, or leave blank...',
            prefixIcon: Icons.auto_awesome_rounded,
            maxLength: ProfileConstants.maxOrgNameLength,
          ),
          const SizedBox(height: 16),
          _buildOrgLocationField(
            theme,
            label: 'Base Location (Optional)',
            hint: 'e.g. Remote or pin on map',
          ),
        ];

      case 'student':
        return [
          CustomTextField.singleline(
            controller: _orgRoleController,
            label: 'Field of Study / Academic Role',
            hint: 'e.g. CS Student, PhD Candidate, Self-Taught Developer...',
            prefixIcon: Icons.school_rounded,
            maxLength: ProfileConstants.maxOrgRoleLength,
          ),
          const SizedBox(height: 16),
          CustomTextField.singleline(
            controller: _orgNameController,
            label: 'University, School, or Academy',
            hint: 'e.g. Stanford University, MIT, Coursera, Self-Taught...',
            prefixIcon: Icons.account_balance_rounded,
            maxLength: ProfileConstants.maxOrgNameLength,
          ),
          const SizedBox(height: 16),
          _buildOrgLocationField(
            theme,
            label: 'Campus or City Location',
            hint: 'e.g. Cambridge, MA or pin on map',
          ),
        ];

      case 'organization':
      default:
        return [
          CustomTextField.singleline(
            controller: _orgNameController,
            label: 'Organization Name',
            hint: 'Company, Enterprise, Institution...',
            prefixIcon: Icons.business_rounded,
            maxLength: ProfileConstants.maxOrgNameLength,
          ),
          const SizedBox(height: 16),
          _buildOrgLocationField(
            theme,
            label: 'Organization Location',
            hint: 'City, Country or pin on map',
          ),
          const SizedBox(height: 16),
          CustomTextField.singleline(
            controller: _orgRoleController,
            label: 'Your Role / Job Title',
            hint: 'e.g. Software Engineer, Product Manager, Lead...',
            prefixIcon: Icons.badge_rounded,
            maxLength: ProfileConstants.maxOrgRoleLength,
          ),
        ];
    }
  }

  // ============================================================
  // STEP 3: PROFILE PICTURE
  // ============================================================

  Widget _buildProfilePictureStep() {
    final theme = Theme.of(context);
    final hasImage =
        _selectedImage != null ||
        (_existingImageUrl != null && _existingImageUrl!.isNotEmpty);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 40),

          Text(
            'Add a profile picture',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Help others recognize you',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 48),

          // Avatar Preview
          GestureDetector(
            onTap: _pickImage,
            child: ProfileAvatar(
              imageUrl: _selectedImage?.path ?? _existingImageUrl,
              fallbackText: _usernameController.text,
              size: 180,
              showEditButton: true,
              onEditTap: _pickImage,
              borderWidth: 4,
            ),
          ),

          const SizedBox(height: 32),

          // Action Buttons
          if (hasImage)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _pickImage,
                      icon: const Icon(
                        Icons.add_photo_alternate_rounded,
                        size: 18,
                      ),
                      label: const Text(
                        'Change Photo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _removeImage,
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text(
                        'Remove',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        side: BorderSide(color: theme.colorScheme.error),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: _pickImage,
              icon: const Icon(Icons.add_photo_alternate_rounded),
              label: const Text('Upload Photo'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
              ),
            ),

          const SizedBox(height: 24),

          // Skip hint
          if (!hasImage)
            Text(
              'You can skip this step and add a photo later',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ============================================================
  // STEP 4: ABOUT
  // ============================================================

  Widget _buildAboutStep() {
    Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),

          const SectionHeader(
            title: 'About You',
            subtitle: 'Tell us a little bit about yourself.',
          ),
          const SizedBox(height: 24),

          CustomTextField.multiline(
            controller: _aboutController,
            label: 'About Me',
            hint: 'Write a short bio...',
            prefixIcon: Icons.help_outline_rounded,
            maxLines: 5,
            maxLength: 500,
          ),

          const SizedBox(height: 40),
        ],
      ),
    );
  }
  // ============================================================
  // STEP 5: SETTINGS
  // ============================================================

  Widget _buildSettingsStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),

          // Privacy Section
          SectionHeader(
            title: 'Privacy',
            subtitle: 'Control your profile visibility',
          ),
          const SizedBox(height: 16),

          ToggleCard(
            title: 'Public Profile',
            description: _isProfilePublic
                ? 'Anyone can view your profile'
                : 'Only you can see your profile',
            icon: _isProfilePublic ? Icons.public_rounded : Icons.lock_rounded,
            value: _isProfilePublic,
            onChanged: (value) {
              setState(() => _isProfilePublic = value);
              HapticFeedback.selectionClick();
            },
          ),

          const SizedBox(height: 16),

          ToggleCard(
            title: 'Open to Chat',
            description: _openToChat
                ? 'Allow others to start a chat with you'
                : 'Direct messages are disabled',
            icon: _openToChat
                ? Icons.chat_rounded
                : Icons.chat_bubble_outline_rounded,
            value: _openToChat,
            onChanged: (value) {
              setState(() => _openToChat = value);
              HapticFeedback.selectionClick();
            },
          ),

          const SizedBox(height: 32),

          // Subscription Section
          SectionHeader(
            title: 'Subscription',
            subtitle: 'Choose your plan (can upgrade later)',
          ),
          const SizedBox(height: 16),

          _buildSubscriptionPlanSelector(Theme.of(context)),

          const SizedBox(height: 32),

          // Referral Code Section (create mode only)
          if (_isCreateMode) ...[
            SectionHeader(
              title: 'Referral Code',
              subtitle: 'Got an invite from a friend? Enter their code.',
            ),
            const SizedBox(height: 16),

            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: Theme.of(context).colorScheme.surface,
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.primary.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark
                          ? 0.15
                          : 0.07,
                    ),
                    Theme.of(context).colorScheme.secondary.withValues(
                      alpha: Theme.of(context).brightness == Brightness.dark
                          ? 0.08
                          : 0.03,
                    ),
                  ],
                ),
                border: Border.all(
                  color: Theme.of(context).colorScheme.primary.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? 0.4
                        : 0.22,
                  ),
                  width: 1.2,
                ),
              ),
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Icon(
                          Icons.redeem_rounded,
                          color: Theme.of(context).colorScheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Have a friend\'s code?',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Your friend gets rewarded when you join!',
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Code input
                  CustomTextField.singleline(
                    controller: _referralCodeController,
                    label: 'Referral Code',
                    hint: 'e.g. K7M2X9 (6-character code)',
                    prefixIcon: Icons.tag_rounded,
                    maxLength: 12,
                    helperText:
                        'Optional — enter your friend\'s 6-character referral code',
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                    ],
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildSubscriptionPlanSelector(ThemeData theme) {
    final allPlans = PlanCardData.getAllPlans();
    final currentPlan = allPlans.firstWhere(
      (p) => p.id == _subscriptionTier,
      orElse: () => allPlans.first,
    );
    final isDark = theme.brightness == Brightness.dark;
    final isFreePlan = currentPlan.id == 'free';

    // Theme-Harmonized Styling (dynamically adapts in Light & Dark mode)
    final cardGradient = isDark
        ? LinearGradient(
            colors: currentPlan.gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          )
        : (isFreePlan
              ? LinearGradient(
                  colors: [
                    theme.colorScheme.primary.withValues(alpha: 0.08),
                    theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.85,
                    ),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : LinearGradient(
                  colors: currentPlan.gradientColors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ));

    final cardBorder = isDark
        ? currentPlan.accentColor.withValues(alpha: 0.6)
        : (isFreePlan
              ? theme.colorScheme.primary.withValues(alpha: 0.25)
              : currentPlan.accentColor.withValues(alpha: 0.5));

    final titleColor = isDark
        ? Colors.white
        : (isFreePlan ? theme.colorScheme.onSurface : Colors.white);

    final descColor = isDark
        ? Colors.white.withValues(alpha: 0.9)
        : (isFreePlan
              ? theme.colorScheme.onSurfaceVariant
              : Colors.white.withValues(alpha: 0.9));

    final badgeBg = isDark
        ? currentPlan.accentColor.withValues(alpha: 0.2)
        : (isFreePlan
              ? theme.colorScheme.primary.withValues(alpha: 0.12)
              : currentPlan.accentColor.withValues(alpha: 0.2));

    final badgeBorder = isDark
        ? currentPlan.accentColor.withValues(alpha: 0.5)
        : (isFreePlan
              ? theme.colorScheme.primary.withValues(alpha: 0.3)
              : currentPlan.accentColor.withValues(alpha: 0.5));

    final badgeTextColor = isDark
        ? currentPlan.accentColor
        : (isFreePlan ? theme.colorScheme.primary : currentPlan.accentColor);

    final priceColor = isDark
        ? currentPlan.accentColor
        : (isFreePlan ? theme.colorScheme.primary : currentPlan.accentColor);

    return Column(
      children: [
        // Current Selected Plan Preview Card
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: cardGradient,
            border: Border.all(color: cardBorder, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? currentPlan.gradientColors.first.withValues(alpha: 0.35)
                    : theme.colorScheme.primary.withValues(alpha: 0.08),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: badgeBorder),
                    ),
                    child: Text(
                      currentPlan.badgeText,
                      style: TextStyle(
                        color: badgeTextColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  Icon(currentPlan.icon, color: badgeTextColor, size: 26),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      currentPlan.title,
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      currentPlan.priceText,
                      style: TextStyle(
                        color: priceColor,
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                currentPlan.description,
                style: TextStyle(
                  color: descColor,
                  fontSize: 14.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        // Button to open 3D Card Carousel
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: () async {
              await Plan3dCardCarouselDialog.show(
                context,
                currentTier: _subscriptionTier,
              );
              if (mounted) {
                // Refresh authoritative profile to pick up any verified subscription
                await context.read<ProfileProvider>().loadMyProfile(
                  forceRefresh: true,
                );
                if (mounted) {
                  final activeTier = context
                      .read<ProfileProvider>()
                      .subscriptionTier;
                  setState(() => _subscriptionTier = activeTier);
                }
              }
            },
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: theme.colorScheme.primary, width: 1.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              backgroundColor: theme.colorScheme.primary.withValues(
                alpha: 0.08,
              ),
            ),
            icon: Icon(
              Icons.auto_awesome,
              size: 20,
              color: theme.colorScheme.primary,
            ),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Explore All Plans & Passes',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // BOTTOM NAVIGATION
  // ============================================================

  Widget _buildBottomNavigation(ThemeData theme) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          // Step Indicators
          Expanded(
            child: Row(
              children: List.generate(_steps.length, (index) {
                final isActive = index == _currentStep;
                final isCompleted = index < _currentStep;

                return Expanded(
                  child: GestureDetector(
                    onTap: isCompleted ? () => _goToStep(index) : null,
                    child: Container(
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: isActive
                            ? theme.colorScheme.primary
                            : isCompleted
                            ? theme.colorScheme.primary.withValues(alpha: 0.4)
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),

          const SizedBox(width: 14),

          // Next/Complete Button
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            child: ElevatedButton(
              onPressed: (_isLoading || _isSaving) ? null : _nextStep,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                backgroundColor: _isLastStep ? theme.colorScheme.primary : null,
              ),
              child: _isSaving
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: FuturisticLoadingIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _nextButtonText,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          if (!_isLastStep) ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded, size: 20),
                          ],
                          if (_isLastStep) ...[
                            const SizedBox(width: 8),
                            const Icon(Icons.check_rounded, size: 20),
                          ],
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// ONBOARDING STEP DATA CLASS
// ============================================================

class _OnboardingStep {
  final String title;
  final String subtitle;
  final IconData icon;

  const _OnboardingStep({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

// ============================================================
// EXTENSION FOR EASY NAVIGATION
// ============================================================

extension ProfileOnboardingNavigation on BuildContext {
  /// Navigate to profile creation
  void goToProfileCreate({VoidCallback? onComplete}) {
    if (onComplete == null) {
      goNamed('profileCreate');
      return;
    }
    Navigator.of(this).push(
      MaterialPageRoute(
        builder: (_) => ProfileOnboardingScreen.create(onComplete: onComplete),
      ),
    );
  }

  /// Navigate to profile editing
  void goToProfileEdit({
    required UserProfile profile,
    int initialStep = 0,
    VoidCallback? onComplete,
  }) {
    if (onComplete == null && initialStep == 0) {
      pushNamed('profileEdit', extra: profile);
      return;
    }
    Navigator.of(this).push(
      MaterialPageRoute(
        builder: (_) => ProfileOnboardingScreen.edit(
          profile: profile,
          initialStep: initialStep,
          onComplete: onComplete,
        ),
      ),
    );
  }
}
