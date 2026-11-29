import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import '../../providers/chat_ui_provider.dart';
import '../../widgets/conversation/bubbles/message_bubble_base.dart';
import '../../../../widgets/app_snackbar.dart';

class ChatThemeScreen extends StatefulWidget {
  final String chatId;
  const ChatThemeScreen({super.key, required this.chatId});

  @override
  State<ChatThemeScreen> createState() => _ChatThemeScreenState();
}

class _ChatThemeScreenState extends State<ChatThemeScreen>
    with SingleTickerProviderStateMixin {
  String _selectedTheme = 'default';
  String _selectedBubbleStyle = 'modern';
  String _selectedFontSize = 'medium';

  late AnimationController _animationController;

  final List<Map<String, String>> _bubbleStyles = [
    {'id': 'whatsapp', 'name': 'Classic'},
    {'id': 'modern', 'name': 'Modern'},
    {'id': 'ios', 'name': 'Smooth'},
  ];

  final List<Map<String, String>> _fontSizes = [
    {'id': 'small', 'name': 'Small'},
    {'id': 'medium', 'name': 'Medium'},
    {'id': 'large', 'name': 'Large'},
  ];

  bool _applyToAllChats = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );

    // Initial instant read from provider
    final uiProvider = context.read<ChatUIProvider>();
    uiProvider.setActiveChatId(widget.chatId);
    _selectedTheme = uiProvider.getSelectedTheme(chatId: widget.chatId);
    _selectedBubbleStyle = uiProvider
        .getBubbleStyle(chatId: widget.chatId)
        .name;
    _selectedFontSize = uiProvider.getFontSizeId(chatId: widget.chatId);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final p = context.read<ChatUIProvider>();
        setState(() {
          _selectedTheme = p.getSelectedTheme(chatId: widget.chatId);
          _selectedBubbleStyle = p.getBubbleStyle(chatId: widget.chatId).name;
          _selectedFontSize = p.getFontSizeId(chatId: widget.chatId);
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animationController.stop();
    } else if (!_animationController.isAnimating) {
      _animationController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final selectedThemeData = ChatUIProvider.chatThemes.firstWhere(
      (t) => t['id'] == _selectedTheme,
      orElse: () => ChatUIProvider.chatThemes.first,
    );
    final activeColor = isDark
        ? selectedThemeData['color']
        : selectedThemeData['lightColor'];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              color: theme.scaffoldBackgroundColor.withValues(alpha: 0.65),
            ),
          ),
        ),
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ),
        title: Text(
          'Personalize Chat',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.5,
          ),
        ),
      ),
      body: Stack(
        children: [
          // Futuristic Ambient Glows
          Positioned(
            top: -100,
            right: -100,
            child: AnimatedBuilder(
              animation: _animationController,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(
                    20 * _animationController.value,
                    20 * _animationController.value,
                  ),
                  child: Container(
                    width: 320,
                    height: 320,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: activeColor.withValues(alpha: 0.16),
                      boxShadow: [
                        BoxShadow(
                          color: activeColor.withValues(alpha: 0.22),
                          blurRadius: 100,
                          spreadRadius: 50,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            bottom: -50,
            left: -50,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: activeColor.withValues(alpha: 0.12),
                boxShadow: [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.18),
                    blurRadius: 80,
                    spreadRadius: 40,
                  ),
                ],
              ),
            ),
          ),

          // Main Scrollable Content
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              physics: const BouncingScrollPhysics(),
              children: [
                _buildLivePreviewCard(
                  theme,
                  isDark,
                  selectedThemeData,
                  activeColor,
                ),
                const SizedBox(height: 36),
                _buildSectionTitle(
                  'Color Palette',
                  Icons.palette_rounded,
                  activeColor,
                ),
                const SizedBox(height: 14),
                _buildColorGrid(isDark),
                const SizedBox(height: 36),
                _buildSectionTitle(
                  'Bubble Aesthetic',
                  Icons.chat_bubble_rounded,
                  activeColor,
                ),
                const SizedBox(height: 14),
                _buildBubbleStyleSelector(theme, isDark, activeColor),
                const SizedBox(height: 36),
                _buildSectionTitle(
                  'Typography Size',
                  Icons.text_fields_rounded,
                  activeColor,
                ),
                const SizedBox(height: 14),
                _buildFontSizeSelector(theme, isDark, activeColor),
                const SizedBox(height: 36),
                _buildSectionTitle(
                  'Application Scope',
                  Icons.tune_rounded,
                  activeColor,
                ),
                const SizedBox(height: 14),
                _buildScopeSelector(theme, activeColor),
                const SizedBox(height: 44),

                // Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _resetToDefault,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          side: BorderSide(
                            color: theme.colorScheme.error.withValues(
                              alpha: 0.5,
                            ),
                          ),
                        ),
                        child: Text(
                          'Reset',
                          style: TextStyle(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _saveTheme,
                        style: FilledButton.styleFrom(
                          backgroundColor: activeColor,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 8,
                          shadowColor: activeColor.withValues(alpha: 0.5),
                        ),
                        child: Text(
                          _applyToAllChats
                              ? 'Apply to All Chats'
                              : 'Apply to This Chat',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Text(
          title.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildLivePreviewCard(
    ThemeData theme,
    bool isDark,
    Map<String, dynamic> themeData,
    Color activeColor,
  ) {
    // Dynamic incoming and outgoing colors matching theme
    final outgoingColor = isDark
        ? (themeData['outgoingDark'] as Color? ?? themeData['color'] as Color)
        : (themeData['outgoingLight'] as Color? ??
              themeData['lightColor'] as Color);

    final incomingColor = isDark
        ? (themeData['incomingDark'] as Color? ?? const Color(0xFF1E293B))
        : (themeData['incomingLight'] as Color? ?? const Color(0xFFF1F5F9));

    final outgoingTextColor = ChatUIProvider.getTextColorForBackground(
      outgoingColor,
    );
    final incomingTextColor = ChatUIProvider.getTextColorForBackground(
      incomingColor,
    );
    final outgoingMetaColor = ChatUIProvider.getMetaColorForBackground(
      outgoingColor,
    );
    final incomingMetaColor = ChatUIProvider.getMetaColorForBackground(
      incomingColor,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface.withValues(
              alpha: isDark ? 0.35 : 0.65,
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(
              color: activeColor.withValues(alpha: 0.35),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 20,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: activeColor.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      color: activeColor,
                      size: 17,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Live Preview',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: activeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      themeData['name'] ?? 'Theme',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: activeColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerLeft,
                child: _buildPreviewBubble(
                  isMe: false,
                  text: 'Incoming message with theme colors! 🚀',
                  color: incomingColor,
                  textColor: incomingTextColor,
                  metaColor: incomingMetaColor,
                  timeText: '10:45 AM',
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: _buildPreviewBubble(
                  isMe: true,
                  text: 'Outgoing messages look futuristic and sharp! ✨',
                  color: outgoingColor,
                  textColor: outgoingTextColor,
                  metaColor: outgoingMetaColor,
                  timeText: '10:46 AM',
                  showTicks: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewBubble({
    required bool isMe,
    required String text,
    required Color color,
    required Color textColor,
    required Color metaColor,
    required String timeText,
    bool showTicks = false,
  }) {
    final isClassic = _selectedBubbleStyle == 'whatsapp';
    final isSmooth = _selectedBubbleStyle == 'ios';

    BorderRadius borderRadius;
    if (isClassic) {
      borderRadius = BorderRadius.only(
        topLeft: const Radius.circular(16),
        topRight: const Radius.circular(16),
        bottomLeft: Radius.circular(isMe ? 16 : 4),
        bottomRight: Radius.circular(isMe ? 4 : 16),
      );
    } else if (isSmooth) {
      borderRadius = BorderRadius.only(
        topLeft: const Radius.circular(20),
        topRight: const Radius.circular(20),
        bottomLeft: Radius.circular(isMe ? 20 : 6),
        bottomRight: Radius.circular(isMe ? 6 : 20),
      );
    } else {
      borderRadius = BorderRadius.circular(22);
    }

    double fontSize = 14.5;
    if (_selectedFontSize == 'small') fontSize = 12.5;
    if (_selectedFontSize == 'large') fontSize = 17;

    return Container(
      constraints: const BoxConstraints(maxWidth: 250),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color,
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: isMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: TextStyle(
              color: textColor,
              fontSize: fontSize,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                timeText,
                style: TextStyle(
                  color: metaColor,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (showTicks) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.done_all_rounded,
                  size: 13,
                  color: textColor == Colors.white
                      ? const Color(0xFF00E5FF)
                      : const Color(0xFF0F766E),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildColorGrid(bool isDark) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: context.responsive(
          standard: 1.55,
          compact: 1.45,
          tablet: 1.8,
        ),
      ),
      itemCount: ChatUIProvider.chatThemes.length,
      itemBuilder: (context, index) {
        final themeOption = ChatUIProvider.chatThemes[index];
        final isSelected = _selectedTheme == themeOption['id'];
        final outgoing = isDark
            ? themeOption['outgoingDark']
            : themeOption['outgoingLight'];
        final incoming = isDark
            ? themeOption['incomingDark']
            : themeOption['incomingLight'];
        final primaryColor = themeOption['color'] as Color;

        return GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() => _selectedTheme = themeOption['id']);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? primaryColor.withValues(alpha: 0.14)
                  : Theme.of(
                      context,
                    ).colorScheme.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isSelected
                    ? primaryColor
                    : Theme.of(
                        context,
                      ).colorScheme.outlineVariant.withValues(alpha: 0.3),
                width: isSelected ? 2 : 1,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: primaryColor.withValues(alpha: 0.3),
                        blurRadius: 12,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                // Dual-tone pill showing incoming & outgoing colors
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.2),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: primaryColor.withValues(alpha: 0.3),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(color: incoming as Color),
                              ),
                              Expanded(
                                child: Container(color: outgoing as Color),
                              ),
                            ],
                          ),
                        ),
                        if (isSelected)
                          Center(
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black54,
                              ),
                              child: const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        themeOption['name'],
                        style: TextStyle(
                          color: isSelected
                              ? Theme.of(context).colorScheme.onSurface
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: isSelected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          fontSize: 13,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        themeOption['tagline'] ?? '',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.75),
                          fontSize: 10.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBubbleStyleSelector(
    ThemeData theme,
    bool isDark,
    Color activeColor,
  ) {
    return Row(
      children: _bubbleStyles.map((style) {
        final isSelected = _selectedBubbleStyle == style['id'];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: style == _bubbleStyles.last ? 0 : 10,
            ),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedBubbleStyle = style['id']!);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: isSelected
                      ? activeColor
                      : theme.colorScheme.surface.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isSelected
                        ? activeColor
                        : theme.colorScheme.outlineVariant.withValues(
                            alpha: 0.4,
                          ),
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: activeColor.withValues(alpha: 0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  style['name']!,
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected
                        ? Colors.white
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildFontSizeSelector(
    ThemeData theme,
    bool isDark,
    Color activeColor,
  ) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: _fontSizes.map((size) {
          final isSelected = _selectedFontSize == size['id'];
          return Expanded(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _selectedFontSize = size['id']!);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected ? activeColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: activeColor.withValues(alpha: 0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  size['name']!,
                  style: TextStyle(
                    color: isSelected
                        ? Colors.white
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildScopeSelector(ThemeData theme, Color activeColor) {
    return Row(
      children: [
        // Option 1: This Chat Only
        Expanded(
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _applyToAllChats = false);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: !_applyToAllChats
                    ? activeColor.withValues(alpha: 0.16)
                    : theme.colorScheme.surface.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: !_applyToAllChats
                      ? activeColor
                      : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
                  width: !_applyToAllChats ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 18,
                        color: !_applyToAllChats
                            ? activeColor
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'This Chat Only',
                          style: TextStyle(
                            fontWeight: !_applyToAllChats
                                ? FontWeight.w800
                                : FontWeight.w600,
                            fontSize: 13,
                            color: !_applyToAllChats
                                ? activeColor
                                : theme.colorScheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Independent to this chat',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Option 2: All Chats
        Expanded(
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _applyToAllChats = true);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: _applyToAllChats
                    ? activeColor.withValues(alpha: 0.16)
                    : theme.colorScheme.surface.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _applyToAllChats
                      ? activeColor
                      : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
                  width: _applyToAllChats ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.public_rounded,
                        size: 18,
                        color: _applyToAllChats
                            ? activeColor
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'All Chats',
                          style: TextStyle(
                            fontWeight: _applyToAllChats
                                ? FontWeight.w800
                                : FontWeight.w600,
                            fontSize: 13,
                            color: _applyToAllChats
                                ? activeColor
                                : theme.colorScheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Global default for all',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.8,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _saveTheme() {
    HapticFeedback.mediumImpact();
    final uiProvider = context.read<ChatUIProvider>();

    final style = BubbleStyle.values.firstWhere(
      (e) => e.name == _selectedBubbleStyle,
      orElse: () => BubbleStyle.modern,
    );

    uiProvider.applyThemeSettings(
      themeId: _selectedTheme,
      bubbleStyle: style,
      fontSizeId: _selectedFontSize,
      chatId: widget.chatId,
      global: _applyToAllChats,
    );

    AppSnackbar.success(
      _applyToAllChats
          ? 'Theme applied as default for all chats!'
          : 'Theme applied to this chat!',
    );
    Navigator.pop(context);
  }

  void _resetToDefault() {
    HapticFeedback.mediumImpact();
    setState(() {
      _selectedTheme = 'default';
      _selectedBubbleStyle = 'modern';
      _selectedFontSize = 'medium';
    });

    final uiProvider = context.read<ChatUIProvider>();
    uiProvider.resetChatTheme(chatId: widget.chatId, global: _applyToAllChats);

    AppSnackbar.success(
      _applyToAllChats
          ? 'Reset defaults for all chats'
          : 'Reset theme for this chat',
    );
  }
}
