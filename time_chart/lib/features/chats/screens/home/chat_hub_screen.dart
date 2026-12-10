// ============================================================
// CHAT HUB SCREEN — Fully self-contained
// Uses custom AppSnackbar & logE
// Proper SafeArea / status bar handling
// ✅ Underline tabs, full labels, zero dead space
// ✅ Null-safe data access (fixes 'Null is not a subtype of String')
// ============================================================

import 'dart:ui';

import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../widgets/logger.dart';
import '../../../../widgets/custom_text_field.dart';
import '../../providers/chat_provider.dart';
import '../../../../subscription/services/entitlement_guard.dart';
import '../../../../core/utils/security_service.dart';
import '../../../../user_settings/providers/settings_provider.dart';
import '../../../../config/pin_entry_screen.dart';
import 'chat_list_filter_screen.dart';
import '../../bottom_sheets/more_options_bottom_sheet.dart';

enum ChatHubTab { personal, groups, communities }

class ChatHubScreen extends StatefulWidget {
  final ChatHubTab initialTab;
  const ChatHubScreen({super.key, this.initialTab = ChatHubTab.personal});

  @override
  State<ChatHubScreen> createState() => _ChatHubScreenState();
}

class _ChatHubScreenState extends State<ChatHubScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  // ── Controllers ──────────────────────────────────────
  late TabController _tabController;
  late AnimationController _fabController;
  late AnimationController _badgeBounceController;

  // ── Animations ───────────────────────────────────────
  late Animation<double> _fabScaleAnimation;
  late Animation<double> _fabRotationAnimation;
  late Animation<double> _badgeBounceAnimation;

  // ── State ────────────────────────────────────────────
  late ChatHubTab _currentTab;
  bool _isSearching = false;
  bool _isLocked = false;
  bool _isCheckingLock = true;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  int _previousUnreadCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkLockStatus();

    _currentTab = widget.initialTab;
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: _currentTab.index,
    )..addListener(_onTabChanged);

    _fabController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fabScaleAnimation = CurvedAnimation(
      parent: _fabController,
      curve: Curves.elasticOut,
    );
    _fabRotationAnimation = Tween<double>(begin: -0.25, end: 0.0).animate(
      CurvedAnimation(parent: _fabController, curve: Curves.easeOutCubic),
    );

    _badgeBounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _badgeBounceAnimation = Tween<double>(begin: 1.0, end: 1.4).animate(
      CurvedAnimation(parent: _badgeBounceController, curve: Curves.elasticOut),
    );

    _searchController.addListener(() => setState(() {}));
    _fabController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initChatList();
    });
  }

  void _initChatList() {
    try {
      final chatProvider = context.read<ChatProvider>();
      final userId =
          (chatProvider.currentUserId != null &&
              chatProvider.currentUserId!.isNotEmpty)
          ? chatProvider.currentUserId
          : Supabase.instance.client.auth.currentUser?.id;
      if (userId != null &&
          userId.isNotEmpty &&
          (chatProvider.currentUserId != userId ||
              (chatProvider.chats.isEmpty && !chatProvider.isLoading))) {
        chatProvider.initialize(userId: userId, force: true);
      }
    } catch (e) {
      // ✅ Uses your custom logE helper
      logE('ChatHub init error: $e');
    }
  }

  Future<void> _checkLockStatus() async {
    if (SecurityService().isModuleUnlocked('chat')) {
      if (mounted) setState(() => _isCheckingLock = false);
      return;
    }

    final hasPin = await SecurityService().hasPinForModule('chat');
    final isDirectEnabled = await SecurityService().isModuleLockEnabled('chat');
    if (!mounted) return;

    final security = context.read<SettingsProvider>().security;
    final bool requireLock =
        hasPin && (security.requireAuthFor.chat || isDirectEnabled);

    if (mounted) {
      setState(() {
        _isLocked = requireLock;
        _isCheckingLock = false;
      });
    }
  }

  void _onUnlocked() {
    if (mounted) {
      setState(() => _isLocked = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _fabController.dispose();
    _badgeBounceController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _fabController.forward(from: 0.0);
    }
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) {
      setState(() => _currentTab = ChatHubTab.values[_tabController.index]);
      HapticFeedback.selectionClick();
      _fabController.forward(from: 0.65);
    }
  }

  void _onNewChatPressed() {
    HapticFeedback.lightImpact();

    if (_currentTab == ChatHubTab.groups) {
      if (!EntitlementGuard.canCreateGroupChat(context: context)) {
        return;
      }
    } else if (_currentTab == ChatHubTab.communities) {
      final chatProvider = context.read<ChatProvider>();
      if (!EntitlementGuard.canCreateCommunity(
        context: context,
        existingCreatedCommunities: chatProvider.myCreatedCommunitiesCount,
      )) {
        return;
      }
    }

    final routes = {
      ChatHubTab.personal: 'newChatScreen',
      ChatHubTab.groups: 'createGroupScreen',
      ChatHubTab.communities: 'createCommunityScreen',
    };
    context.pushNamed(routes[_currentTab]!);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _fabController.forward(from: 0.0);
    });
  }

  void _openSearch() {
    HapticFeedback.lightImpact();
    setState(() => _isSearching = true);
    Future.delayed(
      const Duration(milliseconds: 120),
      () => _searchFocusNode.requestFocus(),
    );
  }

  void _closeSearch() {
    HapticFeedback.lightImpact();
    _searchFocusNode.unfocus();
    setState(() {
      _isSearching = false;
      _searchController.clear();
    });
  }

  void _checkUnreadBounce(int newCount) {
    if (newCount > _previousUnreadCount && newCount > 0) {
      _badgeBounceController.forward(from: 0.0);
    }
    _previousUnreadCount = newCount;
  }

  // ============================================================
  // BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final statusBarHeight = MediaQuery.of(context).padding.top;

    if (_isCheckingLock) {
      return const Scaffold(body: Center(child: FuturisticLoadingIndicator()));
    }

    if (_isLocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('Chats Locked'), elevation: 0),
        body: PinEntryScreen(
          title: 'Chats Locked',
          message: 'Enter 4-digit PIN to access messages',
          isSettingPin: false,
          moduleKey: 'chat',
          onSuccess: _onUnlocked,
        ),
      );
    }

    return Consumer<ChatProvider>(
      builder: (context, chatProvider, _) {
        final isConnected = chatProvider.isConnected;
        final unreadCount = chatProvider.totalUnreadCount;
        _checkUnreadBounce(unreadCount);

        return AnnotatedRegion<SystemUiOverlayStyle>(
          // ✅ Status bar icons are light/dark based on theme — no background color
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: theme.brightness == Brightness.dark
                ? Brightness.light
                : Brightness.dark,
            systemNavigationBarColor: colorScheme.surface,
          ),
          child: SafeArea(
            top: false,
            child: Scaffold(
              // ✅ resizeToAvoidBottomInset prevents keyboard layout jumps
              resizeToAvoidBottomInset: true,
              backgroundColor: theme.scaffoldBackgroundColor,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // --- Header Block (Surface Color) ---
                  Container(
                    color: colorScheme.surface,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Manual top padding for status bar
                        SizedBox(height: statusBarHeight),

                        // App bar
                        _AppBarContent(
                          currentTab: _currentTab,
                          isSearching: _isSearching,
                          searchController: _searchController,
                          searchFocusNode: _searchFocusNode,
                          unreadCount: unreadCount,
                          isConnected: isConnected,
                          badgeBounceAnimation: _badgeBounceAnimation,
                          onSearch: _openSearch,
                          onCloseSearch: _closeSearch,
                          onMore: () =>
                              _showMoreOptions(context, colorScheme, theme),
                          getTitle: _getTitle,
                          getSearchHint: _getSearchHint,
                          onSearchSubmit: (query) {
                            if (query.isNotEmpty) {
                              context.pushNamed(
                                'searchUsersScreen',
                                extra: query,
                              );
                              _closeSearch();
                            }
                          },
                        ),

                        // Offline banner (inside surface block)
                        if (!isConnected) _buildOfflineBanner(colorScheme),

                        // Tab bar
                        _buildTabBar(colorScheme),

                        // Hairline separator
                        Container(
                          height: 0.5,
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // --- Content Block (Scaffold Background) ---
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: const [
                        ChatListFilterScreen(
                          filterType: ChatListFilterType.personal,
                        ),
                        ChatListFilterScreen(
                          filterType: ChatListFilterType.groups,
                        ),
                        ChatListFilterScreen(
                          filterType: ChatListFilterType.communities,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              floatingActionButton: _isSearching
                  ? null
                  : _buildFAB(colorScheme),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // TAB BAR — clean underline, full labels, animated color
  // ============================================================
  Widget _buildTabBar(ColorScheme colorScheme) {
    final activeColor = _tabColor(colorScheme);
    return AnimatedTheme(
      duration: const Duration(milliseconds: 300),
      data: Theme.of(context).copyWith(
        tabBarTheme: TabBarThemeData(
          labelColor: activeColor,
          unselectedLabelColor: colorScheme.onSurfaceVariant.withValues(
            alpha: 0.6,
          ),
          indicatorColor: activeColor,
        ),
      ),
      child: SizedBox(
        height: 46,
        child: TabBar(
          controller: _tabController,
          indicator: UnderlineTabIndicator(
            borderSide: BorderSide(color: activeColor, width: 3),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
            insets: const EdgeInsets.symmetric(horizontal: 8),
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          splashBorderRadius: BorderRadius.circular(6),
          labelColor: activeColor,
          unselectedLabelColor: colorScheme.onSurfaceVariant.withValues(
            alpha: 0.6,
          ),
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            letterSpacing: 0.1,
          ),
          unselectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 13,
          ),
          tabs: [
            _Tab(icon: Icons.chat_bubble_rounded, label: 'Personal'),
            _Tab(icon: Icons.group_rounded, label: 'Groups'),
            _Tab(icon: Icons.public_rounded, label: 'Communities'),
          ],
        ),
      ),
    );
  }

  // ── Offline banner ────────────────────────────────────
  Widget _buildOfflineBanner(ColorScheme colorScheme) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 2),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: FuturisticLoadingIndicator(
              strokeWidth: 2,
              color: colorScheme.error,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Reconnecting… Check your internet connection.',
              style: TextStyle(
                color: colorScheme.error,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── FAB ───────────────────────────────────────────────
  Widget _buildFAB(ColorScheme colorScheme) {
    final color = _tabColor(colorScheme);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // ── Futuristic Glowing Nova AI FAB (Stacked on top) ──
        const _NovaAiFab(),
        const SizedBox(height: 12),

        // ── Main Tab FAB ──
        ScaleTransition(
          scale: _fabScaleAnimation,
          child: RotationTransition(
            turns: _fabRotationAnimation,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.38),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: FloatingActionButton.extended(
                heroTag: 'chat_hub_new_chat_fab',
                onPressed: _onNewChatPressed,
                backgroundColor: color,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: Icon(_fabIcon(), key: ValueKey(_currentTab)),
                ),
                label: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    _fabLabel(),
                    key: ValueKey('lbl_$_currentTab'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── More options sheet ────────────────────────────────
  void _showMoreOptions(
    BuildContext context,
    ColorScheme colorScheme,
    ThemeData theme,
  ) {
    MoreOptionsSheet.show(context, colorScheme: colorScheme, theme: theme);
  }

  // ── Lookup helpers ────────────────────────────────────
  Color _tabColor(ColorScheme c) => c.primary;

  String _getTitle() => switch (_currentTab) {
    ChatHubTab.personal => 'Chats',
    ChatHubTab.groups => 'Groups',
    ChatHubTab.communities => 'Communities',
  };

  String _getSearchHint() => switch (_currentTab) {
    ChatHubTab.personal => 'Search chats…',
    ChatHubTab.groups => 'Search groups…',
    ChatHubTab.communities => 'Search communities…',
  };

  IconData _fabIcon() => switch (_currentTab) {
    ChatHubTab.personal => Icons.add_comment_rounded,
    ChatHubTab.groups => Icons.group_add_rounded,
    ChatHubTab.communities => Icons.public_rounded,
  };

  String _fabLabel() => switch (_currentTab) {
    ChatHubTab.personal => 'New Chat',
    ChatHubTab.groups => 'New Group',
    ChatHubTab.communities => 'New Community',
  };
}

// ============================================================
// APP BAR WIDGET — extracted for clarity
// ✅ Handles both search and normal mode cleanly
// ============================================================
class _AppBarContent extends StatelessWidget {
  const _AppBarContent({
    required this.currentTab,
    required this.isSearching,
    required this.searchController,
    required this.searchFocusNode,
    required this.unreadCount,
    required this.isConnected,
    required this.badgeBounceAnimation,
    required this.onSearch,
    required this.onCloseSearch,
    required this.onMore,
    required this.getTitle,
    required this.getSearchHint,
    required this.onSearchSubmit,
  });

  final ChatHubTab currentTab;
  final bool isSearching;
  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final int unreadCount;
  final bool isConnected;
  final Animation<double> badgeBounceAnimation;
  final VoidCallback onSearch;
  final VoidCallback onCloseSearch;
  final VoidCallback onMore;
  final String Function() getTitle;
  final String Function() getSearchHint;
  final ValueChanged<String> onSearchSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        transitionBuilder: (child, anim) =>
            FadeTransition(opacity: anim, child: child),
        child: isSearching
            ? _SearchBar(
                key: const ValueKey('search'),
                controller: searchController,
                focusNode: searchFocusNode,
                hint: getSearchHint(),
                colorScheme: colorScheme,
                theme: theme,
                onClose: onCloseSearch,
                onSubmit: onSearchSubmit,
              )
            : _NormalBar(
                key: const ValueKey('normal'),
                currentTab: currentTab,
                unreadCount: unreadCount,
                isConnected: isConnected,
                badgeBounceAnimation: badgeBounceAnimation,
                title: getTitle(),
                colorScheme: colorScheme,
                theme: theme,
                onSearch: onSearch,
                onMore: onMore,
              ),
      ),
    );
  }
}

// ── Normal app bar row ────────────────────────────────
class _NormalBar extends StatelessWidget {
  const _NormalBar({
    super.key,
    required this.currentTab,
    required this.unreadCount,
    required this.isConnected,
    required this.badgeBounceAnimation,
    required this.title,
    required this.colorScheme,
    required this.theme,
    required this.onSearch,
    required this.onMore,
  });

  final ChatHubTab currentTab;
  final int unreadCount;
  final bool isConnected;
  final Animation<double> badgeBounceAnimation;
  final String title;
  final ColorScheme colorScheme;
  final ThemeData theme;
  final VoidCallback onSearch;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          Container(
            height: 38,
            width: 38,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.12),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Image.asset(
              'assets/icons/splash_logo.png',
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(width: 10),
          // ── Title + status dot ──
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    title,
                    key: ValueKey(title),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 21,
                      letterSpacing: -0.3,
                      height: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                _OnlineDot(isConnected: isConnected, colorScheme: colorScheme),
              ],
            ),
          ),

          // ── Unread badge ──
          if (unreadCount > 0) ...[
            _Badge(
              count: unreadCount,
              colorScheme: colorScheme,
              badgeBounceAnimation: badgeBounceAnimation,
            ),
            const SizedBox(width: 8),
          ],

          // ── Search button ──
          _IconBtn(
            icon: Icons.search_rounded,
            onTap: onSearch,
            colorScheme: colorScheme,
          ),
          const SizedBox(width: 8),

          // ── More button ──
          _IconBtn(
            icon: Icons.more_vert_rounded,
            onTap: onMore,
            colorScheme: colorScheme,
          ),
        ],
      ),
    );
  }
}

// ── Search bar ────────────────────────────────────────
class _SearchBar extends StatelessWidget {
  const _SearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.hint,
    required this.colorScheme,
    required this.theme,
    required this.onClose,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String hint;
  final ColorScheme colorScheme;
  final ThemeData theme;
  final VoidCallback onClose;
  final ValueChanged<String> onSubmit;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: CustomTextField(
        controller: controller,
        focusNode: focusNode,
        hint: hint,
        prefixIcon: Icons.arrow_back_rounded,
        onPrefixIconTap: onClose,
        showClearButton: true,
        onSubmitted: onSubmit,
        isDense: true,
        showBorder: true,
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderColor: colorScheme.primary.withValues(alpha: 0.45),
        focusedBorderColor: colorScheme.primary,
        borderRadius: BorderRadius.circular(26),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        style: TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 15,
          color: colorScheme.onSurface,
        ),
        hintStyle: TextStyle(
          color: colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
          fontSize: 15,
        ),
      ),
    );
  }
}

// ── Online dot ────────────────────────────────────────
class _OnlineDot extends StatelessWidget {
  const _OnlineDot({required this.isConnected, required this.colorScheme});
  final bool isConnected;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    final color = isConnected ? Colors.green : colorScheme.error;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 700),
          builder: (_, v, _) => Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: v),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.45 * v),
                  blurRadius: 5,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          isConnected ? 'Online' : 'Connecting…',
          style: TextStyle(
            color: isConnected ? Colors.green.shade500 : colorScheme.error,
            fontWeight: FontWeight.w600,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

// ── Unread badge button ───────────────────────────────
class _Badge extends StatelessWidget {
  const _Badge({
    required this.count,
    required this.colorScheme,
    this.badgeBounceAnimation,
  });
  final int count;
  final ColorScheme colorScheme;
  final Animation<double>? badgeBounceAnimation;

  @override
  Widget build(BuildContext context) {
    Widget badgeDot = Container(
      constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
      decoration: BoxDecoration(
        color: colorScheme.primary,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorScheme.surface, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: TextStyle(
          color: colorScheme.onPrimary,
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          height: 1.1,
        ),
      ),
    );

    if (badgeBounceAnimation != null) {
      badgeDot = ScaleTransition(scale: badgeBounceAnimation!, child: badgeDot);
    }

    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () {},
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.notifications_rounded,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
              if (count > 0) Positioned(top: 4, right: 4, child: badgeDot),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Icon button ───────────────────────────────────────
class _IconBtn extends StatelessWidget {
  const _IconBtn({
    required this.icon,
    required this.onTap,
    required this.colorScheme,
  });
  final IconData icon;
  final VoidCallback onTap;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 20, color: colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

// ── Tab widget ────────────────────────────────────────
class _Tab extends StatelessWidget {
  const _Tab({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tab(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15),
          const SizedBox(width: 5),
          Flexible(
            child: Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
          ),
        ],
      ),
    );
  }
}

// ── Futuristic Glowing Nova AI FAB with Animated Border & Transparent Glass ──
class _NovaAiFab extends StatefulWidget {
  const _NovaAiFab();

  @override
  State<_NovaAiFab> createState() => _NovaAiFabState();
}

class _NovaAiFabState extends State<_NovaAiFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _glowAnimation;
  late final Animation<double> _sparkleRotation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );

    _glowAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: 0.35,
          end: 0.85,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.85,
          end: 0.35,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
    ]).animate(_controller);

    _sparkleRotation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(
          begin: -0.06,
          end: 0.06,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween(
          begin: 0.06,
          end: -0.06,
        ).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
    ]).animate(_controller);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_controller.isAnimating) _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTap() {
    HapticFeedback.mediumImpact();
    context.push('/aiChat');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final glow = _glowAnimation.value;
        return Tooltip(
          message: 'Chat with Nova AI Assistant',
          child: AnimatedScale(
            scale: _isPressed ? 0.92 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: GestureDetector(
              onTapDown: (_) => setState(() => _isPressed = true),
              onTapUp: (_) => setState(() => _isPressed = false),
              onTapCancel: () => setState(() => _isPressed = false),
              onTap: _onTap,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    // Dynamic outer ambient glow matching the animated border
                    BoxShadow(
                      color: const Color(
                        0xFF8B5CF6,
                      ).withValues(alpha: glow * 0.35),
                      blurRadius: 16 + (glow * 6),
                      spreadRadius: glow * 1.5,
                      offset: const Offset(0, 3),
                    ),
                    BoxShadow(
                      color: const Color(
                        0xFF00F2FE,
                      ).withValues(alpha: glow * 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: CustomPaint(
                  painter: _AnimatedGradientBorderPainter(
                    animationValue: _controller.value,
                    strokeWidth: 1.8,
                    radius: 22,
                    glowOpacity: glow,
                    colors: const [
                      Color(0xFF00F2FE), // Cyan
                      Color(0xFF8B5CF6), // Royal Violet
                      Color(0xFFEC4899), // Neon Pink
                      Color(0xFF6366F1), // Electric Indigo
                      Color(0xFF00F2FE), // Cyan wrap
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        color: isDark
                            ? const Color(0xFF0F172A).withValues(alpha: 0.52)
                            : Colors.white.withValues(alpha: 0.62),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Animated sparkling icon
                            RotationTransition(
                              turns: _sparkleRotation,
                              child: Container(
                                padding: const EdgeInsets.all(4.5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : const Color(
                                          0xFF6366F1,
                                        ).withValues(alpha: 0.12),
                                ),
                                child: Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 15,
                                  color: isDark
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF4F46E5),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),

                            // Futuristic Label
                            Text(
                              'Nova AI',
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Animated Gradient Border Painter ──────────────────
class _AnimatedGradientBorderPainter extends CustomPainter {
  final double animationValue;
  final double strokeWidth;
  final double radius;
  final List<Color> colors;
  final double glowOpacity;

  _AnimatedGradientBorderPainter({
    required this.animationValue,
    required this.strokeWidth,
    required this.radius,
    required this.colors,
    required this.glowOpacity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(radius),
    );

    final shader = SweepGradient(
      colors: colors,
      transform: GradientRotation(animationValue * 6.283185307179586),
    ).createShader(rect);

    // Glowing border blur
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth + 2.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5)
      ..color = Colors.white.withValues(alpha: glowOpacity)
      ..shader = shader;
    canvas.drawRRect(rrect, glowPaint);

    // Crisp animated neon border stroke
    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = shader;
    canvas.drawRRect(rrect, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _AnimatedGradientBorderPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.glowOpacity != glowOpacity;
  }
}
