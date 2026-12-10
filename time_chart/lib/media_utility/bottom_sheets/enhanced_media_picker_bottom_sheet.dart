import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:time_chart/core/theme/app_layout.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import '../media_picker.dart';

/// Standalone bottom sheet for selecting media sources (Camera, Gallery, Audio, File).
class EnhancedMediaPickerBottomSheet extends StatefulWidget {
  final MediaPickerConfig config;
  final bool allowMultiple;
  final int maxFiles;

  const EnhancedMediaPickerBottomSheet({
    super.key,
    required this.config,
    this.allowMultiple = false,
    this.maxFiles = 1,
  });

  static Future<dynamic> show({
    required BuildContext context,
    required MediaPickerConfig config,
    bool allowMultiple = false,
    int maxFiles = 1,
  }) {
    return showModalBottomSheet<dynamic>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: true,
      builder: (ctx) => EnhancedMediaPickerBottomSheet(
        config: config,
        allowMultiple: allowMultiple,
        maxFiles: maxFiles,
      ),
    );
  }

  @override
  State<EnhancedMediaPickerBottomSheet> createState() =>
      _EnhancedMediaPickerBottomSheetState();
}

class _EnhancedMediaPickerBottomSheetState
    extends State<EnhancedMediaPickerBottomSheet>
    with TickerProviderStateMixin {
  late AnimationController _animController;
  late AnimationController _optionAnimController;
  late Animation<double> _slideAnimation;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      duration: const Duration(milliseconds: 350),
      vsync: this,
    );

    _optionAnimController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _slideAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _animController, curve: Curves.easeIn));

    _animController.forward();
    _optionAnimController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    _optionAnimController.dispose();
    super.dispose();
  }

  List<_MediaOption> _buildOptions() {
    final options = <_MediaOption>[];

    if (widget.config.allowCamera) {
      options.add(
        _MediaOption(
          label: 'Camera',
          icon: Icons.camera_alt_rounded,
          color: const Color(0xFF6366F1), // Indigo
          animationDelay: 0,
          onTap: () => _pickMedia(ImageSource.camera, 'media'),
        ),
      );
    }

    if (widget.config.allowGallery) {
      options.add(
        _MediaOption(
          label: 'Gallery',
          icon: Icons.photo_library_rounded,
          color: const Color(0xFFEC4899), // Pink
          animationDelay: 50,
          onTap: () => _pickMedia(ImageSource.gallery, 'media'),
        ),
      );
    }

    if (widget.config.allowAudio) {
      options.add(
        _MediaOption(
          label: 'Audio',
          icon: Icons.mic_rounded,
          color: const Color(0xFFF59E0B), // Amber
          animationDelay: 100,
          onTap: () => _pickMedia(ImageSource.gallery, 'audio_record'),
        ),
      );
    }

    if (widget.config.allowDocument) {
      options.add(
        _MediaOption(
          label: 'File',
          icon: Icons.folder_rounded,
          color: const Color(0xFF10B981), // Emerald
          animationDelay: 150,
          onTap: () => _pickMedia(ImageSource.gallery, 'document'),
        ),
      );
    }

    return options;
  }

  Future<void> _pickMedia(ImageSource source, String mediaType) async {
    HapticFeedback.selectionClick();

    if (!mounted) return;

    Navigator.pop(context, {
      'source': source,
      'mediaType': mediaType,
      'allowMultiple': widget.allowMultiple,
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final options = _buildOptions();
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: _animController,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, screenHeight * 0.4 * _slideAnimation.value),
          child: Opacity(opacity: _fadeAnimation.value, child: child),
        );
      },
      child: Container(
        constraints: BoxConstraints(maxHeight: screenHeight * 0.75),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, -5),
              spreadRadius: 5,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StandardBottomSheetHeader(
              title: 'Select Media',
              subtitle: widget.allowMultiple
                  ? 'Choose up to ${widget.maxFiles} files'
                  : 'Choose a file to continue',
              icon: Icons.perm_media_rounded,
              showDragHandle: true,
              onClose: () => Navigator.pop(context),
            ),

            // Bucket Max File Size Info Badge
            Container(
              margin: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF141414)
                    : theme.colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? Colors.white10
                      : theme.colorScheme.primary.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.help_outline_rounded,
                    size: 16,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Max size limit: ${widget.config.effectiveMaxFileSizeMB} MB per file${widget.config.bucket != null ? ' (${widget.config.bucket!.displayName})' : ''}',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFF38BDF8)
                            : theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Options Grid
            Flexible(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: _buildOptionsGrid(options, isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionsGrid(List<_MediaOption> options, bool isDark) {
    if (options.isEmpty) {
      return Center(
        child: Text(
          'No media options available',
          style: TextStyle(color: isDark ? Colors.white54 : Colors.black45),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            childAspectRatio: context.responsive(
              standard: 1.05,
              compact: 0.95,
              tablet: 1.2,
            ),
          ),
          itemCount: options.length,
          itemBuilder: (context, index) => _MediaOptionCard(
            option: options[index],
            animation: _optionAnimController,
          ),
        );
      },
    );
  }
}

class _MediaOption {
  final String label;
  final IconData icon;
  final Color color;
  final int animationDelay;
  final VoidCallback onTap;

  _MediaOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.animationDelay,
    required this.onTap,
  });
}

class _MediaOptionCard extends StatefulWidget {
  final _MediaOption option;
  final Animation<double> animation;

  const _MediaOptionCard({required this.option, required this.animation});

  @override
  State<_MediaOptionCard> createState() => _MediaOptionCardState();
}

class _MediaOptionCardState extends State<_MediaOptionCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedBuilder(
      animation: widget.animation,
      builder: (context, child) {
        final delayedAnimation = Interval(
          widget.option.animationDelay / 500,
          1.0,
          curve: Curves.easeOutCubic,
        ).transform(widget.animation.value);

        return Transform.scale(
          scale: delayedAnimation,
          child: Opacity(opacity: delayedAnimation, child: child),
        );
      },
      child: GestureDetector(
        onTapDown: (_) {
          _scaleController.forward();
          HapticFeedback.lightImpact();
        },
        onTapUp: (_) {
          _scaleController.reverse();
          widget.option.onTap();
        },
        onTapCancel: () => _scaleController.reverse(),
        child: AnimatedBuilder(
          animation: _scaleAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: _scaleAnimation.value,
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF161616) : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDark
                        ? Colors.white12
                        : Colors.black.withValues(alpha: 0.05),
                  ),
                  boxShadow: [
                    if (!isDark)
                      BoxShadow(
                        color: widget.option.color.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: widget.option.onTap,
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: widget.option.color.withValues(
                                  alpha: isDark ? 0.2 : 0.1,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                widget.option.icon,
                                size: 32,
                                color: widget.option.color,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              widget.option.label,
                              style: TextStyle(
                                color: isDark
                                    ? Colors.white
                                    : theme.colorScheme.onSurface,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
