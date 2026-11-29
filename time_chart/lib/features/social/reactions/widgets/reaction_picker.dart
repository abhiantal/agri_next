import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:time_chart/features/social/reactions/models/reactions_model.dart';

class ReactionPicker extends StatefulWidget {
  final Offset anchorOffset;
  final Size anchorSize;
  final ReactionType? currentReaction;
  final Function(ReactionType)? onReactionSelected;
  final bool isVertical;
  final List<ReactionType>? allowedReactions;

  const ReactionPicker({
    super.key,
    required this.anchorOffset,
    required this.anchorSize,
    this.currentReaction,
    this.onReactionSelected,
    this.isVertical = false,
    this.allowedReactions,
  });

  @override
  State<ReactionPicker> createState() => _ReactionPickerState();
}

class _ReactionPickerState extends State<ReactionPicker>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _fadeAnimation;
  ReactionType? _hoveredReaction;

  late List<ReactionType> _reactions;

  @override
  void initState() {
    super.initState();
    _reactions =
        widget.allowedReactions ??
        [
          ReactionType.like,
          ReactionType.love,
          ReactionType.celebrate,
          ReactionType.support,
          ReactionType.insightful,
          ReactionType.curious,
          ReactionType.haha,
          ReactionType.wow,
          ReactionType.sad,
          ReactionType.angry,
        ];
    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(
      begin: 0.5,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.elasticOut));

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Calculate position safely across any viewport width/height
    final screenSize = MediaQuery.sizeOf(context);
    final maxPickerWidth = math.max(120.0, screenSize.width - 32);
    final pickerWidth = widget.isVertical
        ? math.min(180.0, maxPickerWidth)
        : maxPickerWidth.clamp(120.0, 400.0);
    final pickerHeight = widget.isVertical ? 300.0 : 80.0;

    double left = widget.anchorOffset.dx - (pickerWidth / 2);
    final maxLeft = math.max(16.0, screenSize.width - pickerWidth - 16);
    if (left < 16) left = 16;
    if (left + pickerWidth > screenSize.width - 16) {
      left = (screenSize.width - pickerWidth - 16).clamp(16.0, maxLeft);
    }

    double top = widget.anchorOffset.dy - pickerHeight;
    final maxTop = math.max(16.0, screenSize.height - pickerHeight - 16);
    if (top < 16) top = widget.anchorOffset.dy + widget.anchorSize.height + 16;
    if (top + pickerHeight > screenSize.height - 16) {
      top = (screenSize.height - pickerHeight - 16).clamp(16.0, maxTop);
    }

    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations && !_controller.isCompleted) {
      _controller.value = 1.0;
    }

    return Stack(
      children: [
        // Backdrop
        Positioned.fill(
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(color: Colors.transparent),
          ),
        ),

        // Picker
        Positioned(
          left: left,
          top: top,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Material(
                elevation: 18,
                shadowColor: theme.colorScheme.primary.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(40),
                color: Colors.transparent,
                child: Container(
                  width: pickerWidth,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xF00F172A)
                        : const Color(0xF5FFFFFF),
                    borderRadius: BorderRadius.circular(40),
                    border: Border.all(
                      color: isDark
                          ? theme.colorScheme.primary.withValues(alpha: 0.35)
                          : theme.colorScheme.primary.withValues(alpha: 0.2),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.15,
                        ),
                        blurRadius: 24,
                        spreadRadius: -2,
                      ),
                    ],
                  ),
                  child: widget.isVertical
                      ? SizedBox(
                          width: 150,
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            runSpacing: 8,
                            children: _reactions.map((reaction) {
                              final isSelected =
                                  reaction == widget.currentReaction;
                              final isHovered = reaction == _hoveredReaction;

                              return _ReactionItem(
                                reaction: reaction,
                                isSelected: isSelected,
                                isHovered: isHovered,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  Navigator.pop(context, reaction);
                                  widget.onReactionSelected?.call(reaction);
                                },
                                onHover: (hovered) {
                                  setState(() {
                                    _hoveredReaction = hovered
                                        ? reaction
                                        : null;
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        )
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: _reactions.map((reaction) {
                              final isSelected =
                                  reaction == widget.currentReaction;
                              final isHovered = reaction == _hoveredReaction;

                              return _ReactionItem(
                                reaction: reaction,
                                isSelected: isSelected,
                                isHovered: isHovered,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  Navigator.pop(context, reaction);
                                  widget.onReactionSelected?.call(reaction);
                                },
                                onHover: (hovered) {
                                  setState(() {
                                    _hoveredReaction = hovered
                                        ? reaction
                                        : null;
                                  });
                                },
                              );
                            }).toList(),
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
}

class _ReactionItem extends StatefulWidget {
  final ReactionType reaction;
  final bool isSelected;
  final bool isHovered;
  final VoidCallback onTap;
  final Function(bool) onHover;

  const _ReactionItem({
    required this.reaction,
    required this.isSelected,
    required this.isHovered,
    required this.onTap,
    required this.onHover,
  });

  @override
  State<_ReactionItem> createState() => _ReactionItemState();
}

class _ReactionItemState extends State<_ReactionItem>
    with SingleTickerProviderStateMixin {
  late AnimationController _hoverController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _hoverController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.35).animate(
      CurvedAnimation(parent: _hoverController, curve: Curves.easeOutBack),
    );
  }

  @override
  void didUpdateWidget(covariant _ReactionItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isHovered && !oldWidget.isHovered) {
      _hoverController.forward();
    } else if (!widget.isHovered && oldWidget.isHovered) {
      _hoverController.reverse();
    }
  }

  @override
  void dispose() {
    _hoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => widget.onHover(true),
      onExit: (_) => widget.onHover(false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: AnimatedBuilder(
            animation: _hoverController,
            builder: (context, child) {
              return Transform.scale(
                scale: _scaleAnimation.value,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: widget.isSelected
                        ? Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.15)
                        : null,
                    shape: BoxShape.circle,
                    boxShadow: widget.isSelected
                        ? [
                            BoxShadow(
                              color: Theme.of(
                                context,
                              ).colorScheme.primary.withValues(alpha: 0.2),
                              blurRadius: 10,
                              spreadRadius: 2,
                            ),
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.reaction.emoji,
                        style: TextStyle(
                          fontSize: 28 + (widget.isHovered ? 4 : 0),
                        ),
                      ),
                      if (widget.isHovered) ...[
                        const SizedBox(height: 4),
                        Text(
                          widget.reaction.label,
                          style: Theme.of(context).textScheme.labelSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context).colorScheme.primary,
                                shadows: [
                                  Shadow(
                                    color: Theme.of(context).colorScheme.primary
                                        .withValues(alpha: 0.4),
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

extension _ThemeTextScheme on ThemeData {
  TextTheme get textScheme => textTheme;
}
