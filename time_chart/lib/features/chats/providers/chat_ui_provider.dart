import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/conversation/bubbles/message_bubble_base.dart';

class ChatUIProvider extends ChangeNotifier {
  static const String defaultDarkWallpaperPath =
      'assets/chat_wallpaper/default_wallpaper_1.png';
  static const String defaultLightWallpaperPath =
      'assets/chat_wallpaper/default_wallpaper_2.png';

  // Fallback constant for backward compatibility
  static const String defaultWallpaperPath = defaultDarkWallpaperPath;

  static String getDefaultWallpaperForBrightness(Brightness brightness) {
    return brightness == Brightness.dark
        ? defaultDarkWallpaperPath
        : defaultLightWallpaperPath;
  }

  static String getDefaultWallpaper(BuildContext context) {
    return getDefaultWallpaperForBrightness(Theme.of(context).brightness);
  }

  // Global default settings
  String? _globalWallpaper;
  String _globalTheme = 'default';
  BubbleStyle _globalBubbleStyle = BubbleStyle.modern;
  String _globalFontSizeId = 'medium';
  Color? _globalOutgoingColor;
  Color? _globalIncomingColor;

  // In-memory per-chat overrides: guarantees 100% independent behavior per chat
  final Map<String, String?> _chatWallpapers = {};
  final Map<String, String> _chatThemes = {};
  final Map<String, BubbleStyle> _chatBubbleStyles = {};
  final Map<String, String> _chatFontSizes = {};
  final Map<String, Color?> _chatOutgoingColors = {};
  final Map<String, Color?> _chatIncomingColors = {};

  SharedPreferences? _prefs;
  bool _initialized = false;
  bool _isDisposed = false;
  String? _activeChatId;

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  bool get initialized => _initialized;
  String? get wallpaperId => getWallpaperId(chatId: _activeChatId);
  String get selectedTheme => getSelectedTheme(chatId: _activeChatId);
  BubbleStyle get bubbleStyle => getBubbleStyle(chatId: _activeChatId);
  String get fontSize => getFontSizeId(chatId: _activeChatId);
  double get fontSizeValue => getFontSizeValue(chatId: _activeChatId);
  String? get activeChatId => _activeChatId;

  Color? get customOutgoingColor =>
      getCustomOutgoingColor(chatId: _activeChatId);
  Color? get customIncomingColor =>
      getCustomIncomingColor(chatId: _activeChatId);

  Future<SharedPreferences> _ensurePrefs() async {
    _prefs ??= await SharedPreferences.getInstance();
    return _prefs!;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    final prefs = await _ensurePrefs();
    _loadFromPrefs(prefs, _activeChatId);
    _initialized = true;
    notifyListeners();
  }

  void _loadFromPrefs(SharedPreferences prefs, String? chatId) {
    // 1. Load global defaults
    _globalWallpaper = prefs.getString('chat_wallpaper_id');
    _globalTheme = prefs.getString('chat_theme') ?? 'default';
    _globalBubbleStyle = BubbleStyle.values.firstWhere(
      (e) => e.name == (prefs.getString('chat_bubble_style') ?? 'modern'),
      orElse: () => BubbleStyle.modern,
    );
    _globalFontSizeId = prefs.getString('chat_font_size_id') ?? 'medium';

    final outInt = prefs.getInt('chat_outgoing_color');
    _globalOutgoingColor = outInt != null ? Color(outInt) : null;

    final inInt = prefs.getInt('chat_incoming_color');
    _globalIncomingColor = inInt != null ? Color(inInt) : null;

    // 2. Load active chat overrides if specified
    if (chatId != null && chatId.isNotEmpty) {
      final chatWp = prefs.getString('chat_wallpaper_$chatId');
      if (chatWp != null) _chatWallpapers[chatId] = chatWp;

      final chatTh = prefs.getString('chat_theme_$chatId');
      if (chatTh != null) _chatThemes[chatId] = chatTh;

      final chatSt = prefs.getString('chat_bubble_style_$chatId');
      if (chatSt != null) {
        _chatBubbleStyles[chatId] = BubbleStyle.values.firstWhere(
          (e) => e.name == chatSt,
          orElse: () => BubbleStyle.modern,
        );
      }

      final chatFs = prefs.getString('chat_font_size_id_$chatId');
      if (chatFs != null) _chatFontSizes[chatId] = chatFs;

      final chatOut = prefs.getInt('chat_outgoing_color_$chatId');
      if (chatOut != null) _chatOutgoingColors[chatId] = Color(chatOut);

      final chatIn = prefs.getInt('chat_incoming_color_$chatId');
      if (chatIn != null) _chatIncomingColors[chatId] = Color(chatIn);
    }
  }

  Future<void> setActiveChatId(String chatId) async {
    _activeChatId = chatId;
    final prefs = await _ensurePrefs();
    _loadFromPrefs(prefs, chatId);
    notifyListeners();
  }

  // --- Theme & Wallpaper Getters with per-chat resolution ---

  String? getWallpaperId({String? chatId}) {
    final id = (chatId != null && chatId.isNotEmpty) ? chatId : _activeChatId;
    if (id != null && id.isNotEmpty) {
      if (_chatWallpapers.containsKey(id)) {
        return _chatWallpapers[id] ?? _globalWallpaper ?? 'default';
      }
      final diskVal = _prefs?.getString('chat_wallpaper_$id');
      if (diskVal != null) {
        _chatWallpapers[id] = diskVal;
        return diskVal;
      }
    }
    return _globalWallpaper ??
        _prefs?.getString('chat_wallpaper_id') ??
        'default';
  }

  String getSelectedTheme({String? chatId}) {
    final id = (chatId != null && chatId.isNotEmpty) ? chatId : _activeChatId;
    if (id != null && id.isNotEmpty) {
      if (_chatThemes.containsKey(id)) {
        return _chatThemes[id]!;
      }
      final diskVal = _prefs?.getString('chat_theme_$id');
      if (diskVal != null) {
        _chatThemes[id] = diskVal;
        return diskVal;
      }
    }
    return _globalTheme;
  }

  BubbleStyle getBubbleStyle({String? chatId}) {
    final id = (chatId != null && chatId.isNotEmpty) ? chatId : _activeChatId;
    if (id != null && id.isNotEmpty) {
      if (_chatBubbleStyles.containsKey(id)) {
        return _chatBubbleStyles[id]!;
      }
      final diskVal = _prefs?.getString('chat_bubble_style_$id');
      if (diskVal != null) {
        final style = BubbleStyle.values.firstWhere(
          (e) => e.name == diskVal,
          orElse: () => BubbleStyle.modern,
        );
        _chatBubbleStyles[id] = style;
        return style;
      }
    }
    return _globalBubbleStyle;
  }

  String getFontSizeId({String? chatId}) {
    final id = (chatId != null && chatId.isNotEmpty) ? chatId : _activeChatId;
    if (id != null && id.isNotEmpty) {
      if (_chatFontSizes.containsKey(id)) {
        return _chatFontSizes[id]!;
      }
      final diskVal = _prefs?.getString('chat_font_size_id_$id');
      if (diskVal != null) {
        _chatFontSizes[id] = diskVal;
        return diskVal;
      }
    }
    return _globalFontSizeId;
  }

  double getFontSizeValue({String? chatId}) {
    final sizeId = getFontSizeId(chatId: chatId);
    switch (sizeId) {
      case 'small':
        return 13.0;
      case 'large':
        return 18.0;
      default:
        return 15.5;
    }
  }

  Color? getCustomOutgoingColor({String? chatId}) {
    final id = (chatId != null && chatId.isNotEmpty) ? chatId : _activeChatId;
    if (id != null && id.isNotEmpty) {
      if (_chatOutgoingColors.containsKey(id)) {
        return _chatOutgoingColors[id];
      }
      final diskVal = _prefs?.getInt('chat_outgoing_color_$id');
      if (diskVal != null) {
        final c = Color(diskVal);
        _chatOutgoingColors[id] = c;
        return c;
      }
    }
    return _globalOutgoingColor;
  }

  Color? getCustomIncomingColor({String? chatId}) {
    final id = (chatId != null && chatId.isNotEmpty) ? chatId : _activeChatId;
    if (id != null && id.isNotEmpty) {
      if (_chatIncomingColors.containsKey(id)) {
        return _chatIncomingColors[id];
      }
      final diskVal = _prefs?.getInt('chat_incoming_color_$id');
      if (diskVal != null) {
        final c = Color(diskVal);
        _chatIncomingColors[id] = c;
        return c;
      }
    }
    return _globalIncomingColor;
  }

  // Futuristic Presets with rich high-contrast colors
  static const List<Map<String, dynamic>> chatThemes = [
    {
      'id': 'cyber',
      'name': 'Cyber Neon',
      'tagline': 'Luminous cyan & deep navy',
      'color': Color(0xFF00E5FF), // Cyan
      'lightColor': Color(0xFF0891B2),
      'outgoingDark': Color(0xFF00E5FF),
      'outgoingLight': Color(0xFF0891B2),
      'incomingDark': Color(0xFF0E1A2F),
      'incomingLight': Color(0xFFE0F2FE),
      'accentColor': Color(0xFF00E5FF),
    },
    {
      'id': 'electric',
      'name': 'Deep Nebula',
      'tagline': 'Electric violet & cosmic void',
      'color': Color(0xFF8B5CF6), // Violet
      'lightColor': Color(0xFF7C3AED),
      'outgoingDark': Color(0xFF8B5CF6),
      'outgoingLight': Color(0xFF7C3AED),
      'incomingDark': Color(0xFF1E1430),
      'incomingLight': Color(0xFFF3E8FF),
      'accentColor': Color(0xFFA855F7),
    },
    {
      'id': 'emerald',
      'name': 'Matrix Mint',
      'tagline': 'Cyber mint & stealth forest',
      'color': Color(0xFF10B981), // Emerald
      'lightColor': Color(0xFF059669),
      'outgoingDark': Color(0xFF10B981),
      'outgoingLight': Color(0xFF059669),
      'incomingDark': Color(0xFF092318),
      'incomingLight': Color(0xFFECFDF5),
      'accentColor': Color(0xFF34D399),
    },
    {
      'id': 'neon',
      'name': 'Synthwave Pink',
      'tagline': 'Hyper fuchsia & plum shadows',
      'color': Color(0xFFD946EF), // Fuchsia
      'lightColor': Color(0xFFC026D3),
      'outgoingDark': Color(0xFFD946EF),
      'outgoingLight': Color(0xFFC026D3),
      'incomingDark': Color(0xFF281129),
      'incomingLight': Color(0xFFFAE8FF),
      'accentColor': Color(0xFFE879F9),
    },
    {
      'id': 'amber',
      'name': 'Solar Flare',
      'tagline': 'Luminous amber & obsidian bronze',
      'color': Color(0xFFF59E0B), // Amber
      'lightColor': Color(0xFFD97706),
      'outgoingDark': Color(0xFFF59E0B),
      'outgoingLight': Color(0xFFD97706),
      'incomingDark': Color(0xFF2B1F0E),
      'incomingLight': Color(0xFFFEF3C7),
      'accentColor': Color(0xFFFBBF24),
    },
    {
      'id': 'crimson',
      'name': 'Laser Crimson',
      'tagline': 'Vivid hyper rose & dark ruby',
      'color': Color(0xFFF43F5E), // Rose Red
      'lightColor': Color(0xFFE11D48),
      'outgoingDark': Color(0xFFF43F5E),
      'outgoingLight': Color(0xFFE11D48),
      'incomingDark': Color(0xFF2B0F16),
      'incomingLight': Color(0xFFFFE4E6),
      'accentColor': Color(0xFFFB7185),
    },
    {
      'id': 'obsidian',
      'name': 'Stealth Carbon',
      'tagline': 'Matte slate & deep void',
      'color': Color(0xFF334155), // Slate
      'lightColor': Color(0xFF1E293B),
      'outgoingDark': Color(0xFF3B4758),
      'outgoingLight': Color(0xFF1E293B),
      'incomingDark': Color(0xFF0F172A),
      'incomingLight': Color(0xFFF1F5F9),
      'accentColor': Color(0xFF94A3B8),
    },
    {
      'id': 'default',
      'name': 'WhatsApp Classic',
      'tagline': 'Standard WhatsApp high contrast',
      'color': Color(0xFF005D4B), // WhatsApp Dark Green
      'lightColor': Color(0xFFE7FFDB), // WhatsApp Light Green
      'outgoingDark': Color(0xFF005D4B),
      'outgoingLight': Color(0xFFE7FFDB),
      'incomingDark': Color(0xFF202C33),
      'incomingLight': Colors.white,
      'accentColor': Color(0xFF00A884),
    },
  ];

  Map<String, dynamic> get activeThemeData =>
      getThemeData(chatId: _activeChatId);

  Map<String, dynamic> getThemeData({String? chatId}) {
    final themeId = getSelectedTheme(chatId: chatId);
    return chatThemes.firstWhere(
      (t) => t['id'] == themeId,
      orElse: () => chatThemes.first,
    );
  }

  Color getActiveThemeColor(bool isDark, {String? chatId}) {
    final theme = getThemeData(chatId: chatId);
    return isDark ? theme['color'] : theme['lightColor'];
  }

  Color getOutgoingColor(bool isDark, {String? chatId}) {
    final custom = getCustomOutgoingColor(chatId: chatId);
    if (custom != null) return custom;
    final theme = getThemeData(chatId: chatId);
    return isDark
        ? (theme['outgoingDark'] as Color? ?? theme['color'] as Color)
        : (theme['outgoingLight'] as Color? ?? theme['lightColor'] as Color);
  }

  Color getIncomingColor(bool isDark, {String? chatId}) {
    final custom = getCustomIncomingColor(chatId: chatId);
    if (custom != null) return custom;
    final theme = getThemeData(chatId: chatId);
    return isDark
        ? (theme['incomingDark'] as Color? ?? const Color(0xFF202C33))
        : (theme['incomingLight'] as Color? ?? Colors.white);
  }

  Color getOutgoingTextColor(bool isDark, {String? chatId}) {
    return getTextColorForBackground(getOutgoingColor(isDark, chatId: chatId));
  }

  Color getIncomingTextColor(bool isDark, {String? chatId}) {
    return getTextColorForBackground(getIncomingColor(isDark, chatId: chatId));
  }

  Color getOutgoingMetaColor(bool isDark, {String? chatId}) {
    return getMetaColorForBackground(getOutgoingColor(isDark, chatId: chatId));
  }

  Color getIncomingMetaColor(bool isDark, {String? chatId}) {
    return getMetaColorForBackground(getIncomingColor(isDark, chatId: chatId));
  }

  /// Calculates maximum readability high-contrast text color based on background luminance
  static Color getTextColorForBackground(Color background) {
    final luminance = background.computeLuminance();
    return luminance > 0.55 ? const Color(0xFF0F172A) : Colors.white;
  }

  /// Calculates readable metadata color (timestamps, read ticks, edited indicators)
  static Color getMetaColorForBackground(Color background) {
    final textColor = getTextColorForBackground(background);
    if (textColor == Colors.white) {
      return Colors.white.withValues(alpha: 0.75);
    } else {
      return const Color(0xFF334155).withValues(alpha: 0.85);
    }
  }

  // --- Setting Handlers (Independent vs Global) ---

  void setWallpaper(String? id, {String? chatId, bool global = false}) {
    if (global) {
      _globalWallpaper = id;
      _chatWallpapers.clear(); // Clear all individual overrides in memory
    } else {
      final target = (chatId != null && chatId.isNotEmpty)
          ? chatId
          : _activeChatId;
      if (target != null && target.isNotEmpty) {
        _chatWallpapers[target] = id;
      }
    }
    notifyListeners();

    _ensurePrefs().then((prefs) {
      if (global) {
        if (id == null) {
          prefs.remove('chat_wallpaper_id');
        } else {
          prefs.setString('chat_wallpaper_id', id);
        }
        // Remove all per-chat wallpaper keys so every chat adopts global default
        final keys = prefs.getKeys();
        for (final key in keys) {
          if (key.startsWith('chat_wallpaper_') && key != 'chat_wallpaper_id') {
            prefs.remove(key);
          }
        }
      } else {
        final target = (chatId != null && chatId.isNotEmpty)
            ? chatId
            : _activeChatId;
        if (target != null && target.isNotEmpty) {
          if (id == null) {
            prefs.remove('chat_wallpaper_$target');
          } else {
            prefs.setString('chat_wallpaper_$target', id);
          }
        }
      }
    });
  }

  /// Comprehensive theme applier supporting both independent per-chat and global scope
  void applyThemeSettings({
    required String themeId,
    Color? customOutgoing,
    Color? customIncoming,
    BubbleStyle? bubbleStyle,
    String? fontSizeId,
    String? chatId,
    bool global = false,
  }) {
    final style = bubbleStyle ?? BubbleStyle.modern;
    final fSize = fontSizeId ?? 'medium';

    if (global) {
      _globalTheme = themeId;
      _globalOutgoingColor = customOutgoing;
      _globalIncomingColor = customIncoming;
      _globalBubbleStyle = style;
      _globalFontSizeId = fSize;

      // Clear all in-memory per-chat overrides
      _chatThemes.clear();
      _chatOutgoingColors.clear();
      _chatIncomingColors.clear();
      _chatBubbleStyles.clear();
      _chatFontSizes.clear();
    } else {
      final target = (chatId != null && chatId.isNotEmpty)
          ? chatId
          : _activeChatId;
      if (target != null && target.isNotEmpty) {
        _chatThemes[target] = themeId;
        _chatOutgoingColors[target] = customOutgoing;
        _chatIncomingColors[target] = customIncoming;
        _chatBubbleStyles[target] = style;
        _chatFontSizes[target] = fSize;
      }
    }
    notifyListeners();

    _ensurePrefs().then((prefs) {
      if (global) {
        prefs.setString('chat_theme', themeId);
        if (customOutgoing != null) {
          prefs.setInt('chat_outgoing_color', customOutgoing.toARGB32());
        } else {
          prefs.remove('chat_outgoing_color');
        }
        if (customIncoming != null) {
          prefs.setInt('chat_incoming_color', customIncoming.toARGB32());
        } else {
          prefs.remove('chat_incoming_color');
        }
        prefs.setString('chat_bubble_style', style.name);
        prefs.setString('chat_font_size_id', fSize);

        // Clean all per-chat keys in storage
        final keys = prefs.getKeys();
        for (final key in keys) {
          if (key.startsWith('chat_theme_') ||
              key.startsWith('chat_outgoing_color_') ||
              key.startsWith('chat_incoming_color_') ||
              key.startsWith('chat_bubble_style_') ||
              key.startsWith('chat_font_size_id_')) {
            prefs.remove(key);
          }
        }
      } else {
        final target = (chatId != null && chatId.isNotEmpty)
            ? chatId
            : _activeChatId;
        if (target != null && target.isNotEmpty) {
          prefs.setString('chat_theme_$target', themeId);
          if (customOutgoing != null) {
            prefs.setInt(
              'chat_outgoing_color_$target',
              customOutgoing.toARGB32(),
            );
          } else {
            prefs.remove('chat_outgoing_color_$target');
          }
          if (customIncoming != null) {
            prefs.setInt(
              'chat_incoming_color_$target',
              customIncoming.toARGB32(),
            );
          } else {
            prefs.remove('chat_incoming_color_$target');
          }
          prefs.setString('chat_bubble_style_$target', style.name);
          prefs.setString('chat_font_size_id_$target', fSize);
        }
      }
    });
  }

  void setTheme(
    String theme, {
    String? chatId,
    bool resetCustomColors = true,
    bool global = false,
  }) {
    applyThemeSettings(
      themeId: theme,
      customOutgoing: resetCustomColors
          ? null
          : getCustomOutgoingColor(chatId: chatId),
      customIncoming: resetCustomColors
          ? null
          : getCustomIncomingColor(chatId: chatId),
      bubbleStyle: getBubbleStyle(chatId: chatId),
      fontSizeId: getFontSizeId(chatId: chatId),
      chatId: chatId,
      global: global,
    );
  }

  void setOutgoingColor(Color? color, {String? chatId, bool global = false}) {
    applyThemeSettings(
      themeId: getSelectedTheme(chatId: chatId),
      customOutgoing: color,
      customIncoming: getCustomIncomingColor(chatId: chatId),
      bubbleStyle: getBubbleStyle(chatId: chatId),
      fontSizeId: getFontSizeId(chatId: chatId),
      chatId: chatId,
      global: global,
    );
  }

  void setIncomingColor(Color? color, {String? chatId, bool global = false}) {
    applyThemeSettings(
      themeId: getSelectedTheme(chatId: chatId),
      customOutgoing: getCustomOutgoingColor(chatId: chatId),
      customIncoming: color,
      bubbleStyle: getBubbleStyle(chatId: chatId),
      fontSizeId: getFontSizeId(chatId: chatId),
      chatId: chatId,
      global: global,
    );
  }

  void setBubbleStyle(
    BubbleStyle style, {
    String? chatId,
    bool global = false,
  }) {
    applyThemeSettings(
      themeId: getSelectedTheme(chatId: chatId),
      customOutgoing: getCustomOutgoingColor(chatId: chatId),
      customIncoming: getCustomIncomingColor(chatId: chatId),
      bubbleStyle: style,
      fontSizeId: getFontSizeId(chatId: chatId),
      chatId: chatId,
      global: global,
    );
  }

  void setFontSize(String sizeId, {String? chatId, bool global = false}) {
    applyThemeSettings(
      themeId: getSelectedTheme(chatId: chatId),
      customOutgoing: getCustomOutgoingColor(chatId: chatId),
      customIncoming: getCustomIncomingColor(chatId: chatId),
      bubbleStyle: getBubbleStyle(chatId: chatId),
      fontSizeId: sizeId,
      chatId: chatId,
      global: global,
    );
  }

  void resetChatTheme({String? chatId, bool global = false}) {
    if (global) {
      _globalTheme = 'default';
      _globalOutgoingColor = null;
      _globalIncomingColor = null;
      _globalBubbleStyle = BubbleStyle.modern;
      _globalFontSizeId = 'medium';

      _chatThemes.clear();
      _chatOutgoingColors.clear();
      _chatIncomingColors.clear();
      _chatBubbleStyles.clear();
      _chatFontSizes.clear();
    } else {
      final target = (chatId != null && chatId.isNotEmpty)
          ? chatId
          : _activeChatId;
      if (target != null && target.isNotEmpty) {
        _chatThemes.remove(target);
        _chatOutgoingColors.remove(target);
        _chatIncomingColors.remove(target);
        _chatBubbleStyles.remove(target);
        _chatFontSizes.remove(target);
      }
    }
    notifyListeners();

    _ensurePrefs().then((prefs) {
      if (global) {
        prefs.remove('chat_theme');
        prefs.remove('chat_outgoing_color');
        prefs.remove('chat_incoming_color');
        prefs.remove('chat_bubble_style');
        prefs.remove('chat_font_size_id');

        final keys = prefs.getKeys();
        for (final key in keys) {
          if (key.startsWith('chat_theme_') ||
              key.startsWith('chat_outgoing_color_') ||
              key.startsWith('chat_incoming_color_') ||
              key.startsWith('chat_bubble_style_') ||
              key.startsWith('chat_font_size_id_')) {
            prefs.remove(key);
          }
        }
      } else {
        final target = (chatId != null && chatId.isNotEmpty)
            ? chatId
            : _activeChatId;
        if (target != null && target.isNotEmpty) {
          prefs.remove('chat_theme_$target');
          prefs.remove('chat_outgoing_color_$target');
          prefs.remove('chat_incoming_color_$target');
          prefs.remove('chat_bubble_style_$target');
          prefs.remove('chat_font_size_id_$target');
        }
      }
    });
  }

  BoxDecoration getWallpaperDecoration(BuildContext context, {String? chatId}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultForTheme = isDark
        ? defaultDarkWallpaperPath
        : defaultLightWallpaperPath;

    String? path = getWallpaperId(chatId: chatId);
    if (path == null || path.isEmpty || path == 'default') {
      path = defaultForTheme;
    }

    if (path == 'none') {
      return const BoxDecoration();
    }

    if (path.startsWith('assets/')) {
      return BoxDecoration(
        image: DecorationImage(image: AssetImage(path), fit: BoxFit.cover),
      );
    } else if (path.startsWith('http://') || path.startsWith('https://')) {
      return BoxDecoration(
        image: DecorationImage(image: NetworkImage(path), fit: BoxFit.cover),
      );
    } else {
      final file = File(path);
      if (file.existsSync()) {
        return BoxDecoration(
          image: DecorationImage(image: FileImage(file), fit: BoxFit.cover),
        );
      }
      return BoxDecoration(
        image: DecorationImage(
          image: AssetImage(defaultForTheme),
          fit: BoxFit.cover,
        ),
      );
    }
  }
}
