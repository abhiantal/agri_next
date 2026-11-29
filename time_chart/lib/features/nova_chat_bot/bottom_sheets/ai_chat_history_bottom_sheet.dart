// ============================================================
// FILE: lib/ai_services/features/ai_chat/widgets/bottom_sheets/ai_chat_history_bottom_sheet.dart
// NOVA AI CONVERSATIONS HISTORY BOTTOM SHEET - MENTORING BOTTOM SHEET ARCHITECTURE
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:time_chart/features/nova_chat_bot/models/ai_chat_message_model.dart';
import 'package:time_chart/ai_services/features/ai_chat/ai_chat_history_service.dart';
import 'package:time_chart/core/theme/app_theme.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Bottom sheet for viewing, searching, and managing AI chat session history
class AiChatHistoryBottomSheet extends StatefulWidget {
  final String? currentSessionId;
  final AiChatHistoryService historyService;
  final VoidCallback onStartNewConversation;

  const AiChatHistoryBottomSheet({
    super.key,
    required this.currentSessionId,
    required this.historyService,
    required this.onStartNewConversation,
  });

  /// Displays the history bottom sheet matching mentoring sheets design
  static Future<AiChatSession?> show(
    BuildContext context, {
    required String? currentSessionId,
    required AiChatHistoryService historyService,
    required VoidCallback onStartNewConversation,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet<AiChatSession>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => AiChatHistoryBottomSheet(
        currentSessionId: currentSessionId,
        historyService: historyService,
        onStartNewConversation: onStartNewConversation,
      ),
    );
  }

  @override
  State<AiChatHistoryBottomSheet> createState() =>
      _AiChatHistoryBottomSheetState();
}

/// Backward compatibility alias
typedef AiChatHistoryMenu = AiChatHistoryBottomSheet;

class _AiChatHistoryBottomSheetState extends State<AiChatHistoryBottomSheet> {
  late Future<List<AiChatSession>> _sessionsFuture;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _refreshSessions();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshSessions() {
    if (!mounted) return;
    setState(() {
      _sessionsFuture = widget.historyService.getSessions(
        currentSessionId: widget.currentSessionId,
      );
    });
  }

  String _formatSessionDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return DateFormat('h:mm a').format(date);
    if (diff.inDays < 7) return DateFormat('EEE, h:mm a').format(date);
    return DateFormat('MMM d, yyyy').format(date);
  }

  void _confirmDeleteSession(AiChatSession session) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (dlg) => AlertDialog(
        backgroundColor: colorScheme.surface,
        title: Text(
          'Delete Conversation?',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Are you sure you want to delete "${session.title}" from your local history?',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg),
            child: Text(
              'Cancel',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.roseAccent,
            ),
            onPressed: () async {
              Navigator.pop(dlg);
              await widget.historyService.deleteSession(session.id);
              if (!mounted) return;
              _refreshSessions();
              AppSnackbar.info(
                title: 'Chat Removed',
                message: 'Conversation deleted from local history',
              );
            },
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _confirmClearAllSessions() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (dlg) => AlertDialog(
        backgroundColor: colorScheme.surface,
        title: Text(
          'Clear All Chat History?',
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'This will delete all saved chat sessions permanently from your local device database.',
          style: TextStyle(color: colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg),
            child: Text(
              'Cancel',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.roseAccent,
            ),
            onPressed: () async {
              Navigator.pop(dlg);
              await widget.historyService.clearAllSessions();
              if (mounted) {
                Navigator.pop(context);
                widget.onStartNewConversation();
                AppSnackbar.info(
                  title: 'History Cleared',
                  message: 'All chat sessions removed',
                );
              }
            },
            child: const Text(
              'Clear All',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StandardBottomSheetHeader(
                      title: 'Chat History',
                      subtitle: 'Stored locally in device SQLite',
                      icon: Icons.history_rounded,
                      showDragHandle: true,
                    ),

                    // Search Bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colorScheme.outline.withValues(alpha: 0.15),
                          ),
                        ),
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) {
                            setState(
                              () => _searchQuery = val.trim().toLowerCase(),
                            );
                          },
                          decoration: InputDecoration(
                            hintText: 'Search conversations...',
                            hintStyle: TextStyle(
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.6,
                              ),
                              fontSize: 13.5,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 20,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 16),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                          ),
                          style: TextStyle(
                            color: colorScheme.onSurface,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),

                    // Sessions List
                    Expanded(
                      child: FutureBuilder<List<AiChatSession>>(
                        future: _sessionsFuture,
                        builder: (ctx, snapshot) {
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.primary,
                              ),
                            );
                          }

                          if (snapshot.hasError) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    size: 40,
                                    color: colorScheme.error,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Unable to load conversation history',
                                    style: TextStyle(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          final allSessions = snapshot.data ?? [];
                          final filteredSessions = _searchQuery.isEmpty
                              ? allSessions
                              : allSessions.where((s) {
                                  return s.title.toLowerCase().contains(
                                        _searchQuery,
                                      ) ||
                                      s.preview.toLowerCase().contains(
                                        _searchQuery,
                                      ) ||
                                      s.persona.toLowerCase().contains(
                                        _searchQuery,
                                      );
                                }).toList();

                          if (filteredSessions.isEmpty) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    _searchQuery.isNotEmpty
                                        ? Icons.search_off_rounded
                                        : Icons.chat_bubble_outline_rounded,
                                    size: 48,
                                    color: colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.4),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _searchQuery.isNotEmpty
                                        ? 'No conversations matching "$_searchQuery"'
                                        : 'No previous conversations yet',
                                    style: TextStyle(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          return ListView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: filteredSessions.length,
                            itemBuilder: (context, index) {
                              final session = filteredSessions[index];
                              final isCurrent =
                                  session.id == widget.currentSessionId;

                              return _SessionTile(
                                session: session,
                                isCurrent: isCurrent,
                                formattedDate: _formatSessionDate(
                                  session.updatedAt,
                                ),
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  Navigator.pop(context, session);
                                },
                                onDelete: () => _confirmDeleteSession(session),
                              );
                            },
                          );
                        },
                      ),
                    ),

                    // Actions Footer (Pinned at bottom, matching mentoring sheets)
                    Divider(
                      height: 1,
                      color: colorScheme.outline.withValues(alpha: 0.15),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: _confirmClearAllSessions,
                            icon: const Icon(
                              Icons.delete_sweep_rounded,
                              size: 18,
                            ),
                            label: const Text('Clear All'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.roseAccent,
                              side: BorderSide(
                                color: AppTheme.roseAccent.withValues(
                                  alpha: 0.4,
                                ),
                              ),
                              minimumSize: const Size(115, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                widget.onStartNewConversation();
                              },
                              icon: const Icon(
                                Icons.add_comment_rounded,
                                size: 18,
                              ),
                              label: const Text('New Conversation'),
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.primary,
                                foregroundColor: colorScheme.onPrimary,
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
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
          ),
        );
      },
    );
  }
}

/// Session Tile component styled consistently with mentoring option tiles
class _SessionTile extends StatelessWidget {
  final AiChatSession session;
  final bool isCurrent;
  final String formattedDate;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SessionTile({
    required this.session,
    required this.isCurrent,
    required this.formattedDate,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isCurrent
            ? colorScheme.primaryContainer.withAlpha((255 * 0.35).toInt())
            : colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrent
              ? colorScheme.primary
              : colorScheme.outline.withValues(alpha: 0.15),
          width: isCurrent ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                // Leading avatar / persona icon
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: isCurrent
                        ? colorScheme.primary.withValues(alpha: 0.15)
                        : colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 19,
                      color: isCurrent
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),

                // Title, preview, date and persona tag
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          if (isCurrent) ...[
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: const BoxDecoration(
                                color: AppTheme.emeraldAccent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                          Expanded(
                            child: Text(
                              session.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: isCurrent
                                    ? FontWeight.bold
                                    : FontWeight.w600,
                                fontSize: 14,
                                color: colorScheme.onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            formattedDate,
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        session.preview.isNotEmpty
                            ? session.preview
                            : 'Empty conversation',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),

                // Trailing Delete button
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 19),
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  visualDensity: VisualDensity.compact,
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
