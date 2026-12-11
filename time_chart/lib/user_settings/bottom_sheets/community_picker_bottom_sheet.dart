import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../../features/chats/providers/chat_provider.dart';
import '../../features/chats/widgets/common/user_avatar_cached.dart';
import '../../widgets/custom_text_field.dart';

/// Modal bottom sheet for picking a community in chat settings.
class CommunityPickerBottomSheet extends StatefulWidget {
  final String? initialValue;
  final ValueChanged<String?> onSelected;

  const CommunityPickerBottomSheet({
    super.key,
    this.initialValue,
    required this.onSelected,
  });

  /// Static helper to display the Community Picker bottom sheet.
  static Future<void> show(
    BuildContext context, {
    String? initialValue,
    required ValueChanged<String?> onSelected,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (context) => CommunityPickerBottomSheet(
        initialValue: initialValue,
        onSelected: onSelected,
      ),
    );
  }

  @override
  State<CommunityPickerBottomSheet> createState() =>
      _CommunityPickerBottomSheetState();
}

/// Backward compatibility alias
typedef CommunityPicker = CommunityPickerBottomSheet;

class _CommunityPickerBottomSheetState
    extends State<CommunityPickerBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    final chatProvider = Provider.of<ChatProvider>(context);

    final communities = chatProvider.chats
        .where((chat) => chat.isCommunity)
        .where(
          (chat) =>
              chat.name?.toLowerCase().contains(_searchQuery.toLowerCase()) ??
              false,
        )
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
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
                  children: [
                    // Drag Handle
                    // Standard Header
                    StandardBottomSheetHeader(
                      title: 'Select Community',
                      subtitle: 'Choose a community hub to link',
                      icon: Icons.hub_rounded,
                      showDragHandle: true,
                      showDivider: true,
                    ),

                    // Search field
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                      child: CustomTextField(
                        controller: _searchController,
                        focusNode: _focusNode,
                        hint: 'Search your communities...',
                        prefixIcon: Icons.search_rounded,
                        suffixIcon: _searchController.text.isNotEmpty
                            ? Icons.clear
                            : null,
                        onSuffixIconTap: _searchController.text.isNotEmpty
                            ? () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              }
                            : null,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value.trim()),
                        borderColor: colorScheme.primary,
                        focusedBorderColor: colorScheme.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),

                    // Content
                    Expanded(
                      child: communities.isEmpty
                          ? _buildEmptyState(colorScheme)
                          : ListView.builder(
                              controller: scrollController,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 6,
                              ),
                              itemCount: communities.length,
                              itemBuilder: (context, index) {
                                final chat = communities[index];
                                final isSelected =
                                    widget.initialValue == chat.id;

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8.0),
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        widget.onSelected(chat.id);
                                        Navigator.pop(context);
                                      },
                                      borderRadius: BorderRadius.circular(14),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? colorScheme.primaryContainer
                                                    .withAlpha(
                                                      (255 * 0.35).toInt(),
                                                    )
                                              : colorScheme.surfaceContainer,
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: isSelected
                                                ? colorScheme.primary
                                                : colorScheme.outlineVariant
                                                      .withAlpha(
                                                        (255 * 0.5).toInt(),
                                                      ),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            UserAvatarCached(
                                              imageUrl: chat.avatar,
                                              name: chat.displayName,
                                              size: 42,
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    chat.displayName,
                                                    style: theme
                                                        .textTheme
                                                        .bodyMedium
                                                        ?.copyWith(
                                                          fontWeight: isSelected
                                                              ? FontWeight.bold
                                                              : FontWeight.w600,
                                                          color: colorScheme
                                                              .onSurface,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  if (chat.description !=
                                                          null &&
                                                      chat
                                                          .description!
                                                          .isNotEmpty) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      chat.description!,
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                            color: colorScheme
                                                                .onSurfaceVariant,
                                                            fontSize: 11,
                                                          ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            if (isSelected)
                                              Icon(
                                                Icons.check_circle_rounded,
                                                color: colorScheme.primary,
                                                size: 20,
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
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

  Widget _buildEmptyState(ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.hub_outlined,
              size: 48,
              color: colorScheme.outlineVariant,
            ),
            const SizedBox(height: 12),
            Text(
              _searchQuery.isNotEmpty
                  ? 'No communities found matching "$_searchQuery"'
                  : 'No communities available',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
