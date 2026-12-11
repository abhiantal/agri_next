import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/custom_text_field.dart';
import '../providers/settings_provider.dart';

/// Bottom sheet for managing muted words and phrases
class MutedWordsBottomSheet extends StatefulWidget {
  const MutedWordsBottomSheet({super.key});

  /// Displays the muted words bottom sheet
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const MutedWordsBottomSheet(),
    );
  }

  @override
  State<MutedWordsBottomSheet> createState() => _MutedWordsBottomSheetState();
}

class _MutedWordsBottomSheetState extends State<MutedWordsBottomSheet> {
  final TextEditingController _addController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _addController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleAddWord(SettingsProvider provider) {
    final rawText = _addController.text.trim();

    if (rawText.isEmpty) {
      AppSnackbar.warning('Please enter a word or phrase');
      return;
    }

    if (provider.isWordMuted(rawText)) {
      AppSnackbar.warning('"$rawText" is already muted');
      return;
    }

    provider.muteWord(rawText);
    _addController.clear();
    FocusScope.of(context).unfocus();
    AppSnackbar.success('Muted "$rawText"');
  }

  void _handleUnmuteWord(SettingsProvider provider, String word) {
    provider.unmuteWord(word);
    AppSnackbar.success('Unmuted "$word"');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: theme.colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: Column(
                children: [
                  // Handle
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Muted Words & Phrases',
                    subtitle: 'Filter out unwanted content from your feed',
                    icon: Icons.subtitles_off_rounded,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  Expanded(
                    child: Consumer<SettingsProvider>(
                      builder: (context, provider, child) {
                        final mutedWords = provider.social.mutedWords;
                        final filteredWords = mutedWords.where((w) {
                          if (_searchQuery.isEmpty) return true;
                          return w.toLowerCase().contains(
                            _searchQuery.toLowerCase(),
                          );
                        }).toList();

                        return CustomScrollView(
                          controller: scrollController,
                          slivers: [
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                ).copyWith(top: 12, bottom: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Posts containing these words won\'t appear in your feed.',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white60
                                                  : Colors.black54,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.primary
                                                .withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: Text(
                                            '${mutedWords.length}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: CustomTextField(
                                            controller: _addController,
                                            hint:
                                                'Enter word or phrase to mute...',
                                            prefixIcon: Icons
                                                .do_not_disturb_alt_outlined,
                                            textInputAction:
                                                TextInputAction.done,
                                            onSubmitted: (_) =>
                                                _handleAddWord(provider),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        ElevatedButton.icon(
                                          onPressed: () =>
                                              _handleAddWord(provider),
                                          style: ElevatedButton.styleFrom(
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 14,
                                            ),
                                          ),
                                          icon: const Icon(Icons.add, size: 18),
                                          label: const Text('Mute'),
                                        ),
                                      ],
                                    ),
                                    if (mutedWords.length >= 4) ...[
                                      const SizedBox(height: 12),
                                      CustomTextField(
                                        controller: _searchController,
                                        hint: 'Search muted words...',
                                        prefixIcon: Icons.search_rounded,
                                        suffixIcon: _searchQuery.isNotEmpty
                                            ? Icons.clear
                                            : null,
                                        onSuffixIconTap: _searchQuery.isNotEmpty
                                            ? () {
                                                _searchController.clear();
                                                setState(
                                                  () => _searchQuery = '',
                                                );
                                              }
                                            : null,
                                        onChanged: (val) => setState(
                                          () => _searchQuery = val.trim(),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            if (filteredWords.isEmpty)
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: _buildEmptyState(
                                  context,
                                  isDark,
                                  mutedWords.isEmpty,
                                ),
                              )
                            else
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 4,
                                ),
                                sliver: SliverList(
                                  delegate: SliverChildBuilderDelegate((
                                    context,
                                    index,
                                  ) {
                                    final word = filteredWords[index];

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 8),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? Colors.white.withValues(
                                                alpha: 0.05,
                                              )
                                            : theme.colorScheme.surface,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isDark
                                              ? Colors.white10
                                              : theme.colorScheme.outlineVariant
                                                    .withValues(alpha: 0.3),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              color: theme.colorScheme.primary
                                                  .withValues(alpha: 0.12),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons.tag_rounded,
                                              color: theme.colorScheme.primary,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  word,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 15,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  'Muted word',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: isDark
                                                        ? Colors.white54
                                                        : Colors.black45,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          OutlinedButton(
                                            onPressed: () => _handleUnmuteWord(
                                              provider,
                                              word,
                                            ),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  theme.colorScheme.primary,
                                              side: BorderSide(
                                                color: theme.colorScheme.primary
                                                    .withValues(alpha: 0.4),
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 14,
                                                    vertical: 6,
                                                  ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                            ),
                                            child: const Text('Unmute'),
                                          ),
                                        ],
                                      ),
                                    );
                                  }, childCount: filteredWords.length),
                                ),
                              ),
                            const SliverToBoxAdapter(
                              child: SizedBox(height: 20),
                            ),
                          ],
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
  }

  Widget _buildEmptyState(BuildContext context, bool isDark, bool isNoneMuted) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white10
                    : Colors.black.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isNoneMuted
                    ? Icons.subtitles_off_outlined
                    : Icons.search_off_rounded,
                size: 48,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              isNoneMuted ? 'No Muted Words' : 'No Words Found',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              isNoneMuted
                  ? 'Words or phrases you mute will appear here. Posts containing them won\'t appear in your feed.'
                  : 'No muted words match your search query.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: isDark ? Colors.white54 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
