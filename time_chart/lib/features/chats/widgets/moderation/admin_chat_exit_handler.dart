import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import '../../providers/chat_provider.dart';
import '../../repositories/chat_repository.dart';
import '../common/user_avatar_cached.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Comprehensive handler for leaving, transferring ownership, and dissolving/deleting groups & communities.
class AdminChatExitHandler {
  static Future<bool> _showConfirmDialog(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmText,
    bool isDangerous = false,
  }) async {
    if (!context.mounted) return false;
    final colorScheme = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: isDangerous
                ? FilledButton.styleFrom(
                    backgroundColor: colorScheme.error,
                    foregroundColor: colorScheme.onError,
                  )
                : null,
            child: Text(confirmText),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// Handles smart leaving for both regular members and admins/owners
  static Future<void> handleLeaveChat({
    required BuildContext context,
    required String chatId,
    required bool isCommunity,
    required String chatName,
    VoidCallback? onCompleted,
  }) async {
    HapticFeedback.mediumImpact();
    final repo = context.read<ChatRepository>();
    final chatProvider = context.read<ChatProvider>();
    final currentUserId = chatProvider.currentUserId ?? repo.currentUserId;

    AppSnackbar.loading(title: 'Checking status...');
    List<Map<String, dynamic>> allMembers = [];
    bool isAdmin = false;

    try {
      allMembers = await repo.getChatMembers(chatId);
      isAdmin = await repo.isCurrentUserAdmin(chatId);
    } catch (e) {
      logW('Leave status lookup failed: $e');
    } finally {
      AppSnackbar.hideLoading();
    }

    final activeMembers = allMembers.where((m) {
      final isActive = m['is_active'];
      return isActive == true || isActive == 1 || isActive == null;
    }).toList();

    final otherMembers = activeMembers
        .where((m) => m['user_id'] != currentUserId)
        .toList();

    final otherAdmins = otherMembers.where((m) {
      final role = (m['role'] ?? '').toString().toLowerCase();
      return role == 'admin' || role == 'owner';
    }).toList();

    final targetType = isCommunity ? 'Community' : 'Group';

    // ── SCENARIO A: Regular Member (Not an Admin/Owner) ───────────────────────
    if (!isAdmin) {
      if (!context.mounted) return;
      final confirmed = await _showConfirmDialog(
        context,
        title: 'Leave $targetType',
        message: 'Are you sure you want to leave $chatName?',
        confirmText: 'Leave',
        isDangerous: true,
      );

      if (confirmed && context.mounted) {
        AppSnackbar.loading(title: 'Leaving $targetType...');
        try {
          await chatProvider.deleteChat(chatId);
          AppSnackbar.hideLoading();
          AppSnackbar.success('Left $chatName');
          if (onCompleted != null) {
            onCompleted();
          } else if (context.mounted) {
            Navigator.pop(context);
          }
        } catch (e) {
          AppSnackbar.hideLoading();
          logE('Failed leaving $targetType', error: e);
          AppSnackbar.error('Failed to leave $targetType');
        }
      }
      return;
    }

    // ── SCENARIO B: Admin/Owner with Other Active Admins ──────────────────────
    if (otherAdmins.isNotEmpty) {
      if (!context.mounted) return;
      final confirmed = await _showConfirmDialog(
        context,
        title: 'Leave $targetType as Admin',
        message:
            'You are an Admin of $chatName. Other active Admins will continue managing it. Are you sure you want to leave?',
        confirmText: 'Leave',
        isDangerous: true,
      );

      if (confirmed && context.mounted) {
        AppSnackbar.loading(title: 'Leaving $targetType...');
        try {
          try {
            final nextAdminId = otherAdmins.first['user_id'] as String;
            await chatProvider.transferOwnership(
              chatId: chatId,
              newOwnerUserId: nextAdminId,
            );
          } catch (e) {
            logW('Admin ownership handoff warning: $e');
          }

          await chatProvider.deleteChat(chatId);
          AppSnackbar.hideLoading();
          AppSnackbar.success('Left $chatName. Admin privileges transferred.');
          if (onCompleted != null) {
            onCompleted();
          } else if (context.mounted) {
            Navigator.pop(context);
          }
        } catch (e) {
          AppSnackbar.hideLoading();
          logE('Admin leave error', error: e);
          AppSnackbar.error('Failed to leave $targetType');
        }
      }
      return;
    }

    // ── SCENARIO C: Sole Remaining Admin/Owner ─────────────────────────────────
    // If no other members at all: auto-dissolve & delete
    if (otherMembers.isEmpty) {
      if (!context.mounted) return;
      final confirmed = await _showConfirmDialog(
        context,
        title: 'Delete & Abandon $targetType',
        message:
            'You are the only member in $chatName. Leaving will permanently delete and dissolve this $targetType for good.',
        confirmText: 'Delete Permanently',
        isDangerous: true,
      );

      if (confirmed && context.mounted) {
        AppSnackbar.loading(title: 'Deleting $targetType...');
        try {
          await chatProvider.dissolveOrDeleteChat(chatId);
          AppSnackbar.hideLoading();
          AppSnackbar.success('$chatName has been deleted');
          if (onCompleted != null) {
            onCompleted();
          } else if (context.mounted) {
            Navigator.pop(context);
          }
        } catch (e) {
          AppSnackbar.hideLoading();
          logE('Sole admin dissolve error', error: e);
          AppSnackbar.error('Failed to delete $targetType');
        }
      }
      return;
    }

    // If there ARE other regular members, but NO other admins:
    // Prompt the user to either transfer ownership or dissolve the entire chat
    if (context.mounted) {
      _showAdminOwnershipRequiredSheet(
        context: context,
        chatId: chatId,
        chatName: chatName,
        isCommunity: isCommunity,
        otherMembers: otherMembers,
        onCompleted: onCompleted,
      );
    }
  }

  /// Explicit "Delete / Abandon Community/Group" for Admins/Owners
  static Future<void> handleDeleteOrDissolveChat({
    required BuildContext context,
    required String chatId,
    required bool isCommunity,
    required String chatName,
    VoidCallback? onCompleted,
  }) async {
    HapticFeedback.heavyImpact();
    final targetType = isCommunity ? 'Community' : 'Group';

    final confirmed = await _showConfirmDialog(
      context,
      title: 'Delete & Dissolve $targetType?',
      message:
          'Are you sure you want to permanently delete "$chatName"? This will permanently delete all messages, media, and data for all members. This cannot be undone.',
      confirmText: 'Delete Permanently',
      isDangerous: true,
    );

    if (confirmed && context.mounted) {
      AppSnackbar.loading(title: 'Dissolving & deleting $targetType...');
      final chatProv = context.read<ChatProvider>();
      try {
        await chatProv.dissolveOrDeleteChat(chatId);
        AppSnackbar.hideLoading();
        AppSnackbar.success('$chatName was permanently deleted');
        if (onCompleted != null) {
          onCompleted();
        } else if (context.mounted) {
          Navigator.pop(context);
        }
      } catch (e) {
        AppSnackbar.hideLoading();
        logE('Delete/dissolve error', error: e);
        AppSnackbar.error('Failed to delete $targetType');
      }
    }
  }

  /// Futuristic bottom sheet displayed when the sole admin/owner attempts to leave
  static void _showAdminOwnershipRequiredSheet({
    required BuildContext context,
    required String chatId,
    required String chatName,
    required bool isCommunity,
    required List<Map<String, dynamic>> otherMembers,
    VoidCallback? onCompleted,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final targetType = isCommunity ? 'Community' : 'Group';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (sheetCtx) {
        final bgColor = theme.colorScheme.surface;
        return DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.45,
          maxChildSize: 0.95,
          expand: false,
          builder: (sheetInnerCtx, scrollController) {
            final bottomPadding = MediaQuery.of(sheetInnerCtx).padding.bottom;
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: Material(
                color: bgColor,
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      StandardBottomSheetHeader(
                        title: 'Admin Ownership Required',
                        subtitle: 'Transfer ownership or dissolve $targetType',
                        icon: Icons.admin_panel_settings_rounded,
                        showDragHandle: true,
                        onClose: () => Navigator.pop(sheetCtx),
                      ),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: EdgeInsets.only(
                            left: 20,
                            right: 20,
                            top: 16,
                            bottom: bottomPadding + 24,
                          ),
                          children: [
                            // Glowing Shield Icon
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.15),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.amber.withValues(alpha: 0.4),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.amber.withValues(
                                        alpha: 0.2,
                                      ),
                                      blurRadius: 16,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                                child: const Icon(
                                  Icons.admin_panel_settings_rounded,
                                  color: Colors.amber,
                                  size: 32,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            Text(
                              'You are the only Admin/Owner of "$chatName". No $targetType can exist without an Admin or Owner.\n\nTo leave, you must transfer Admin/Ownership to another member, or permanently Delete & Dissolve this $targetType for all members.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                height: 1.45,
                                fontSize: 13.5,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),

                            // Option 1: Transfer Admin & Leave (Recommended)
                            Material(
                              color: colorScheme.primaryContainer.withValues(
                                alpha: 0.3,
                              ),
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  Navigator.pop(sheetCtx);
                                  _showTransferMemberPicker(
                                    context: context,
                                    chatId: chatId,
                                    chatName: chatName,
                                    isCommunity: isCommunity,
                                    otherMembers: otherMembers,
                                    onCompleted: onCompleted,
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: colorScheme.primary.withValues(
                                            alpha: 0.2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.swap_horiz_rounded,
                                          color: colorScheme.primary,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Transfer Ownership & Leave',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                                color: colorScheme.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Promote a member to Admin/Owner so the $targetType stays active',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: colorScheme.primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Option 2: Delete & Dissolve Entire Chat
                            Material(
                              color: Colors.redAccent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  Navigator.pop(sheetCtx);
                                  handleDeleteOrDissolveChat(
                                    context: context,
                                    chatId: chatId,
                                    isCommunity: isCommunity,
                                    chatName: chatName,
                                    onCompleted: onCompleted,
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: Colors.redAccent.withValues(
                                            alpha: 0.2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.delete_forever_rounded,
                                          color: Colors.redAccent,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Delete & Abandon $targetType',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                                color: colorScheme.error,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Permanently delete and dissolve for all ${otherMembers.length} members',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(
                                        Icons.chevron_right_rounded,
                                        color: Colors.redAccent,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),

                            // Cancel button
                            TextButton(
                              onPressed: () => Navigator.pop(sheetCtx),
                              child: Text(
                                'Cancel',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Member selection sheet to pick who becomes the new Admin/Owner
  static void _showTransferMemberPicker({
    required BuildContext context,
    required String chatId,
    required String chatName,
    required bool isCommunity,
    required List<Map<String, dynamic>> otherMembers,
    VoidCallback? onCompleted,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (pickerCtx) {
        final bgColor = theme.colorScheme.surface;
        return DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.45,
          maxChildSize: 0.95,
          expand: false,
          builder: (pickerInnerCtx, scrollController) {
            return ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              child: Material(
                color: bgColor,
                child: SafeArea(
                  top: false,
                  child: Column(
                    children: [
                      StandardBottomSheetHeader(
                        title: 'Select New Owner / Admin',
                        subtitle:
                            'Choose which member will take over $chatName',
                        icon: Icons.admin_panel_settings_rounded,
                        showDragHandle: true,
                        onClose: () => Navigator.pop(pickerCtx),
                      ),
                      Expanded(
                        child: ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: otherMembers.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final m = otherMembers[index];
                            final profile =
                                m['user_profiles'] as Map<String, dynamic>? ??
                                {};
                            final userId = m['user_id'] as String;
                            final displayName =
                                profile['display_name'] ??
                                profile['full_name'] ??
                                profile['username'] ??
                                'Member';
                            final username = profile['username'];
                            final profileUrl =
                                profile['profile_url'] ?? profile['avatar_url'];

                            return Material(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(16),
                              child: ListTile(
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                leading: UserAvatarCached(
                                  imageUrl: profileUrl,
                                  name: displayName,
                                  size: 42,
                                ),
                                title: Text(
                                  displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14.5,
                                  ),
                                ),
                                subtitle: username != null
                                    ? Text(
                                        '@$username',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: colorScheme.primary,
                                        ),
                                      )
                                    : null,
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    'Assign & Leave',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                                onTap: () async {
                                  Navigator.pop(pickerCtx);
                                  if (!context.mounted) return;
                                  final confirmed = await _showConfirmDialog(
                                    context,
                                    title: 'Transfer & Leave',
                                    message:
                                        'Transfer Ownership to $displayName and leave "$chatName"?',
                                    confirmText: 'Transfer & Leave',
                                    isDangerous: false,
                                  );

                                  if (confirmed && context.mounted) {
                                    AppSnackbar.loading(
                                      title: 'Transferring and leaving...',
                                    );
                                    final chatProvider = context
                                        .read<ChatProvider>();
                                    try {
                                      await chatProvider.transferOwnership(
                                        chatId: chatId,
                                        newOwnerUserId: userId,
                                      );
                                      await chatProvider.deleteChat(chatId);
                                      AppSnackbar.hideLoading();
                                      AppSnackbar.success(
                                        'Ownership transferred to $displayName. You left $chatName.',
                                      );
                                      if (onCompleted != null) {
                                        onCompleted();
                                      } else if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    } catch (e) {
                                      AppSnackbar.hideLoading();
                                      logE(
                                        'Ownership transfer failed',
                                        error: e,
                                      );
                                      AppSnackbar.error(
                                        'Failed to transfer ownership',
                                      );
                                    }
                                  }
                                },
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
