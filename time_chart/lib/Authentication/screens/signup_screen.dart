// ============================================================
// FILE: lib/Authentication/screens/signup_screen.dart
// Professional Sign-Up Screen
// ============================================================

import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/logger.dart';
import '../widgets/auth_navigation_helper.dart';
import '../../user_settings/providers/settings_provider.dart';
import '../../core/Mode/navigation_bar_type.dart';
import '../provider/auth_provider.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _snackbar = SnackbarService();

  bool _agreedToTerms = false;
  late AnimationController _animController;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    if (WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations) {
      _animController.value = 1.0;
    } else {
      _animController.forward();
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    if (!_formKey.currentState!.validate()) return;

    if (!_agreedToTerms) {
      _snackbar.showWarning('Please agree to Terms & Conditions');
      return;
    }

    final authProvider = context.read<AuthProvider>();

    _snackbar.showLoading('Creating account...');

    final user = await authProvider.signUp(
      email: _emailController.text.trim(),
      password: _passwordController.text,
      username: _usernameController.text.trim(),
    );

    _snackbar.hideLoading();

    if (user == null) {
      if (mounted) {
        _snackbar.showError('Sign up failed', description: authProvider.error);
      }
      return;
    }

    if (!mounted) return;

    // ── Check if a session was created (Supabase email-confirm is OFF) ────────
    final activeSession = Supabase.instance.client.auth.currentSession;
    if (activeSession != null) {
      // First time signup: Set default navigation bar to Personal
      context.read<SettingsProvider>().setNavigationBarType(
        NavigationBarType.personal,
      );
      // Session active → go straight to onboarding
      logI('Signup: active session found → profileCreate');
      context.goNamed(
        'profileCreate',
        extra: {
          'userId': user.id,
          'email': user.email ?? _emailController.text.trim(),
          'initialStep': 0,
        },
      );
      return;
    }

    // ── No session yet: try auto sign-in (Supabase auto-confirm trigger) ─────
    _snackbar.showLoading('Signing you in...');
    final loggedInUser = await authProvider.signIn(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );
    _snackbar.hideLoading();

    if (!mounted) return;

    if (loggedInUser != null) {
      // First time signup: Set default navigation bar to Personal
      context.read<SettingsProvider>().setNavigationBarType(
        NavigationBarType.personal,
      );
      logI('Signup: auto sign-in succeeded → profileCreate');
      context.goNamed(
        'profileCreate',
        extra: {
          'userId': loggedInUser.id,
          'email': loggedInUser.email ?? _emailController.text.trim(),
          'initialStep': 0,
        },
      );
    } else {
      // Email confirmation is required — show dialog
      _showEmailConfirmationDialog(context, _emailController.text.trim());
    }
  }

  void _showEmailConfirmationDialog(BuildContext context, String email) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(
              Icons.mark_email_read_rounded,
              color: Colors.blueAccent,
              size: 28,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text('Verify Your Email', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        content: Text(
          'We have sent a confirmation email to $email.\n\nPlease check your inbox (or spam folder) to activate your account before signing in.\n\nTip: You can disable "Confirm email" in Supabase to allow instant signup without verification.',
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () {
              if (Navigator.canPop(ctx)) Navigator.pop(ctx);
              if (!context.mounted) return;
              if (context.canPop()) {
                context.pop();
              } else {
                context.goNamed('signIn');
              }
            },
            child: const Text('Go to Sign In'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleGoogleSignUp() async {
    final authProvider = context.read<AuthProvider>();

    _snackbar.showLoading('Connecting with Google...');

    final user = await authProvider.signInWithGoogle();

    _snackbar.hideLoading();

    if (!mounted) return;

    if (user == null) {
      if (authProvider.error != null) {
        _snackbar.showError(
          'Google sign-up failed',
          description: authProvider.error,
        );
      }
      return;
    }

    // Google sign-up: checkProfileAndNavigate handles whether this is a new
    // user (→ onboarding) or a returning user (→ main nav) based on the
    // onboardingCompleted flag in their profile.
    await AuthNavigationHelper.checkProfileAndNavigate(
      context,
      showFeedback: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.goNamed('signIn');
            }
          },
        ),
        title: const Text('Create Account'),
      ),
      body: SafeArea(
        child: FadeTransition(
          opacity: _animController,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Text(
                    'Join Time Chart',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Create your account to get started',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Username
                  CustomTextField(
                    controller: _usernameController,
                    label: 'Username',
                    hint: 'abhimanyu_01',
                    prefixIcon: Icons.person_outline,
                    textCapitalization: TextCapitalization.none,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return 'Username is required';
                      if (trimmed.length < 3 || trimmed.length > 30) {
                        return 'Username must be 3 to 30 characters';
                      }
                      if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(trimmed)) {
                        return 'Use only letters, numbers, and underscores';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  // Email
                  CustomTextField.email(
                    controller: _emailController,
                    required: true,
                    validator: (value) {
                      if (value?.isEmpty ?? true) return 'Email is required';
                      if (!AuthProvider.isValidEmail(value!)) {
                        return 'Invalid email format';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 16),

                  // Password field
                  CustomTextField.password(
                    controller: _passwordController,
                    required: true,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Password is required';
                      }
                      if (!AuthProvider.validatePassword(value)) {
                        return 'Password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Confirm Password
                  CustomTextField.password(
                    controller: _confirmPasswordController,
                    label: 'Confirm Password',
                    required: true,
                    validator: (value) {
                      if (value != _passwordController.text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 24),

                  // Terms & Conditions
                  CheckboxListTile(
                    value: _agreedToTerms,
                    onChanged: (value) =>
                        setState(() => _agreedToTerms = value ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: Wrap(
                      children: [
                        const Text('I agree to the '),
                        GestureDetector(
                          onTap: () =>
                              context.pushNamed('termsAndConditionsScreen'),
                          child: Text(
                            'Terms & Conditions',
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Sign Up Button
                  Consumer<AuthProvider>(
                    builder: (context, auth, child) {
                      return ElevatedButton(
                        onPressed: auth.isAuthenticating ? null : _handleSignUp,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: auth.isAuthenticating
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: FuturisticLoadingIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Create Account'),
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  // Divider
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'OR',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Google Sign-Up Button
                  Consumer<AuthProvider>(
                    builder: (context, auth, child) {
                      return OutlinedButton.icon(
                        onPressed: auth.isAuthenticating
                            ? null
                            : _handleGoogleSignUp,
                        icon: Image.asset(
                          'assets/images/google_logo.png',
                          height: 24,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.g_mobiledata),
                        ),
                        label: const Text('Continue with Google'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 32),

                  // Sign In Link
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Already have an account? ',
                        style: theme.textTheme.bodyMedium,
                      ),
                      TextButton(
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.goNamed('signIn');
                          }
                        },
                        child: const Text('Sign In'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
