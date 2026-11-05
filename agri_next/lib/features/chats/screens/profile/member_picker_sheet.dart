import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:agri_next/widgets/custom_text_field.dart';
import 'package:agri_next/widgets/futuristic_loading_indicator.dart';
import 'package:agri_next/widgets/logger.dart';
import 'package:agri_next/widgets/app_snackbar.dart';
import '../../providers/chat_provider.dart';
import '../../widgets/common/user_avatar_cached.dart';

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

class MemberPickerSheet extends StatefulWidget {
  final List<String> initialSelectedIds;
  final int maxSelection;

  const MemberPickerSheet({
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
      builder: (context) => MemberPickerSheet(
        initialSelectedIds: initialSelectedIds,
        maxSelection: maxSelection,
      ),
    );
  }

  @override
  State<MemberPickerSheet> createState() => _MemberPickerSheetState();
}

class _MemberPickerSheetState extends State<MemberPickerSheet> {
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
      final results = await context.read<ChatProvider>().searchContacts('');
      if (mounted) {
        final contacts = results
            .map(
              (r) => ContactItem(
                id: r.id,
                name: r.title,
                username: r.subtitle ?? '',
                avatar: r.imageUrl,
              ),
            )
            .toList();

        setState(() {
          _contacts = contacts;
          _allContacts = contacts;
          for (final c in contacts) {
            _contactCache[c.id] = c;
          }
        });
      }
    } catch (e) {
      logE('Failed to load contacts for picker', error: e);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _onSearch(String query) async {
    if (query.isEmpty) {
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
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Scaffold(
            backgroundColor: isDark ? Colors.black : theme.scaffoldBackgroundColor,
            resizeToAvoidBottomInset: true,
            body: SafeArea(
              child: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Center(
                        child: Container(
                          margin: const EdgeInsets.only(top: 12, bottom: 4),
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.3,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                    SliverAppBar(
                      title: const Text('Select Members'),
                      centerTitle: true,
                      pinned: true,
                      automaticallyImplyLeading: false,
                      actions: [
                        if (_currentSelection.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: GestureDetector(
                              onTap: _currentSelection.isNotEmpty
                                  ? _handleDone
                                  : null,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF8B5CF6),
                                        Color(0xFFEC4899),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Text(
                                    'Done',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                        ).copyWith(bottom: 20),
                        child: Column(
                          children: [
                            SizedBox(height: 12),
                            if (_currentSelection.isNotEmpty)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Text(
                                    '${_currentSelection.length} selected',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            CustomTextField(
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
                          ],
                        ),
                      ),
                    ),
                    if (_isLoading)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: FuturisticLoadingIndicator(),
                          ),
                        ),
                      )
                    else if (_contacts.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.search_off_rounded,
                                  size: 48,
                                  color: isDark
                                      ? Colors.white24
                                      : Colors.black26,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'No contacts found',
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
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

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: GestureDetector(
                                onTap: () {
                                  if (contact.id ==
                                      Supabase
                                          .instance
                                          .client
                                          .auth
                                          .currentUser
                                          ?.id) {
                                    AppSnackbar.warning(
                                      "You can't add yourself",
                                    );
                                  } else {
                                    _toggleSelection(contact);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(
                                            0xFF8B5CF6,
                                          ).withValues(alpha: 0.1)
                                        : (isDark
                                              ? Colors.white.withValues(
                                                  alpha: 0.05,
                                                )
                                              : Colors.white),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(
                                              0xFF8B5CF6,
                                            ).withValues(alpha: 0.3)
                                          : (isDark
                                                ? Colors.white10
                                                : Colors.black12),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      UserAvatarCached(
                                        imageUrl: contact.avatar,
                                        name: primaryName,
                                        size: 52,
                                      ),
                                      const SizedBox(width: 16),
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
                                                              FontWeight.w600,
                                                        ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                if (contact.id ==
                                                    Supabase
                                                        .instance
                                                        .client
                                                        .auth
                                                        .currentUser
                                                        ?.id) ...[
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 8,
                                                          vertical: 2,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: theme
                                                          .colorScheme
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
                                                            color: theme
                                                                .colorScheme
                                                                .primary,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            if (secondaryName.isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                secondaryName,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      color: theme
                                                          .colorScheme
                                                          .onSurfaceVariant,
                                                    ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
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
                                          gradient: isSelected
                                              ? const LinearGradient(
                                                  colors: [
                                                    Color(0xFF8B5CF6),
                                                    Color(0xFFEC4899),
                                                  ],
                                                )
                                              : null,
                                          border: isSelected
                                              ? null
                                              : Border.all(
                                                  color: colorScheme.outline,
                                                  width: 2,
                                                ),
                                        ),
                                        child: isSelected
                                            ? const Icon(
                                                Icons.check_rounded,
                                                size: 16,
                                                color: Colors.white,
                                              )
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }, childCount: _contacts.length),
                        ),
                      ),
                    const SliverToBoxAdapter(child: SizedBox(height: 20)),
                  ],
                ),
              ),
            ),
        );
      },
    );
  }
}
