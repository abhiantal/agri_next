import 'package:time_chart/widgets/futuristic_loading_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../providers/save_provider.dart';
import '../models/saves_model.dart';
import '../bottom_sheets/collection_picker_bottom_sheet.dart';
import 'package:time_chart/features/social/post/providers/post_provider.dart';

class SaveButton extends StatefulWidget {
  final String postId;
  final bool initialSaved;
  final int? count;
  final bool showCount;
  final double size;
  final bool showLabel;
  final bool isOutlinedButton;
  final VoidCallback? onTap;
  final Function(bool)? onSavedChanged;

  const SaveButton({
    super.key,
    required this.postId,
    this.initialSaved = false,
    this.count,
    this.showCount = false,
    this.size = 24,
    this.showLabel = false,
    this.isOutlinedButton = false,
    this.onTap,
    this.onSavedChanged,
  });

  @override
  State<SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<SaveButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _scaleAnimation;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.3).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.elasticOut),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final provider = context.read<SaveProvider>();
        if (!provider.hasButtonState(widget.postId)) {
          provider.initializePostSaveState(widget.postId, widget.initialSaved);
        }
      }
    });
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (_isLoading) return;

    HapticFeedback.lightImpact();
    _animationController.forward().then((_) {
      if (mounted) _animationController.reverse();
    });

    if (widget.onTap != null) {
      widget.onTap!();
      return;
    }

    final provider = context.read<SaveProvider>();
    final isCurrentlySaved = provider.hasButtonState(widget.postId)
        ? provider.isPostSaved(widget.postId)
        : widget.initialSaved;

    if (isCurrentlySaved) {
      setState(() => _isLoading = true);
      try {
        final result = await provider.toggleSave(widget.postId);
        if (result != null && result.success) {
          widget.onSavedChanged?.call(result.isSaved);
          if (mounted) {
            try {
              context.read<PostProvider>().syncPostSave(
                postId: widget.postId,
                hasSaved: result.isSaved,
              );
            } catch (_) {}
          }
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    } else {
      _showCollectionPicker();
    }
  }

  void _showCollectionPicker() async {
    final selectedCollection = await CollectionPickerBottomSheet.show(
      context: context,
      postId: widget.postId,
    );

    if (selectedCollection != null && mounted) {
      setState(() => _isLoading = true);
      try {
        final provider = context.read<SaveProvider>();
        final result = await provider.saveToCollection(
          postId: widget.postId,
          collectionName: selectedCollection,
        );

        if (result != null && result.success) {
          widget.onSavedChanged?.call(true);
          if (mounted) {
            try {
              context.read<PostProvider>().syncPostSave(
                postId: widget.postId,
                hasSaved: true,
              );
            } catch (_) {}
          }

          if (selectedCollection != kDefaultCollectionName) {
            AppSnackbar.success('Saved to $selectedCollection');
          }
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeColor = theme.colorScheme.primary;
    final inactiveColor = theme.colorScheme.onSurfaceVariant;

    final provider = context.watch<SaveProvider>();
    final isActuallySaved = provider.hasButtonState(widget.postId)
        ? provider.isPostSaved(widget.postId)
        : widget.initialSaved;

    if (widget.isOutlinedButton) {
      return AnimatedBuilder(
        animation: _scaleAnimation,
        builder: (context, child) {
          return Transform.scale(scale: _scaleAnimation.value, child: child);
        },
        child: OutlinedButton.icon(
          onPressed: _handleTap,
          icon: _isLoading
              ? SizedBox(
                  width: widget.size,
                  height: widget.size,
                  child: FuturisticLoadingIndicator(
                    strokeWidth: 2,
                    color: activeColor,
                  ),
                )
              : Icon(
                  isActuallySaved ? Icons.bookmark : Icons.bookmark_border,
                  color: isActuallySaved ? activeColor : inactiveColor,
                  size: widget.size,
                ),
          label: widget.showLabel
              ? Text(
                  isActuallySaved ? 'Saved' : 'Save',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: isActuallySaved ? activeColor : inactiveColor,
                    fontWeight: isActuallySaved ? FontWeight.w600 : null,
                  ),
                )
              : const SizedBox.shrink(),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            backgroundColor: isActuallySaved
                ? activeColor.withValues(alpha: 0.1)
                : null,
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(scale: _scaleAnimation.value, child: child);
      },
      child: GestureDetector(
        onTap: _handleTap,
        behavior: HitTestBehavior.opaque,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_isLoading)
              SizedBox(
                width: widget.size,
                height: widget.size,
                child: FuturisticLoadingIndicator(
                  strokeWidth: 2,
                  color: activeColor,
                ),
              )
            else
              Icon(
                isActuallySaved ? Icons.bookmark : Icons.bookmark_border,
                color: isActuallySaved ? activeColor : inactiveColor,
                size: widget.size,
              ),
            if (widget.showLabel) ...[
              const SizedBox(width: 6),
              Text(
                isActuallySaved ? 'Saved' : 'Save',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isActuallySaved ? activeColor : inactiveColor,
                  fontWeight: isActuallySaved ? FontWeight.w600 : null,
                ),
              ),
            ],
            if (widget.showCount && (widget.count ?? 0) > 0) ...[
              const SizedBox(width: 4),
              Text(
                '${widget.count}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isActuallySaved
                      ? FontWeight.bold
                      : FontWeight.w500,
                  color: isActuallySaved ? activeColor : inactiveColor,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
