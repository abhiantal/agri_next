// ==============================================================================
// FILE: lib/features/calling/services/call_permission_service.dart
// PURPOSE: Hardware Permission Guards with Dialog Prompts & Voice Fallback
// ==============================================================================

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class CallPermissionService {
  static final CallPermissionService _instance =
      CallPermissionService._internal();
  factory CallPermissionService() => _instance;
  CallPermissionService._internal();

  /// Check mic & camera permissions before initiating or answering a call
  /// Returns `true` if call can proceed, or `false` if blocked
  Future<bool> checkPermissions({
    required BuildContext context,
    required bool isVideo,
    required VoidCallback onProceedAsVoice,
  }) async {
    // 1. Microphone check
    try {
      final micStatus = await Permission.microphone.status;
      if (!micStatus.isGranted) {
        final req = await Permission.microphone.request();
        if (!req.isGranted) {
          if (context.mounted) {
            _showPermissionDialog(
              context: context,
              title: 'Microphone Permission Required',
              content:
                  'Time Chart needs microphone access to connect your call. Please enable it in Settings.',
            );
          }
          return false;
        }
      }

      // 2. Camera check (if video call)
      if (isVideo) {
        final camStatus = await Permission.camera.status;
        if (!camStatus.isGranted) {
          final req = await Permission.camera.request();
          if (!req.isGranted) {
            if (context.mounted) {
              _showVideoFallbackDialog(
                context: context,
                onProceedAsVoice: onProceedAsVoice,
              );
            }
            return false;
          }
        }
      }

      return true;
    } catch (_) {
      return false;
    }
  }

  void _showPermissionDialog({
    required BuildContext context,
    required String title,
    required String content,
  }) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          backgroundColor: colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            title,
            style: TextStyle(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            content,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                openAppSettings();
              },
              child: const Text(
                'Open Settings',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showVideoFallbackDialog({
    required BuildContext context,
    required VoidCallback onProceedAsVoice,
  }) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          backgroundColor: colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Camera Access Denied',
            style: TextStyle(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            'Camera access is required for video calling. Would you like to continue as a voice call instead?',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Cancel',
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                openAppSettings();
              },
              child: Text(
                'Settings',
                style: TextStyle(color: colorScheme.primary),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                onProceedAsVoice();
              },
              child: const Text(
                'Continue as Voice',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );
  }
}
