// ==============================================================================
// FILE: lib/features/calling/services/call_permission_service.dart
// PURPOSE: Hardware Permission Guards with Dialog Prompts & Voice Fallback
// ==============================================================================

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class CallPermissionService {
  static final CallPermissionService _instance =
      CallPermissionService._internal();
  factory CallPermissionService() => _instance;
  CallPermissionService._internal();

  /// Check mic & camera permissions before initiating or answering a call.
  /// Returns `true` if call can proceed, or `false` if blocked (or if user
  /// opts for voice fallback via [onProceedAsVoice]).
  Future<bool> checkPermissions({
    required BuildContext context,
    required bool isVideo,
    required VoidCallback onProceedAsVoice,
  }) async {
    try {
      // 1. Microphone check
      final micStatus = await Permission.microphone.status;
      if (!micStatus.isGranted) {
        final req = await Permission.microphone.request();
        if (!req.isGranted) {
          if (context.mounted) {
            _showPermissionDialog(
              context: context,
              title: 'Microphone Permission Required',
              content: req.isPermanentlyDenied
                  ? 'Microphone access is permanently denied. Please enable it in App Settings to place or answer calls.'
                  : 'Time Chart needs microphone access to connect your call. Please allow microphone access.',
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
                isPermanentlyDenied: req.isPermanentlyDenied,
                onProceedAsVoice: onProceedAsVoice,
              );
            }
            return false;
          }
        }
      }

      // 3. Optional Bluetooth & Notification permissions on Android 12+/13+ (non-blocking)
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        try {
          final btStatus = await Permission.bluetoothConnect.status;
          if (!btStatus.isGranted && !btStatus.isPermanentlyDenied) {
            await Permission.bluetoothConnect.request();
          }
          final notifStatus = await Permission.notification.status;
          if (!notifStatus.isGranted && !notifStatus.isPermanentlyDenied) {
            await Permission.notification.request();
          }
        } catch (_) {}
      }

      return true;
    } on MissingPluginException {
      // Tests / desktop platforms without permission_handler native channel
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Headless permission request for CallKit / lock-screen / notification accept paths.
  /// Checks & requests needed permissions in a single batched pass to minimize answer latency.
  Future<bool> requestHeadlessPermissions({required bool isVideo}) async {
    try {
      final isAndroid =
          !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
      final statuses = await Future.wait<PermissionStatus>([
        Permission.microphone.status,
        if (isVideo)
          Permission.camera.status
        else
          Future.value(PermissionStatus.granted),
        if (isAndroid)
          Permission.bluetoothConnect.status
        else
          Future.value(PermissionStatus.granted),
      ]);

      final micStatus = statuses[0];
      final camStatus = statuses[1];
      final btStatus = statuses[2];

      final toRequest = <Permission>[
        if (!micStatus.isGranted) Permission.microphone,
        if (isVideo && !camStatus.isGranted) Permission.camera,
        if (isAndroid && !btStatus.isGranted && !btStatus.isPermanentlyDenied)
          Permission.bluetoothConnect,
      ];

      if (toRequest.isNotEmpty) {
        final results = await toRequest.request();
        final resolvedMic = results[Permission.microphone] ?? micStatus;
        if (!resolvedMic.isGranted) return false;
      } else if (!micStatus.isGranted) {
        return false;
      }

      return true;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Returns whether OS notifications (needed for Android CallKit alerts &
  /// native ringtone channel) are currently permitted.
  Future<bool> hasNotificationPermission() async {
    try {
      if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
        return true;
      }
      final status = await Permission.notification.status;
      return status.isGranted;
    } on MissingPluginException {
      return true;
    } catch (_) {
      return true;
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
    required bool isPermanentlyDenied,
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
            'Camera Access Required',
            style: TextStyle(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            isPermanentlyDenied
                ? 'Camera access is disabled in Settings. Enable camera access or continue as a voice call instead.'
                : 'Camera access is needed for video calling. Would you like to continue as a voice call instead?',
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
