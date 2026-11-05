import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/ai_services/features/social/chat_ai_service.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

/// Standalone bottom sheet for AI Cyber Synthesis / summary of chat messages.
class AiSummaryBottomSheet extends StatefulWidget {
  final ChatMessageModel message;
  final String? communityName;

  const AiSummaryBottomSheet({
    super.key,
    required this.message,
    this.communityName,
  });

  static Future<void> show(
    BuildContext context, {
    required ChatMessageModel message,
    String? communityName,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AiSummaryBottomSheet(
        message: message,
        communityName: communityName,
      ),
    );
  }

  @override
  State<AiSummaryBottomSheet> createState() => _AiSummaryBottomSheetState();
}

class _AiSummaryBottomSheetState extends State<AiSummaryBottomSheet> {
  bool _isLoading = true;
  Map<String, dynamic>? _summaryData;

  @override
  void initState() {
    super.initState();
    _fetchSummary();
  }

  Future<void> _fetchSummary() async {
    final text = widget.message.textContent ?? '';
    final result = await ChatAIService().summarizeThread(
      messageTexts: [text],
      communityName: widget.communityName,
    );
    if (mounted) {
      setState(() {
        _summaryData = result;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: SafeArea(
                child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    StandardBottomSheetHeader.sliver(
                      title: 'AI Cyber Synthesis',
                      subtitle:
                          'Intelligent context, extraction & smart responses',
                      icon: Icons.auto_awesome_rounded,
                      showDivider: true,
                    ),
                    if (_isLoading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: FuturisticLoadingIndicator(),
                        ),
                      )
                    else if (_summaryData == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            'Failed to generate synthesis.',
                            style: TextStyle(
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate([
                            // Executive Summary Section
                            _buildSectionTitle(
                              'Executive Summary',
                              isDark: isDark,
                              theme: theme,
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isDark
                                      ? Colors.white10
                                      : Colors.black12,
                                ),
                              ),
                              child: Text(
                                _summaryData!['summary'] ??
                                    'No summary available.',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.45,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),

                            // Key Takeaways Section
                            if (_summaryData!['keyPoints'] != null &&
                                (_summaryData!['keyPoints'] as List)
                                    .isNotEmpty) ...[
                              const SizedBox(height: 20),
                              _buildSectionTitle(
                                'Key Takeaways',
                                isDark: isDark,
                                theme: theme,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white10
                                        : Colors.black12,
                                  ),
                                ),
                                child: Column(
                                  children: (_summaryData!['keyPoints'] as List)
                                      .map<Widget>((point) => Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 8,
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Icon(
                                                  Icons.auto_awesome_rounded,
                                                  size: 16,
                                                  color: colorScheme.primary,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    point.toString(),
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      height: 1.35,
                                                      color: isDark
                                                          ? Colors.white70
                                                          : Colors.black87,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ))
                                      .toList(),
                                ),
                              ),
                            ],

                            // Action Points Section
                            if (_summaryData!['actionItems'] != null &&
                                (_summaryData!['actionItems'] as List)
                                    .isNotEmpty) ...[
                              const SizedBox(height: 20),
                              _buildSectionTitle(
                                'Action Points',
                                isDark: isDark,
                                theme: theme,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.05)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isDark
                                        ? Colors.white10
                                        : Colors.black12,
                                  ),
                                ),
                                child: Column(
                                  children:
                                      (_summaryData!['actionItems'] as List)
                                          .map<Widget>((point) => Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 8,
                                                ),
                                                child: Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Icon(
                                                      Icons
                                                          .check_circle_outline_rounded,
                                                      size: 16,
                                                      color: Colors.greenAccent,
                                                    ),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                      child: Text(
                                                        point.toString(),
                                                        style: TextStyle(
                                                          fontSize: 13.5,
                                                          height: 1.35,
                                                          color: isDark
                                                              ? Colors.white70
                                                              : Colors.black87,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ))
                                          .toList(),
                                ),
                              ),
                            ],

                            const SizedBox(height: 28),

                            // Footer Buttons
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: OutlinedButton.icon(
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        Clipboard.setData(
                                          ClipboardData(
                                            text:
                                                _summaryData!['summary'] ?? '',
                                          ),
                                        );
                                        AppSnackbar.info(
                                          title: 'Brief copied to clipboard',
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.copy_rounded,
                                        size: 18,
                                      ),
                                      label: const Text(
                                        'Copy Brief',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: isDark
                                            ? Colors.white
                                            : colorScheme.primary,
                                        side: BorderSide(
                                          color: isDark
                                              ? Colors.white24
                                              : Colors.black12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: SizedBox(
                                    height: 52,
                                    child: FilledButton(
                                      onPressed: () => Navigator.pop(context),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: colorScheme.primary,
                                        foregroundColor: colorScheme.onPrimary,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: const Text(
                                        'Close',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),
                          ]),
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

  Widget _buildSectionTitle(
    String title, {
    required bool isDark,
    required ThemeData theme,
  }) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.bold,
        color: isDark ? Colors.white70 : theme.colorScheme.primary,
        letterSpacing: 0.2,
      ),
    );
  }
}
