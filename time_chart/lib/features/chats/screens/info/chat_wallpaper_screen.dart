import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import '../../providers/chat_ui_provider.dart';
import 'package:time_chart/media_utility/universal_media_service.dart';
import '../../../../media_utility/media_picker.dart';
import '../../../../widgets/app_snackbar.dart';
import '../../../../widgets/logger.dart';
import 'package:time_chart/widgets/futuristic_loading_indicator.dart';

class ChatWallpaperScreen extends StatefulWidget {
  final String chatId;
  const ChatWallpaperScreen({super.key, required this.chatId});

  @override
  State<ChatWallpaperScreen> createState() => _ChatWallpaperScreenState();
}

class _ChatWallpaperScreenState extends State<ChatWallpaperScreen>
    with SingleTickerProviderStateMixin {
  String? _selectedWallpaper;
  final List<WallpaperOption> _wallpapers = [];
  bool _isProcessing = false;
  bool _applyToAllChats = false;

  late AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );

    _loadWallpapers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final uiProvider = context.read<ChatUIProvider>();
      uiProvider.setActiveChatId(widget.chatId);
      final current = uiProvider.getWallpaperId(chatId: widget.chatId);
      setState(() {
        _selectedWallpaper = current;
        _checkAndAddCustomOption(current);
      });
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

  void _checkAndAddCustomOption(String? current) {
    if (current == null ||
        current == 'none' ||
        current == 'default' ||
        current.startsWith('assets/')) {
      return;
    }
    // If current wallpaper is a local file or network URL, ensure it's in the list
    final exists = _wallpapers.any((w) => w.id == current);
    if (!exists) {
      _wallpapers.insert(
        0,
        WallpaperOption(
          id: current,
          name: 'Current Custom',
          imagePath: current,
          isCustom: true,
        ),
      );
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _loadWallpapers() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    setState(() {
      _wallpapers.clear();
      _wallpapers.addAll([
        WallpaperOption(
          id: 'default',
          name: 'Dynamic Default (Theme Adaptive)',
          imagePath: isDark
              ? ChatUIProvider.defaultDarkWallpaperPath
              : ChatUIProvider.defaultLightWallpaperPath,
          isDefault: true,
        ),
        WallpaperOption(
          id: ChatUIProvider.defaultDarkWallpaperPath,
          name: 'Cyber Grid (Dark Default)',
          imagePath: ChatUIProvider.defaultDarkWallpaperPath,
        ),
        WallpaperOption(
          id: ChatUIProvider.defaultLightWallpaperPath,
          name: 'Neon Matrix (Light Default)',
          imagePath: ChatUIProvider.defaultLightWallpaperPath,
        ),
        WallpaperOption(
          id: 'assets/chat_wallpaper/default_wallpaper_3.png',
          name: 'Nebula Void',
          imagePath: 'assets/chat_wallpaper/default_wallpaper_3.png',
        ),
        WallpaperOption(
          id: 'assets/chat_wallpaper/default_wallpaper_4.png',
          name: 'Digital Dawn',
          imagePath: 'assets/chat_wallpaper/default_wallpaper_4.png',
        ),
        WallpaperOption(id: 'none', name: 'Minimal Solid', imagePath: null),
      ]);
    });
  }

  Future<void> _pickCustomWallpaper() async {
    try {
      HapticFeedback.lightImpact();
      final file = await EnhancedMediaPicker.pickMedia(
        context,
        config: const MediaPickerConfig(
          bucket: MediaBucket.userAvatars,
          allowCamera: true,
          allowGallery: true,
          allowImage: true,
          allowVideo: false,
          autoCompress: true,
        ),
      );

      if (file != null && mounted) {
        setState(() => _isProcessing = true);

        // Save image locally to app documents directory for 100% reliable offline use
        final appDir = await getApplicationDocumentsDirectory();
        final wallpapersDir = Directory(p.join(appDir.path, 'chat_wallpapers'));
        if (!wallpapersDir.existsSync()) {
          await wallpapersDir.create(recursive: true);
        }

        final ext = p.extension(file.path).isNotEmpty
            ? p.extension(file.path)
            : '.jpg';
        final fileName =
            'wallpaper_${widget.chatId}_${DateTime.now().millisecondsSinceEpoch}$ext';
        final savedFile = await File(
          file.path,
        ).copy(p.join(wallpapersDir.path, fileName));

        // Upload to {userId}/{chatId}/chat-wallpaper/{hash}.ext
        String effectiveWallpaperPath = savedFile.path;
        try {
          final uploadedUrl = await UniversalMediaService().uploadWallpaper(
            savedFile,
            chatId: widget.chatId,
          );
          if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
            effectiveWallpaperPath = uploadedUrl;
          }
        } catch (_) {
          // Offline fallback to saved local file
        }

        if (mounted) {
          final customOpt = WallpaperOption(
            id: effectiveWallpaperPath,
            name: 'Custom Wallpaper',
            imagePath: effectiveWallpaperPath,
            isCustom: true,
          );

          setState(() {
            _isProcessing = false;
            _selectedWallpaper = effectiveWallpaperPath;
            _wallpapers.removeWhere((w) => w.isCustom);
            _wallpapers.insert(0, customOpt);
          });

          AppSnackbar.success('Custom wallpaper ready to apply!');
        }
      }
    } catch (e, st) {
      if (mounted) setState(() => _isProcessing = false);
      logE(
        'ChatWallpaperScreen.pickCustomWallpaper error',
        error: e,
        stackTrace: st,
      );
      AppSnackbar.error('Could not prepare custom wallpaper.');
    }
  }

  void _selectWallpaper(String id) {
    HapticFeedback.selectionClick();
    setState(() => _selectedWallpaper = id);
  }

  void _saveWallpaper() {
    HapticFeedback.mediumImpact();
    final uiProvider = context.read<ChatUIProvider>();
    uiProvider.setWallpaper(
      _selectedWallpaper,
      chatId: widget.chatId,
      global: _applyToAllChats,
    );
    AppSnackbar.success(
      _applyToAllChats
          ? 'Wallpaper applied as default for all chats!'
          : 'Wallpaper applied to this chat only!',
    );
    Navigator.pop(context);
  }

  ImageProvider _resolveImageProvider(String path) {
    if (path.startsWith('assets/')) {
      return AssetImage(path);
    } else if (path.startsWith('http://') || path.startsWith('https://')) {
      return NetworkImage(path);
    } else {
      return FileImage(File(path));
    }
  }

  DecorationImage? _getWallpaperImage() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String? path = _selectedWallpaper;
    if (path == null || path == 'default' || path.isEmpty) {
      path = isDark
          ? ChatUIProvider.defaultDarkWallpaperPath
          : ChatUIProvider.defaultLightWallpaperPath;
    }

    if (path == 'none') {
      return null;
    }

    return DecorationImage(
      image: _resolveImageProvider(path),
      fit: BoxFit.cover,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final uiProvider = context.watch<ChatUIProvider>();
    final activeColor = uiProvider.getActiveThemeColor(isDark);
    final outgoingColor = uiProvider.getOutgoingColor(isDark);
    final incomingColor = uiProvider.getIncomingColor(isDark);
    final outgoingTextColor = uiProvider.getOutgoingTextColor(isDark);
    final incomingTextColor = uiProvider.getIncomingTextColor(isDark);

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
          'Personalize Wallpaper',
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
            top: -80,
            left: -80,
            child: AnimatedBuilder(
              animation: _animationController,
              builder: (context, child) {
                return Transform.translate(
                  offset: Offset(
                    18 * _animationController.value,
                    18 * _animationController.value,
                  ),
                  child: Container(
                    width: 320,
                    height: 320,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: activeColor.withValues(alpha: 0.15),
                      boxShadow: [
                        BoxShadow(
                          color: activeColor.withValues(alpha: 0.25),
                          blurRadius: 100,
                          spreadRadius: 40,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned(
            bottom: 60,
            right: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: activeColor.withValues(alpha: 0.1),
                boxShadow: [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.18),
                    blurRadius: 80,
                    spreadRadius: 30,
                  ),
                ],
              ),
            ),
          ),

          SafeArea(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              physics: const BouncingScrollPhysics(),
              children: [
                // Live Interactive Chat Preview Card
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    height: 240,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: activeColor.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                      image: _getWallpaperImage(),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.25),
                            Colors.black.withValues(alpha: 0.40),
                          ],
                        ),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Header tag
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.5),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.remove_red_eye_rounded,
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'Live Preview',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_selectedWallpaper == 'none')
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    'Solid Mode',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ),
                            ],
                          ),

                          // Sample Bubbles Preview
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 220,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: incomingColor,
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(18),
                                      topRight: Radius.circular(18),
                                      bottomRight: Radius.circular(18),
                                      bottomLeft: Radius.circular(4),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.2,
                                        ),
                                        blurRadius: 6,
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'How does this background feel? 🌌',
                                        style: TextStyle(
                                          color: incomingTextColor,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '10:30 AM',
                                        style: TextStyle(
                                          color: incomingTextColor.withValues(
                                            alpha: 0.65,
                                          ),
                                          fontSize: 9.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: Container(
                                  constraints: const BoxConstraints(
                                    maxWidth: 220,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: outgoingColor,
                                    borderRadius: const BorderRadius.only(
                                      topLeft: Radius.circular(18),
                                      topRight: Radius.circular(18),
                                      bottomLeft: Radius.circular(18),
                                      bottomRight: Radius.circular(4),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: outgoingColor.withValues(
                                          alpha: 0.3,
                                        ),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'Ultra crisp and futuristic! ✨',
                                        style: TextStyle(
                                          color: outgoingTextColor,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '10:31 AM',
                                            style: TextStyle(
                                              color: outgoingTextColor
                                                  .withValues(alpha: 0.70),
                                              fontSize: 9.5,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Icon(
                                            Icons.done_all_rounded,
                                            size: 13,
                                            color:
                                                outgoingTextColor ==
                                                    Colors.white
                                                ? const Color(0xFF00E5FF)
                                                : const Color(0xFF0F766E),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 32),
                _buildSectionTitle(
                  'Custom Wallpaper (Camera / Gallery)',
                  Icons.add_photo_alternate_rounded,
                  activeColor,
                ),
                const SizedBox(height: 12),

                // Custom Media Upload Card
                GestureDetector(
                  onTap: _isProcessing ? null : _pickCustomWallpaper,
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: activeColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: activeColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: activeColor.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                          ),
                          child: _isProcessing
                              ? SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: FuturisticLoadingIndicator(
                                    radius: 11,
                                    strokeWidth: 2.5,
                                    color: activeColor,
                                  ),
                                )
                              : Icon(
                                  Icons.cloud_upload_rounded,
                                  color: activeColor,
                                  size: 26,
                                ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Choose Media (Camera or Gallery)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Applies instantly & works 100% offline',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 32),
                _buildSectionTitle(
                  'Curated Futuristic Wallpapers',
                  Icons.photo_library_rounded,
                  activeColor,
                ),
                const SizedBox(height: 14),

                // Wallpapers Grid
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: context.responsive(
                      standard: 0.72,
                      compact: 0.65,
                      tablet: 0.85,
                    ),
                  ),
                  itemCount: _wallpapers
                      .where((w) => w.imagePath != null)
                      .length,
                  itemBuilder: (context, index) {
                    final wallpapersWithImage = _wallpapers
                        .where((w) => w.imagePath != null)
                        .toList();
                    final wallpaper = wallpapersWithImage[index];
                    return _buildImageTile(wallpaper, activeColor);
                  },
                ),

                const SizedBox(height: 24),
                _buildSectionTitle(
                  'Solid Minimal Color',
                  Icons.texture_rounded,
                  activeColor,
                ),
                const SizedBox(height: 12),
                _buildSolidColorTile(theme, activeColor),

                const SizedBox(height: 24),
                _buildSectionTitle(
                  'Application Scope',
                  Icons.tune_rounded,
                  activeColor,
                ),
                const SizedBox(height: 12),

                // Scope Selector: Segmented This Chat vs All Chats
                Row(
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: !_applyToAllChats
                                ? activeColor.withValues(alpha: 0.16)
                                : theme.colorScheme.surface.withValues(
                                    alpha: 0.5,
                                  ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: !_applyToAllChats
                                  ? activeColor
                                  : theme.colorScheme.outlineVariant.withValues(
                                      alpha: 0.3,
                                    ),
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
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.8),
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: _applyToAllChats
                                ? activeColor.withValues(alpha: 0.16)
                                : theme.colorScheme.surface.withValues(
                                    alpha: 0.5,
                                  ),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _applyToAllChats
                                  ? activeColor
                                  : theme.colorScheme.outlineVariant.withValues(
                                      alpha: 0.3,
                                    ),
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
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 36),

                // Apply Button
                FilledButton(
                  onPressed: _isProcessing ? null : _saveWallpaper,
                  style: FilledButton.styleFrom(
                    backgroundColor: activeColor,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    elevation: 6,
                    shadowColor: activeColor.withValues(alpha: 0.45),
                  ),
                  child: Text(
                    _applyToAllChats
                        ? 'Apply to All Chats'
                        : 'Apply to This Chat',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 30),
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

  Widget _buildSolidColorTile(ThemeData theme, Color activeColor) {
    final isSelected = _selectedWallpaper == 'none';

    return GestureDetector(
      onTap: () => _selectWallpaper('none'),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? activeColor
                : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.2),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: theme.scaffoldBackgroundColor,
                border: Border.all(color: theme.dividerColor),
              ),
              child: const Icon(
                Icons.block_rounded,
                size: 20,
                color: Colors.grey,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No Background (Solid Color)',
                    style: TextStyle(
                      fontWeight: isSelected
                          ? FontWeight.w800
                          : FontWeight.w600,
                      fontSize: 14.5,
                      color: isSelected
                          ? activeColor
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    'Uses pure theme background color',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle_rounded, color: activeColor, size: 26),
          ],
        ),
      ),
    );
  }

  Widget _buildImageTile(WallpaperOption wallpaper, Color activeColor) {
    final isSelected = _selectedWallpaper == wallpaper.id;

    return GestureDetector(
      onTap: () => _selectWallpaper(wallpaper.id),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: isSelected
              ? Border.all(color: activeColor, width: 3)
              : Border.all(color: Colors.transparent, width: 3),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.35),
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ]
              : null,
          image: DecorationImage(
            image: _resolveImageProvider(wallpaper.imagePath!),
            fit: BoxFit.cover,
          ),
        ),
        child: Stack(
          children: [
            if (wallpaper.isCustom)
              Positioned(
                top: 6,
                left: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Custom',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            if (isSelected)
              Align(
                alignment: Alignment.center,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: activeColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.3),
                        blurRadius: 4,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class WallpaperOption {
  final String id;
  final String name;
  final String? imagePath;
  final bool isDefault;
  final bool isCustom;

  WallpaperOption({
    required this.id,
    required this.name,
    this.imagePath,
    this.isDefault = false,
    this.isCustom = false,
  });
}
