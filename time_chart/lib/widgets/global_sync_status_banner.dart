// ============================================================
// FILE: lib/widgets/global_sync_status_banner.dart
// PURPOSE: Global, non-intrusive banner informing the user when the cloud
//          database (Supabase) is paused, offline, or experiencing outage.
// ============================================================

import 'dart:async';
import 'package:flutter/material.dart';
import '../services/powersync_service.dart';
import 'futuristic_loading_indicator.dart';

/// Global banner placed at the root of the app.
/// Listens to [PowerSyncService.syncStateNotifier] and slides down when
/// the cloud database is paused, offline, or needs attention.
///
/// Includes a 15-second grace period and proactive background auto-retry
/// to avoid bothering users during transient socket drops or brief reconnects.
class GlobalSyncStatusBanner extends StatefulWidget {
  const GlobalSyncStatusBanner({super.key});

  @override
  State<GlobalSyncStatusBanner> createState() => _GlobalSyncStatusBannerState();
}

class _GlobalSyncStatusBannerState extends State<GlobalSyncStatusBanner> {
  /// The error or restored state currently displayed on screen.
  /// If null, the banner is hidden.
  ServerSyncState? _visibleState;

  /// Holds the last valid state for rendering during smooth exit animations.
  ServerSyncState _renderedState = ServerSyncState.offline;

  /// Pending error state waiting through the grace period before showing UI.
  ServerSyncState? _pendingErrorState;

  /// Grace period timer (15s) to avoid flashing transient network/socket drops.
  Timer? _graceTimer;

  /// Proactive background auto-retry timer (attempts silent reconnection first).
  Timer? _autoRetryTimer;

  /// Set to true when user manually dismisses the banner via (X).
  bool _isDismissedForCurrentState = false;

  /// Indicates whether a manual retry is in flight.
  bool _isRetrying = false;

  /// Grace period duration: 15 seconds (within the 8-20s window).
  static const Duration _graceDuration = Duration(seconds: 15);

  /// Auto-retry delay: try solving the problem in the background after 4 seconds.
  static const Duration _autoRetryDelay = Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    PowerSyncService().syncStateNotifier.addListener(_onSyncStateChanged);

    final initial = PowerSyncService().currentSyncState;
    if (_isErrorState(initial)) {
      _scheduleGracePeriod(initial);
    }
  }

  @override
  void dispose() {
    PowerSyncService().syncStateNotifier.removeListener(_onSyncStateChanged);
    _graceTimer?.cancel();
    _autoRetryTimer?.cancel();
    super.dispose();
  }

  bool _isErrorState(ServerSyncState state) {
    return state == ServerSyncState.serverPaused ||
        state == ServerSyncState.offline ||
        state == ServerSyncState.authExpired;
  }

  void _onSyncStateChanged() {
    if (!mounted) return;
    final state = PowerSyncService().currentSyncState;

    if (_isErrorState(state)) {
      // If the banner is ALREADY visible, update immediately without a new grace delay
      if (_visibleState != null && _isErrorState(_visibleState!)) {
        if (_visibleState != state) {
          setState(() {
            _visibleState = state;
            _renderedState = state;
            _isDismissedForCurrentState = false;
          });
        }
        return;
      }

      // If banner is not visible, start/maintain the grace period + silent background retry
      _scheduleGracePeriod(state);
    } else if (state == ServerSyncState.restored) {
      // Cancel any pending grace timer
      _cancelGraceTimers();

      // Only show the green restored banner if the error banner was already visible to user
      if (_visibleState != null && _isErrorState(_visibleState!)) {
        setState(() {
          _visibleState = ServerSyncState.restored;
          _renderedState = ServerSyncState.restored;
          _isDismissedForCurrentState = false;
        });
      } else {
        // Recovered during grace period; no need to display anything to the user!
        if (_visibleState != null) {
          setState(() {
            _visibleState = null;
          });
        }
      }
    } else {
      // Synced or syncing
      _cancelGraceTimers();

      if (_visibleState != null) {
        setState(() {
          _visibleState = null;
          _isDismissedForCurrentState = false;
        });
      }
    }
  }

  void _scheduleGracePeriod(ServerSyncState errorState) {
    _pendingErrorState = errorState;

    // If grace timer is already running, don't restart it; just update pending state
    if (_graceTimer?.isActive ?? false) {
      return;
    }

    // 1. Silent background auto-retry: attempt to solve the problem before alarming user
    _autoRetryTimer?.cancel();
    _autoRetryTimer = Timer(_autoRetryDelay, () async {
      if (!mounted) return;
      if (_pendingErrorState != null) {
        try {
          await PowerSyncService().retryConnection();
        } catch (_) {
          // Silent retry failed; will show banner once grace timer elapses
        }
      }
    });

    // 2. Grace period: wait 15 seconds before surfacing the banner
    _graceTimer?.cancel();
    _graceTimer = Timer(_graceDuration, () {
      if (!mounted) return;
      if (_pendingErrorState != null) {
        setState(() {
          _visibleState = _pendingErrorState;
          _renderedState = _pendingErrorState!;
          _pendingErrorState = null;
          _isDismissedForCurrentState = false;
        });
      }
    });
  }

  void _cancelGraceTimers() {
    _graceTimer?.cancel();
    _graceTimer = null;
    _autoRetryTimer?.cancel();
    _autoRetryTimer = null;
    _pendingErrorState = null;
  }

  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);
    try {
      await PowerSyncService().retryConnection();
    } finally {
      if (mounted) {
        setState(() => _isRetrying = false);
      }
    }
  }

  void _showDetailsDialog(BuildContext context, ServerSyncState state) {
    final theme = Theme.of(context);
    final isServerPaused = state == ServerSyncState.serverPaused;
    final isAuthExpired = state == ServerSyncState.authExpired;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
          contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isServerPaused
                      ? Colors.amber.withValues(alpha: 0.15)
                      : isAuthExpired
                          ? Colors.red.withValues(alpha: 0.15)
                          : Colors.blueGrey.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isServerPaused
                      ? Icons.cloud_off_rounded
                      : isAuthExpired
                          ? Icons.lock_clock_rounded
                          : Icons.wifi_off_rounded,
                  color: isServerPaused
                      ? Colors.amber.shade800
                      : isAuthExpired
                          ? Colors.red.shade700
                          : Colors.blueGrey.shade700,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isServerPaused
                      ? 'Database Paused'
                      : isAuthExpired
                          ? 'Session Expired'
                          : 'Offline Mode',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.green.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: Colors.green,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Your data is completely safe. Time Chart saves everything on this device first.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.brightness == Brightness.dark
                                ? Colors.green.shade200
                                : Colors.green.shade900,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (isServerPaused) ...[
                  Text(
                    'What does this mean?',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'The Supabase cloud server is currently paused or unreachable (DNS host lookup failed). This usually happens on free-tier projects after inactivity or limit pauses.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'How to resolve:',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '• If you manage the app: Open your Supabase Dashboard and click "Restore project" to wake up the database.\n• Pending changes will automatically sync once the database is restored.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                      height: 1.4,
                    ),
                  ),
                ] else if (isAuthExpired) ...[
                  Text(
                    'Your login session expired and cannot contact the authentication server. Sync is paused until server connectivity resumes.',
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ] else ...[
                  Text(
                    'Your device has no active internet connection. All changes made will sync automatically once you are back online.',
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _handleRetry();
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry Connection'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final shouldShow = _visibleState != null && !_isDismissedForCurrentState;

    return AnimatedSlide(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      offset: shouldShow ? Offset.zero : const Offset(0, -1.2),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: shouldShow ? 1.0 : 0.0,
        child: IgnorePointer(
          ignoring: !shouldShow,
          child: SafeArea(
            top: true,
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 6,
              ),
              child: _buildBannerCard(context, _renderedState),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerCard(BuildContext context, ServerSyncState state) {
    Color bgStart;
    Color bgEnd;
    Color textColor;
    IconData icon;
    String title;
    String subtitle;
    bool showRetry = true;

    switch (state) {
      case ServerSyncState.serverPaused:
        bgStart = const Color(0xFFB45309); // Deep Amber
        bgEnd = const Color(0xFFD97706);
        textColor = Colors.white;
        icon = Icons.cloud_off_rounded;
        title = 'Cloud Database Paused';
        subtitle = 'Working in offline mode. Edits are saved locally.';
        break;

      case ServerSyncState.authExpired:
        bgStart = const Color(0xFF991B1B); // Crimson
        bgEnd = const Color(0xFFDC2626);
        textColor = Colors.white;
        icon = Icons.lock_clock_rounded;
        title = 'Sync Paused (Session Expired)';
        subtitle = 'Server unavailable to refresh credentials.';
        break;

      case ServerSyncState.offline:
        bgStart = const Color(0xFF334155); // Slate
        bgEnd = const Color(0xFF475569);
        textColor = Colors.white;
        icon = Icons.wifi_off_rounded;
        title = "You're Offline";
        subtitle = 'Changes are saved locally on this device.';
        break;

      case ServerSyncState.restored:
        bgStart = const Color(0xFF047857); // Emerald
        bgEnd = const Color(0xFF10B981);
        textColor = Colors.white;
        icon = Icons.cloud_done_rounded;
        title = 'Cloud Sync Restored';
        subtitle = 'Database is connected and up to date.';
        showRetry = false;
        break;

      case ServerSyncState.synced:
      case ServerSyncState.syncing:
        return const SizedBox.shrink();
    }

    return Material(
      color: Colors.transparent,
      elevation: 4,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [bgStart, bgEnd],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: bgStart.withValues(alpha: 0.35),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            // Icon
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: textColor, size: 18),
            ),
            const SizedBox(width: 10),

            // Text
            Expanded(
              child: InkWell(
                onTap: () => _showDetailsDialog(context, state),
                borderRadius: BorderRadius.circular(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.help_outline_rounded,
                          color: textColor.withValues(alpha: 0.7),
                          size: 13,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.9),
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),

            // Actions
            if (showRetry) ...[
              const SizedBox(width: 6),
              InkWell(
                onTap: _isRetrying ? null : _handleRetry,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: _isRetrying
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: FuturisticLoadingIndicator(
                            radius: 6,
                            strokeWidth: 2,
                            color: textColor,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.refresh_rounded,
                              size: 14,
                              color: textColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Retry',
                              style: TextStyle(
                                color: textColor,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],

            const SizedBox(width: 4),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: textColor.withValues(alpha: 0.8),
              ),
              onPressed: () {
                setState(() => _isDismissedForCurrentState = true);
              },
            ),
          ],
        ),
      ),
    );
  }
}
