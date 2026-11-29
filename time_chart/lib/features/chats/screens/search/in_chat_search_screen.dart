import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import '../../providers/chat_provider.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import '../../widgets/common/empty_state_illustration.dart';
import '../../widgets/search/search_empty_state.dart';
import '../../model/chat_model.dart';
import '../../widgets/search/search_result_tile.dart';

enum InChatSearchCategory {
  all,
  messages,
  media,
  links,
  files;

  String get label {
    switch (this) {
      case InChatSearchCategory.all:
        return 'All';
      case InChatSearchCategory.messages:
        return 'Messages';
      case InChatSearchCategory.media:
        return 'Media';
      case InChatSearchCategory.links:
        return 'Links';
      case InChatSearchCategory.files:
        return 'Files';
    }
  }

  IconData get icon {
    switch (this) {
      case InChatSearchCategory.all:
        return Icons.auto_awesome_rounded;
      case InChatSearchCategory.messages:
        return Icons.chat_bubble_outline_rounded;
      case InChatSearchCategory.media:
        return Icons.photo_library_outlined;
      case InChatSearchCategory.links:
        return Icons.link_rounded;
      case InChatSearchCategory.files:
        return Icons.insert_drive_file_outlined;
    }
  }
}

class InChatSearchScreen extends StatefulWidget {
  final String chatId;
  final String? chatName;

  const InChatSearchScreen({super.key, required this.chatId, this.chatName});

  @override
  State<InChatSearchScreen> createState() => _InChatSearchScreenState();
}

class _InChatSearchScreenState extends State<InChatSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  late ChatProvider _searchProvider;
  Timer? _debounceTimer;
  InChatSearchCategory _selectedCategory = InChatSearchCategory.all;

  @override
  void initState() {
    super.initState();
    _focusNode.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeSearch();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _searchProvider = Provider.of<ChatProvider>(context, listen: false);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    _debounceTimer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _searchProvider.clearAll();
    });
    super.dispose();
  }

  void _initializeSearch() {
    try {
      _searchProvider.setActiveChatId(widget.chatId);
    } catch (e, st) {
      logE(
        'InChatSearchScreen.initializeSearch error',
        error: e,
        stackTrace: st,
      );
      if (mounted) {
        AppSnackbar.error('Unable to initialize search.');
      }
    }
  }

  void _onSearchChanged(String query) {
    if (mounted) setState(() {});
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        _performSearch(query);
      }
    });
  }

  void _performSearch(String query) {
    try {
      _searchProvider.searchInChat(query);
    } catch (e, st) {
      logE('InChatSearchScreen.performSearch error', error: e, stackTrace: st);
      if (mounted) {
        AppSnackbar.error('Search failed.');
      }
    }
  }

  void _clearSearch() {
    HapticFeedback.lightImpact();
    setState(() {
      _searchController.clear();
    });
    _searchProvider.clearAll();
  }

  void _navigateToResult(String messageId) {
    HapticFeedback.selectionClick();
    Navigator.pop(context, messageId);
  }

  void _scrollToItem(int index) {
    if (!_scrollController.hasClients) return;
    const itemHeight = 76.0;
    final targetOffset = (index * itemHeight).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.animateTo(
      targetOffset,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  void _previousResult(List<ChatSearchResult> filteredResults) {
    if (_searchProvider.currentResultIndex > 0) {
      HapticFeedback.lightImpact();
      _searchProvider.previousResult();
      _scrollToItem(_searchProvider.currentResultIndex);
    }
  }

  void _nextResult(List<ChatSearchResult> filteredResults) {
    if (_searchProvider.currentResultIndex < filteredResults.length - 1) {
      HapticFeedback.lightImpact();
      _searchProvider.nextResult();
      _scrollToItem(_searchProvider.currentResultIndex);
    }
  }

  List<ChatSearchResult> _getFilteredResults(ChatProvider provider) {
    final results = provider.universalResults;
    switch (_selectedCategory) {
      case InChatSearchCategory.all:
        return results;
      case InChatSearchCategory.messages:
        return results
            .where(
              (r) =>
                  r.type == SearchResultType.message &&
                  (r.message?.isMediaMessage != true),
            )
            .toList();
      case InChatSearchCategory.media:
        return results
            .where(
              (r) =>
                  r.type == SearchResultType.media ||
                  (r.message?.isMediaMessage == true),
            )
            .toList();
      case InChatSearchCategory.links:
        return results.where((r) => r.type == SearchResultType.link).toList();
      case InChatSearchCategory.files:
        return results.where((r) => r.type == SearchResultType.file).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: Icon(
            Icons.arrow_back_rounded,
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        title: Container(
          height: 44,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(
              alpha: isDark ? 0.6 : 0.8,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: colorScheme.outlineVariant.withValues(
                alpha: isDark ? 0.3 : 0.5,
              ),
            ),
          ),
          child: TextField(
            controller: _searchController,
            focusNode: _focusNode,
            onChanged: _onSearchChanged,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: 'Search "${widget.chatName ?? 'chat'}"',
              hintStyle: TextStyle(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                fontSize: 14,
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 20,
                color: colorScheme.primary,
              ),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      onPressed: _clearSearch,
                      icon: Icon(
                        Icons.cancel_rounded,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: _buildCategoryChips(colorScheme, isDark),
        ),
      ),
      body: Consumer<ChatProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && _searchController.text.isNotEmpty) {
            return const Center(child: FuturisticLoadingIndicator());
          }

          if (_searchController.text.isEmpty) {
            return _buildEmptyState(colorScheme, theme);
          }

          final filteredResults = _getFilteredResults(provider);

          if (filteredResults.isEmpty) {
            return SearchEmptyState(
              type: EmptyStateType.noSearchResults,
              searchQuery: _searchController.text,
              onAction: _clearSearch,
              compact: true,
            );
          }

          return Column(
            children: [
              _buildNavigationBar(
                provider,
                filteredResults,
                theme,
                colorScheme,
              ),
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: filteredResults.length,
                  itemBuilder: (context, index) {
                    final result = filteredResults[index];
                    final isHighlighted = index == provider.currentResultIndex;

                    return SearchResultTile(
                      result: result,
                      isHighlighted: isHighlighted,
                      searchQuery: _searchController.text,
                      onTap: () {
                        provider.setCurrentResultIndex(index);
                        final msgId = result.id;
                        if (msgId.isNotEmpty) {
                          _navigateToResult(msgId);
                        }
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCategoryChips(ColorScheme colorScheme, bool isDark) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(
              alpha: isDark ? 0.15 : 0.3,
            ),
          ),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: InChatSearchCategory.values.map((category) {
          final isSelected = _selectedCategory == category;
          return Padding(
            padding: const EdgeInsets.only(right: 6),
            child: FilterChip(
              avatar: Icon(
                category.icon,
                size: 15,
                color: isSelected
                    ? colorScheme.onPrimary
                    : colorScheme.onSurfaceVariant,
              ),
              label: Text(
                category.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurfaceVariant,
                ),
              ),
              selected: isSelected,
              showCheckmark: false,
              selectedColor: colorScheme.primary,
              backgroundColor: colorScheme.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.35 : 0.6,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.outlineVariant.withValues(
                          alpha: isDark ? 0.2 : 0.4,
                        ),
                  width: 0.8,
                ),
              ),
              onSelected: (selected) {
                if (selected) {
                  HapticFeedback.selectionClick();
                  setState(() => _selectedCategory = category);
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildNavigationBar(
    ChatProvider provider,
    List<ChatSearchResult> filteredResults,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final currentIndex = provider.currentResultIndex.clamp(
      0,
      filteredResults.length - 1,
    );
    final countText = filteredResults.length == 1
        ? '1 result'
        : 'Result ${currentIndex + 1} of ${filteredResults.length}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.2),
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              countText,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Previous match',
            onPressed: currentIndex > 0
                ? () => _previousResult(filteredResults)
                : null,
            icon: Icon(
              Icons.keyboard_arrow_up_rounded,
              color: currentIndex > 0
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
            ),
            iconSize: 22,
          ),
          IconButton(
            tooltip: 'Next match',
            onPressed: currentIndex < filteredResults.length - 1
                ? () => _nextResult(filteredResults)
                : null,
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: currentIndex < filteredResults.length - 1
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
            ),
            iconSize: 22,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme colorScheme, ThemeData theme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 90,
            height: 90,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  colorScheme.primaryContainer.withValues(alpha: 0.4),
                  colorScheme.secondaryContainer.withValues(alpha: 0.2),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.search_rounded,
              size: 42,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Search in Conversation',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Find messages, photos, videos, links or documents shared in this chat',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
