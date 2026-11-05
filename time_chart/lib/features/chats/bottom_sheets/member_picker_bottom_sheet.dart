import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/logger.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../../social/follow/providers/follow_provider.dart';
import '../providers/chat_provider.dart';
import '../widgets/common/user_avatar_cached.dart';

class ContactItem {
  final String id;
  final String name;
  final String username;
  final String? avatar;
  final bool isOnline;

  const ContactItem({
    required this.id,
    required this.name,
    required this.username,
    this.avatar,
    this.isOnline = false,
  });
}

class MemberPickerBottomSheet extends StatefulWidget {
  final List<String> initialSelectedIds;
  final int maxSelection;

  const MemberPickerBottomSheet({
    super.key,
    this.initialSelectedIds = const [],
    this.maxSelection = 100,
  });

  static Future<List<ContactItem>?> show(
    BuildContext context, {
    List<String> initialSelectedIds = const [],
    int maxSelection = 100,
  }) {
    return showModalBottomSheet<List<ContactItem>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => MemberPickerBottomSheet(
        initialSelectedIds: initialSelectedIds,
        maxSelection: maxSelection,
      ),
    );
  }

  @override
  State<MemberPickerBottomSheet> createState() =>
      _MemberPickerBottomSheetState();
}

// Retain MemberPickerSheet alias name if needed, but MemberPickerBottomSheet is canonical
typedef MemberPickerSheet = MemberPickerBottomSheet;

class _MemberPickerBottomSheetState extends State<MemberPickerBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  List<ContactItem> _contacts = [];
  List<ContactItem> _allContacts = [];
  bool _isLoading = true;
  late Set<String> _currentSelection;
  final Map<String, ContactItem> _contactCache = {};

  @override
  void initState() {
    super.initState();
    _currentSelection = Set.from(widget.initialSelectedIds);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadContacts();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final followProvider = context.read<FollowProvider>();
      final myId = Supabase.instance.client.auth.currentUser?.id;

      if (myId != null) {
        await followProvider.loadFollowing(userId: myId, refresh: true);
        final followingList = followProvider.currentFollowing?.users ?? [];

        if (mounted) {
          final contacts = followingList
              .map(
                (f) => ContactItem(
                  id: f.userId,
                  name: f.displayName,
                  username: f.username,
                  avatar: f.profileUrl,
                ),
              )
              .toList();

          setState(() {
            _allContacts = contacts;
            _contacts = contacts;
            for (final c in contacts) {
              _contactCache[c.id] = c;
            }
          });
        }
      }
    } catch (e) {
      logW('Error loading contacts: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _contacts = _allContacts);
      return;
    }

    // First local filter
    final lowerQuery = query.toLowerCase();
    final localMatches = _allContacts.where((c) {
      return c.name.toLowerCase().contains(lowerQuery) ||
          c.username.toLowerCase().contains(lowerQuery);
    }).toList();

    setState(() => _contacts = localMatches);

    // Then network search
    try {
      final results = await context.read<ChatProvider>().searchContacts(query);
      if (!mounted) return;

      setState(() {
        _contacts = results
            .map(
              (r) => ContactItem(
                id: r.id,
                name: r.chatName,
                username: r.subtitle ?? '',
                avatar: r.avatarUrl,
              ),
            )
            .toList();

        for (final c in _contacts) {
          _contactCache[c.id] = c;
        }
      });
    } catch (e) {
      logW('Error searching contacts: $e');
    }
  }

  void _toggleSelection(ContactItem contact) {
    setState(() {
      if (_currentSelection.contains(contact.id)) {
        _currentSelection.remove(contact.id);
      } else if (_currentSelection.length < widget.maxSelection) {
        _currentSelection.add(contact.id);
      } else {
        AppSnackbar.warning('Maximum selection reached');
      }
    });
  }

  void _handleDone() {
    final selectedContacts = _currentSelection
        .map((id) => _contactCache[id])
        .whereType<ContactItem>()
        .toList();
    Navigator.pop(context, selectedContacts);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: Material(
            color: colorScheme.surface,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Standard Header
                  StandardBottomSheetHeader(
                    title: 'Select Members',
                    subtitle: _currentSelection.isEmpty
                        ? 'Choose members to add'
                        : '${_currentSelection.length} selected (max ${widget.maxSelection})',
                    icon: Icons.group_add_outlined,
                    trailing: _currentSelection.isNotEmpty
                        ? Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilledButton(
                              onPressed: _handleDone,
                              style: FilledButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('Done'),
                            ),
                          )
                        : null,
                    showDragHandle: true,
                    showDivider: true,
                  ),

                  // Search input
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: CustomTextField(
                      controller: _searchController,
                      focusNode: _focusNode,
                      hint: 'Search by name or @username...',
                      prefixIcon: Icons.search_rounded,
                      suffixIcon: _searchController.text.isNotEmpty
                          ? Icons.clear
                          : null,
                      onSuffixIconTap: _searchController.text.isNotEmpty
                          ? () {
                              _searchController.clear();
                              _onSearch('');
                            }
                          : null,
                      onChanged: _onSearch,
                    ),
                  ),

                  // Contacts list
                  Expanded(
                    child: _isLoading
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: FuturisticLoadingIndicator(),
                            ),
                          )
                        : _contacts.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    size: 48,
                                    color: colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.5),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No contacts found',
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: scrollController,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 6,
                            ),
                            itemCount: _contacts.length,
                            itemBuilder: (context, index) {
                              final contact = _contacts[index];
                              final isSelected = _currentSelection.contains(
                                contact.id,
                              );
                              final primaryName = contact.name.isNotEmpty
                                  ? contact.name
                                  : contact.username;
                              final secondaryName =
                                  contact.name.isNotEmpty &&
                                      contact.username.isNotEmpty
                                  ? '@${contact.username}'
                                  : '';
                              final isSelf =
                                  contact.id ==
                                  Supabase.instance.client.auth.currentUser?.id;

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8.0),
                                child: Material(
                                  color: isSelected
                                      ? colorScheme.primaryContainer.withValues(
                                          alpha: 0.35,
                                        )
                                      : colorScheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(14),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () {
                                      if (isSelf) {
                                        AppSnackbar.warning(
                                          "You can't add yourself",
                                        );
                                      } else {
                                        _toggleSelection(contact);
                                      }
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        children: [
                                          UserAvatarCached(
                                            imageUrl: contact.avatar,
                                            name: primaryName,
                                            size: 46,
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Flexible(
                                                      child: Text(
                                                        primaryName,
                                                        style: theme
                                                            .textTheme
                                                            .titleMedium
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                    if (isSelf) ...[
                                                      const SizedBox(width: 8),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 6,
                                                              vertical: 2,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: colorScheme
                                                              .primaryContainer,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                4,
                                                              ),
                                                        ),
                                                        child: Text(
                                                          'You',
                                                          style: theme
                                                              .textTheme
                                                              .labelSmall
                                                              ?.copyWith(
                                                                color:
                                                                    colorScheme
                                                                        .primary,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                if (secondaryName
                                                    .isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    secondaryName,
                                                    style: theme
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: colorScheme
                                                              .onSurfaceVariant,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          Container(
                                            width: 24,
                                            height: 24,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: isSelected
                                                  ? colorScheme.primary
                                                  : Colors.transparent,
                                              border: isSelected
                                                  ? null
                                                  : Border.all(
                                                      color:
                                                          colorScheme.outline,
                                                      width: 2,
                                                    ),
                                            ),
                                            child: isSelected
                                                ? Icon(
                                                    Icons.check_rounded,
                                                    size: 16,
                                                    color:
                                                        colorScheme.onPrimary,
                                                  )
                                                : null,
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
        );
      },
    );
  }
}
