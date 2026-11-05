import 'package:flutter/material.dart';

class FeedHeader extends StatelessWidget {
  final String currentUserId;
  final VoidCallback onSearchTap;
  final VoidCallback onReelsTap;
  final bool isReelsScreen;

  const FeedHeader({
    super.key,
    required this.currentUserId,
    required this.onSearchTap,
    required this.onReelsTap,
    this.isReelsScreen = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      children: [
        // Brand Logo & Title (Bounded with Expanded to prevent right overflow)
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withValues(alpha: 0.1),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Image.asset(
                  'assets/icons/splash_logo.png',
                  height: 24,
                  width: 24,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  'Time Chart',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Search button
        IconButton(
          icon: Icon(Icons.search, color: theme.colorScheme.onSurface),
          onPressed: onSearchTap,
        ),

        // Switch button
        IconButton(
          icon: Icon(
            isReelsScreen
                ? Icons.dynamic_feed_outlined
                : Icons.video_library_outlined,
            color: theme.colorScheme.onSurface,
          ),
          onPressed: onReelsTap,
        ),
      ],
    );
  }
}
