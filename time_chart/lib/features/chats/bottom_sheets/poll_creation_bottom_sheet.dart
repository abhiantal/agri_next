// ============================================================
// FILE: lib/features/chats/widgets/input/poll_creation_sheet.dart
// PURPOSE: Sheet to create and send a poll in chat
// STYLE: Exact match with AddCompetitorSheet (header color, pure black body, sliver layout)
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/features/chats/model/chat_message_model.dart';
import 'package:time_chart/features/chats/providers/chat_message_provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';

class PollCreationSheet extends StatefulWidget {
  final String chatId;
  final ChatMessageModel? editMessage;

  const PollCreationSheet({super.key, required this.chatId, this.editMessage});

  static Future<void> show({
    required BuildContext context,
    required String chatId,
    ChatMessageModel? editMessage,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          PollCreationSheet(chatId: chatId, editMessage: editMessage),
    );
  }

  @override
  State<PollCreationSheet> createState() => _PollCreationSheetState();
}

typedef PollCreationBottomSheet = PollCreationSheet;

class _PollCreationSheetState extends State<PollCreationSheet> {
  final TextEditingController _questionController = TextEditingController();
  final List<TextEditingController> _optionControllers = [];

  int _durationMinutes = 1440; // Default 24 hours
  bool _allowMultiple = false;
  bool _isSubmitting = false;

  bool get isEditing => widget.editMessage != null;

  @override
  void initState() {
    super.initState();
    if (isEditing) {
      final snapshot = widget.editMessage!.metadata;
      final question = (snapshot['question'] as String?)?.isNotEmpty == true
          ? snapshot['question'] as String
          : (widget.editMessage!.textContent ?? '');
      _questionController.text = question;

      final rawOptions = snapshot['options'] as List?;
      if (rawOptions != null && rawOptions.isNotEmpty) {
        for (var opt in rawOptions) {
          String optText = '';
          if (opt is Map) {
            optText = opt['text']?.toString() ?? '';
          } else if (opt is String) {
            optText = opt;
          }
          _optionControllers.add(TextEditingController(text: optText));
        }
      }

      // Ensure minimum 2 options
      while (_optionControllers.length < 2) {
        _optionControllers.add(TextEditingController());
      }

      _durationMinutes = snapshot['duration_minutes'] as int? ?? 1440;
      _allowMultiple = snapshot['allow_multiple'] as bool? ?? false;
    } else {
      // Start with 2 default options
      _addOption();
      _addOption();
    }
  }

  @override
  void dispose() {
    _questionController.dispose();
    for (var controller in _optionControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void _addOption() {
    if (_optionControllers.length < 10) {
      setState(() {
        _optionControllers.add(TextEditingController());
      });
    } else {
      AppSnackbar.warning('Maximum 10 options allowed');
    }
  }

  void _removeOption(int index) {
    if (_optionControllers.length > 2) {
      setState(() {
        _optionControllers[index].dispose();
        _optionControllers.removeAt(index);
      });
    } else {
      AppSnackbar.warning('Minimum 2 options required');
    }
  }

  Future<void> _submitPoll() async {
    final question = _questionController.text.trim();
    if (question.isEmpty) {
      AppSnackbar.warning('Please enter a question');
      return;
    }

    final options = _optionControllers
        .map((c) => c.text.trim())
        .where((text) => text.isNotEmpty)
        .toList();

    if (options.length < 2) {
      AppSnackbar.warning('Please provide at least 2 options');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final provider = context.read<ChatMessageProvider>();

      if (isEditing) {
        final rawOptions = widget.editMessage!.metadata['options'] as List?;
        final List<Map<String, dynamic>> existingOptions = [];
        if (rawOptions != null) {
          for (var opt in rawOptions) {
            if (opt is Map) {
              existingOptions.add(Map<String, dynamic>.from(opt));
            }
          }
        }

        await provider.updateSharedPollMessage(
          messageId: widget.editMessage!.id,
          question: question,
          options: options,
          durationMinutes: _durationMinutes,
          allowMultiple: _allowMultiple,
          existingOptions: existingOptions,
        );

        if (mounted) {
          Navigator.pop(context, true);
          AppSnackbar.success('Poll updated successfully');
        }
      } else {
        await provider.sendSharedPollMessage(
          question: question,
          options: options,
          durationMinutes: _durationMinutes,
          allowMultiple: _allowMultiple,
        );

        if (mounted) {
          Navigator.pop(context, true);
          AppSnackbar.success('Poll created successfully');
        }
      }
    } catch (e, s) {
      logE('Poll operation failed', error: e, stackTrace: s);
      AppSnackbar.error(
        isEditing ? 'Failed to update poll' : 'Failed to create poll',
        description: 'Unable to process your poll. Please try again.',
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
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
                      title: isEditing ? 'Edit Poll' : 'Create Poll',
                      subtitle: isEditing
                          ? 'Modify your interactive chat poll'
                          : 'Gather votes and feedback in chat',
                      icon: Icons.poll_rounded,
                      showDragHandle: true,
                    ),

                    // Body
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildListDelegate([
                          // Question Section
                          _buildSectionTitle(
                            'Question',
                            isDark: isDark,
                            theme: theme,
                          ),
                          const SizedBox(height: 8),
                          CustomTextField(
                            controller: _questionController,
                            hint: 'Ask a question...',
                            prefixIcon: Icons.poll_outlined,
                            maxLength: 100,
                            maxLines: 2,
                            borderRadius: BorderRadius.circular(16),
                            fillColor: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : Colors.white,
                            borderColor: isDark
                                ? Colors.white10
                                : Colors.black12,
                          ),

                          const SizedBox(height: 20),

                          // Options Section
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _buildSectionTitle(
                                'Options',
                                isDark: isDark,
                                theme: theme,
                              ),
                              if (_optionControllers.length < 10)
                                TextButton.icon(
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    _addOption();
                                  },
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('Add Option'),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Options list
                          ...List.generate(_optionControllers.length, (index) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: CustomTextField(
                                      controller: _optionControllers[index],
                                      hint: 'Option ${index + 1}',
                                      prefixIcon:
                                          Icons.radio_button_unchecked_rounded,
                                      borderRadius: BorderRadius.circular(14),
                                      fillColor: isDark
                                          ? Colors.white.withValues(alpha: 0.05)
                                          : Colors.white,
                                      borderColor: isDark
                                          ? Colors.white10
                                          : Colors.black12,
                                    ),
                                  ),
                                  if (_optionControllers.length > 2) ...[
                                    const SizedBox(width: 8),
                                    IconButton(
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        _removeOption(index);
                                      },
                                      icon: Icon(
                                        Icons.remove_circle_outline_rounded,
                                        color: isDark
                                            ? Colors.redAccent.withValues(
                                                alpha: 0.8,
                                              )
                                            : Colors.redAccent,
                                        size: 22,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }),

                          const SizedBox(height: 20),

                          // Settings Section
                          _buildSectionTitle(
                            'Settings',
                            isDark: isDark,
                            theme: theme,
                          ),
                          const SizedBox(height: 10),

                          // Duration Card
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.timer_outlined,
                                      size: 18,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black54,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Poll Duration',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      _buildDurationChip(
                                        15,
                                        '15m',
                                        isDark: isDark,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildDurationChip(
                                        60,
                                        '1h',
                                        isDark: isDark,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildDurationChip(
                                        1440,
                                        '24h',
                                        isDark: isDark,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildDurationChip(
                                        4320,
                                        '3d',
                                        isDark: isDark,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildDurationChip(
                                        10080,
                                        '1w',
                                        isDark: isDark,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 10),

                          // Multiple Choice Toggle Card
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? Colors.white10 : Colors.black12,
                              ),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: SwitchListTile(
                                value: _allowMultiple,
                                onChanged: (val) {
                                  HapticFeedback.selectionClick();
                                  setState(() => _allowMultiple = val);
                                },
                                title: Text(
                                  'Allow multiple answers',
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w500,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                              ),
                            ),
                          ),

                          const SizedBox(height: 28),

                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton(
                              onPressed: _isSubmitting ? null : _submitPoll,
                              style: FilledButton.styleFrom(
                                backgroundColor: theme.colorScheme.primary,
                                foregroundColor: theme.colorScheme.onPrimary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 0,
                              ),
                              child: _isSubmitting
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: FuturisticLoadingIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      isEditing ? 'Update Poll' : 'Create Poll',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                            ),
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

  Widget _buildDurationChip(int minutes, String label, {required bool isDark}) {
    final isSelected = _durationMinutes == minutes;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return FilterChip(
      selected: isSelected,
      label: Text(label),
      onSelected: (val) {
        if (val) {
          HapticFeedback.selectionClick();
          setState(() => _durationMinutes = minutes);
        }
      },
      showCheckmark: false,
      selectedColor: colorScheme.primary,
      labelStyle: TextStyle(
        color: isSelected
            ? colorScheme.onPrimary
            : (isDark ? Colors.white70 : Colors.black87),
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      backgroundColor: isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.grey.shade100,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isSelected
              ? Colors.transparent
              : (isDark ? Colors.white12 : Colors.black12),
        ),
      ),
    );
  }
}
