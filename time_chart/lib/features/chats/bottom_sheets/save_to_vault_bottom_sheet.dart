// ============================================================
// FILE: lib/features/chats/bottom_sheets/save_to_vault_bottom_sheet.dart
// PURPOSE: World-class bottom sheet to save confidential messages and media
//          to the Secret Vault with custom self-destruct timers (1h–1y, Never).
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/user_profile/create_edit_profile/profile_provider.dart';
import '../model/chat_message_model.dart';
import '../providers/chat_message_provider.dart';
import '../screens/conversation/secret_vault_screen.dart';
import '../../../widgets/app_snackbar.dart';
import '../../../widgets/standard_bottom_sheet_header.dart';

class SaveToVaultBottomSheet extends StatefulWidget {
  final ChatMessageModel message;

  const SaveToVaultBottomSheet({super.key, required this.message});

  /// Displays the modal bottom sheet using standard application styling.
  static Future<bool?> show(
    BuildContext context, {
    required ChatMessageModel message,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => SaveToVaultBottomSheet(message: message),
    );
  }

  @override
  State<SaveToVaultBottomSheet> createState() => _SaveToVaultBottomSheetState();
}

class _SaveToVaultBottomSheetState extends State<SaveToVaultBottomSheet> {
  VaultTimerPreset _selectedPreset = kSecretVaultTimerPresets[1]; // 1d default
  bool _isSaving = false;

  List<String> _extractMediaUrls(ChatMessageModel msg) {
    final urls = <String>[];
    for (final att in msg.attachments) {
      if (att.url.isNotEmpty) urls.add(att.url);
    }
    final fallbackUrl = msg.metadata['attachment_url']?.toString();
    if (fallbackUrl != null &&
        fallbackUrl.isNotEmpty &&
        !urls.contains(fallbackUrl)) {
      urls.add(fallbackUrl);
    }
    return urls;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final provider = context.read<ChatMessageProvider>();
    final activeChat = provider.activeChat;

    final msg = widget.message;
    final mediaUrls = _extractMediaUrls(msg);
    final hasMedia = mediaUrls.isNotEmpty;
    final messagePreview =
        (msg.textContent != null && msg.textContent!.trim().isNotEmpty)
        ? msg.textContent!.trim()
        : (hasMedia
              ? '${mediaUrls.length} Media Attachment${mediaUrls.length > 1 ? "s" : ""}'
              : 'Confidential Message');

    final senderName = msg.isMine ? 'You' : (msg.senderName ?? 'Sender');
    final chatTitle = activeChat?.displayName ?? 'Conversation';
    final chatType = activeChat?.isCommunity == true
        ? 'Community'
        : (activeChat?.isGroup == true ? 'Group' : 'Direct');

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.45,
      maxChildSize: 0.90,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: isDark ? const Color(0xFF131B2B) : colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  StandardBottomSheetHeader(
                    title: 'Save to Secret Vault',
                    subtitle: 'Self-destructing encrypted vault protection',
                    icon: Icons.shield_rounded,
                    showDragHandle: true,
                    showCloseButton: true,
                    showDivider: true,
                    onClose: () => Navigator.pop(context, false),
                  ),
                  Expanded(
                    child: ListView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
                      children: [
                        // Message & Media Preview Card
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(
                                alpha: 0.5,
                              ),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 14,
                                    backgroundColor: colorScheme.primary
                                        .withValues(alpha: 0.2),
                                    backgroundImage:
                                        (msg.senderAvatar != null &&
                                            msg.senderAvatar!.isNotEmpty)
                                        ? NetworkImage(msg.senderAvatar!)
                                        : null,
                                    child:
                                        (msg.senderAvatar == null ||
                                            msg.senderAvatar!.isEmpty)
                                        ? Text(
                                            senderName.isNotEmpty
                                                ? senderName[0].toUpperCase()
                                                : '?',
                                            style: TextStyle(
                                              color: colorScheme.primary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '$senderName in $chatTitle ($chatType)',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w600,
                                          ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    DateFormat('hh:mm a').format(msg.createdAt),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.outline,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                messagePreview,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onSurface,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (hasMedia) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.attachment_rounded,
                                      size: 14,
                                      color: colorScheme.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Includes ${mediaUrls.length} attached media item${mediaUrls.length > 1 ? "s" : ""}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colorScheme.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Section Heading
                        Row(
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 16,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'SELECT SELF-DESTRUCT TIMER',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Preset Timer Chips Grid
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: kSecretVaultTimerPresets.map((preset) {
                            final isSelected =
                                _selectedPreset.label == preset.label;
                            return ChoiceChip(
                              label: Text(
                                preset.label,
                                style: TextStyle(
                                  fontWeight: isSelected
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? colorScheme.onPrimary
                                      : colorScheme.onSurface,
                                ),
                              ),
                              selected: isSelected,
                              selectedColor: colorScheme.primary,
                              backgroundColor: colorScheme
                                  .surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: isSelected
                                      ? colorScheme.primary
                                      : colorScheme.outlineVariant.withValues(
                                          alpha: 0.5,
                                        ),
                                ),
                              ),
                              onSelected: (_) {
                                HapticFeedback.selectionClick();
                                setState(() => _selectedPreset = preset);
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),

                        // Explanation Info Box
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: colorScheme.primary.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                _selectedPreset.isNever
                                    ? Icons.all_inclusive_rounded
                                    : Icons.local_fire_department_rounded,
                                size: 18,
                                color: _selectedPreset.isNever
                                    ? colorScheme.primary
                                    : Colors.orangeAccent,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _selectedPreset.isNever
                                      ? 'This secret item will be stored permanently in your biometric vault until manually burned.'
                                      : 'This item will automatically shred and permanently erase after ${_selectedPreset.fullLabel} of being secured in the vault.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Save Button
                        FilledButton.icon(
                          onPressed: _isSaving
                              ? null
                              : () => _saveSecretToVault(context, provider),
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.lock_rounded, size: 20),
                          label: Text(
                            _isSaving
                                ? 'Securing in Vault...'
                                : 'Save to Vault (${_selectedPreset.label})',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.primary,
                            foregroundColor: colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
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
  }

  Future<void> _saveSecretToVault(
    BuildContext context,
    ChatMessageProvider provider,
  ) async {
    setState(() => _isSaving = true);
    final activeChat = provider.activeChat;
    final msg = widget.message;
    final mediaUrls = _extractMediaUrls(msg);

    // Retrieve active user profile for accurate avatar attribution
    final profileProvider = context.read<ProfileProvider>();
    final myProfile = profileProvider.currentProfile;
    final bool isMine = msg.isMine;
    final String senderName = isMine
        ? (myProfile != null && myProfile.displayName.trim().isNotEmpty
              ? myProfile.displayName.trim()
              : 'You')
        : (msg.senderName ?? activeChat?.displayName ?? 'Sender');
    final String? senderAvatar = isMine
        ? myProfile?.profileUrl
        : (msg.senderAvatar ?? activeChat?.displayAvatar);

    final ok = await SecretVaultScreen.saveMessageToVault(
      text: msg.textContent ?? '',
      duration: _selectedPreset.duration,
      isNeverExpire: _selectedPreset.isNever,
      senderName: senderName,
      senderAvatar: senderAvatar,
      chatType: activeChat?.isCommunity == true
          ? 'Community'
          : (activeChat?.isGroup == true ? 'Group' : 'Direct'),
      chatTitle: activeChat?.displayName ?? 'Conversation',
      timeString: DateFormat('hh:mm a').format(msg.createdAt),
      dateString: DateFormat('dd MMM yyyy').format(msg.createdAt),
      dayString: DateFormat('EEEE').format(msg.createdAt),
      mediaUrls: mediaUrls,
      mediaType: msg.type.name,
    );

    if (!mounted || !context.mounted) return;
    setState(() => _isSaving = false);

    if (ok) {
      HapticFeedback.heavyImpact();
      Navigator.pop(context, true);
      AppSnackbar.success(
        'Secured in Secret Vault',
        description: 'Timer: ${_selectedPreset.fullLabel}',
      );
    } else {
      AppSnackbar.error('Failed to save to Secret Vault');
    }
  }
}
