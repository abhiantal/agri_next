import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/constants/app_links.dart';
import 'package:time_chart/features/chats/providers/chat_provider.dart';
import 'package:time_chart/features/chats/bottom_sheets/chat_picker_bottom_sheet.dart';

// --- Shared DTOs for Share Info ---

class SharedShareInfo {
  final bool isShared;
  final String shareType;
  final int shareCount;
  final String shareLink;
  final List<String> sharedWith;
  final DateTime? lastSharedAt;
  final SharedShareAnalytics? shareAnalytics;
  final bool isVisibleToPublic;

  const SharedShareInfo({
    required this.isShared,
    this.shareType = 'public',
    this.shareCount = 0,
    this.shareLink = '',
    this.sharedWith = const [],
    this.lastSharedAt,
    this.shareAnalytics,
    this.isVisibleToPublic = true,
  });

  SharedShareInfo copyWith({
    bool? isShared,
    String? shareType,
    int? shareCount,
    String? shareLink,
    List<String>? sharedWith,
    DateTime? lastSharedAt,
    SharedShareAnalytics? shareAnalytics,
    bool? isVisibleToPublic,
  }) {
    return SharedShareInfo(
      isShared: isShared ?? this.isShared,
      shareType: shareType ?? this.shareType,
      shareCount: shareCount ?? this.shareCount,
      shareLink: shareLink ?? this.shareLink,
      sharedWith: sharedWith ?? this.sharedWith,
      lastSharedAt: lastSharedAt ?? this.lastSharedAt,
      shareAnalytics: shareAnalytics ?? this.shareAnalytics,
      isVisibleToPublic: isVisibleToPublic ?? this.isVisibleToPublic,
    );
  }
}

class SharedShareAnalytics {
  final int views;
  final int uniqueViewers;
  final String clickThroughRate;
  final int sharedByOthers;
  final double sharesPerRecipient;

  const SharedShareAnalytics({
    required this.views,
    required this.uniqueViewers,
    required this.clickThroughRate,
    required this.sharedByOthers,
    required this.sharesPerRecipient,
  });
}

class ShareInfoSection extends StatefulWidget {
  final SharedShareInfo shareInfo;
  final int chatShareCount;
  final bool isAuthUser;
  final Color accentColor;
  final dynamic sourceItem;
  final String? postType;
  final ValueChanged<bool>? onShareVisibilityChanged;

  const ShareInfoSection({
    super.key,
    required this.shareInfo,
    this.chatShareCount = 0,
    required this.isAuthUser,
    required this.accentColor,
    this.sourceItem,
    this.postType,
    this.onShareVisibilityChanged,
  });

  @override
  State<ShareInfoSection> createState() => _ShareInfoSectionState();
}

class _ShareInfoSectionState extends State<ShareInfoSection> {
  late bool _isShareVisible;

  @override
  void initState() {
    super.initState();
    _isShareVisible = widget.shareInfo.isVisibleToPublic;
  }

  @override
  void didUpdateWidget(covariant ShareInfoSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shareInfo.isVisibleToPublic !=
        widget.shareInfo.isVisibleToPublic) {
      _isShareVisible = widget.shareInfo.isVisibleToPublic;
    }
  }

  String _extractTitle() {
    final dynamic item = widget.sourceItem;
    if (item == null) return 'Milestone';
    try {
      final t = item.title;
      if (t != null && t.toString().trim().isNotEmpty) {
        return t.toString().trim();
      }
    } catch (_) {}
    try {
      final t = item.aboutTask?.taskName;
      if (t != null && t.toString().trim().isNotEmpty) {
        return t.toString().trim();
      }
    } catch (_) {}
    return 'Milestone';
  }

  String _extractId() {
    final dynamic item = widget.sourceItem;
    if (item == null) return '';
    try {
      final id = item.id;
      if (id != null && id.toString().isNotEmpty) return id.toString();
    } catch (_) {}
    try {
      final id = item.bucketId;
      if (id != null && id.toString().isNotEmpty) return id.toString();
    } catch (_) {}
    return '';
  }

  void _handleShareLink() {
    final title = _extractTitle();
    final itemId = _extractId();
    final message = AppLinks.sharedItemMessage(
      postType: widget.postType,
      title: title,
      itemId: itemId,
    );
    // ignore: deprecated_member_use
    Share.share(message);
  }

  ChatProvider? _maybeReadChatProvider() {
    try {
      return context.read<ChatProvider>();
    } catch (_) {
      return null;
    }
  }

  Future<void> _handleShareInChat() async {
    HapticFeedback.mediumImpact();
    final chatProvider = _maybeReadChatProvider();
    if (chatProvider == null) {
      AppSnackbar.error(
        'Chat unavailable',
        description: 'Could not access chats right now.',
      );
      return;
    }

    final itemId = _extractId();
    if (itemId.trim().isEmpty) {
      AppSnackbar.warning('Unable to share', description: 'Missing item id.');
      return;
    }

    final selectedChats = await showChatPicker(
      context,
      title: 'Share in Chat',
      multiSelect: true,
    );

    if (selectedChats != null && selectedChats.isNotEmpty && mounted) {
      Map<String, dynamic>? snapshot;
      try {
        snapshot = widget.sourceItem?.toJson();
      } catch (_) {}

      int sentCount = 0;
      for (final chatId in selectedChats) {
        try {
          final msgId = await chatProvider.sendSharedContent(
            chatId: chatId,
            type: widget.postType ?? 'unknown',
            contentId: itemId,
            snapshot: snapshot,
          );
          if (msgId.trim().isNotEmpty) {
            sentCount++;
          }
        } catch (_) {}
      }

      if (!mounted) return;
      if (sentCount == selectedChats.length) {
        AppSnackbar.success('Shared to $sentCount chat(s)');
      } else if (sentCount > 0) {
        AppSnackbar.warning(
          'Partially shared',
          description:
              'Shared to $sentCount of ${selectedChats.length} chat(s).',
        );
      } else {
        AppSnackbar.error('Failed to share content');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1E293B).withValues(alpha: 0.5)
            : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: widget.accentColor.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: widget.accentColor.withValues(alpha: 0.05),
            blurRadius: 24,
            spreadRadius: -4,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: widget.accentColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.ios_share_rounded,
                  color: widget.accentColor,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Share & Visibility',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Manage who sees this content',
                      style: TextStyle(
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.isAuthUser)
                Switch.adaptive(
                  value: _isShareVisible,
                  activeTrackColor: widget.accentColor,
                  onChanged: (val) {
                    setState(() {
                      _isShareVisible = val;
                    });
                    if (widget.onShareVisibilityChanged != null) {
                      widget.onShareVisibilityChanged!(val);
                    } else {
                      AppSnackbar.info(
                        title:
                            'Share visibility set to ${val ? "Public" : "Private"}',
                      );
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),

          // Prominent Action Buttons
          Row(
            children: [
              Expanded(
                child: _buildProminentButton(
                  icon: Icons.chat_bubble_rounded,
                  label: 'Send in Chat',
                  onTap: _handleShareInChat,
                  isDark: isDark,
                  primary: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildProminentButton(
                  icon: Icons.link_rounded,
                  label: 'Share Link',
                  onTap: _handleShareLink,
                  isDark: isDark,
                  primary: false,
                ),
              ),
            ],
          ),

          if (widget.chatShareCount > 0) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.2)
                    : widget.accentColor.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: widget.accentColor.withValues(alpha: 0.1),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.forum_rounded,
                    size: 20,
                    color: widget.accentColor,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Shared in ${widget.chatShareCount} chat ${widget.chatShareCount == 1 ? 'message' : 'messages'}.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProminentButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool isDark,
    required bool primary,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: primary
                ? widget.accentColor
                : (isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9)),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: primary
                  ? Colors.transparent
                  : (isDark
                        ? const Color(0xFF475569)
                        : const Color(0xFFE2E8F0)),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: primary
                    ? Colors.white
                    : (isDark ? Colors.white : const Color(0xFF1E293B)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: primary
                          ? Colors.white
                          : (isDark ? Colors.white : const Color(0xFF1E293B)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
