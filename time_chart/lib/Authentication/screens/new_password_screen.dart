// ============================================================
// FILE: lib/Authentication/screens/new_password_screen.dart
// Screen shown after user taps the reset link in their email
// ============================================================

import 'dart:async';

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/logger.dart';
import '../provider/auth_provider.dart';

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key});

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleUpdatePassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // User is already authenticated via the recovery session.
      // Call updateUser with the new password.
      final response = await Supabase.instance.client.auth
          .updateUser(
            UserAttributes(password: _passwordController.text.trim()),
          )
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => throw const AuthException(
              'Request timed out. Please check your internet connection and try again.',
              statusCode: '408',
            ),
          );

      if (response.user != null) {
        logI('Password updated successfully for: ${response.user!.id}');

        if (mounted) {
          AppSnackbar.success(
            'Password updated!',
            description: 'Please sign in with your new password.',
          );

          // Sign out the recovery session via AuthProvider
          try {
            await context.read<AuthProvider>().signOut();
          } catch (_) {
            await Supabase.instance.client.auth.signOut();
          }

          // Navigate back to sign in screen
          if (mounted) {
            context.goNamed('signIn');
          }
        }
      }
    } on AuthException catch (e) {
      logE('Password update failed', error: e);
      if (mounted) {
        AppSnackbar.error(
          'Update Failed',
          description: e.message.contains('expired')
              ? 'Reset link expired. Please request a new one.'
              : e.message,
        );
      }
    } catch (e) {
      logE('Unexpected error updating password', error: e);
      if (mounted) {
        AppSnackbar.error(
          'Something went wrong',
          description: 'Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Reset Password'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Premium Lock Icon
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withValues(
                        alpha: 0.2,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.2),
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      Icons.lock_reset_rounded,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 32),

                  Text(
                    'Create New Password',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your new password must be at least 6 characters.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 40),

                  // New Password Field
                  CustomTextField.password(
                    controller: _passwordController,
                    label: 'New Password',
                    hint: 'Enter your new password',
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Password is required';
                      }
                      if (value.trim().length < 6) {
                        return 'Password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Confirm Password Field
                  CustomTextField.password(
                    controller: _confirmController,
                    label: 'Confirm New Password',
                    hint: 'Confirm your new password',
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please confirm your password';
                      }
                      if (value != _passwordController.text) {
                        return 'Passwords do not match';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 32),

                  // Action Button
                  ElevatedButton(
                    onPressed: _isLoading ? null : _handleUpdatePassword,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 0,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: FuturisticLoadingIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Update Password',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                  const SizedBox(height: 24),

                  // Back to Sign In Link
                  TextButton(
                    onPressed: () => context.goNamed('signIn'),
                    child: const Text('Back to Sign In'),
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
