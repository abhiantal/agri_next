import 'package:flutter/material.dart';
import '../../../core/theme/app_layout.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/card_color_helper.dart';
import '../models/mandi_price_model.dart';

class MandiPriceCard extends StatelessWidget {
  final MandiPriceModel record;
  final VoidCallback? onTap;
  final VoidCallback? onBookmarkToggle;

  const MandiPriceCard({
    super.key,
    required this.record,
    this.onTap,
    this.onBookmarkToggle,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardStyle = CardColorHelper.forMandiTrend(
      changePercent: record.priceChangePercent,
      isDark: isDark,
    );
    final isGain = record.priceChangePercent >= 0;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppLayout.radiusMd),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: cardStyle.toDecoration(borderRadius: AppLayout.radiusMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              record.commodity,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          if (record.grade.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: cardStyle.badgeBackground,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                record.grade,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: cardStyle.badgeTextColor,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${record.market} • ${record.district}, ${record.state}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: cardStyle.subtextColor,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    record.isBookmarked
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: record.isBookmarked
                        ? AppTheme.harvestGold
                        : (isDark ? Colors.white54 : Colors.black38),
                    size: 24,
                  ),
                  onPressed: onBookmarkToggle,
                  tooltip: record.isBookmarked ? 'हटाएं' : 'पसंदीदा में जोड़ें',
                ),
              ],
            ),

            const SizedBox(height: 12),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'मॉडल भाव (Modal Price)',
                      style: TextStyle(
                        fontSize: 11,
                        color: cardStyle.subtextColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          '₹${record.modalPrice.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: cardStyle.accentColor,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '/ क्विंटल',
                          style: TextStyle(
                            fontSize: 12,
                            color: cardStyle.subtextColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isGain
                        ? AppTheme.emeraldAccent.withValues(alpha: 0.15)
                        : AppTheme.dangerAlert.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isGain
                          ? AppTheme.emeraldAccent.withValues(alpha: 0.3)
                          : AppTheme.dangerAlert.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isGain
                            ? Icons.trending_up_rounded
                            : Icons.trending_down_rounded,
                        color: isGain ? AppTheme.emeraldAccent : AppTheme.dangerAlert,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${isGain ? '+' : ''}${record.priceChangePercent.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isGain ? AppTheme.emeraldAccent : AppTheme.dangerAlert,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'न्यूनतम: ₹${record.minPrice.toStringAsFixed(0)} — अधिकतम: ₹${record.maxPrice.toStringAsFixed(0)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: cardStyle.subtextColor,
                    ),
                  ),
                  Text(
                    'आवक: ${record.arrivalsTons.toStringAsFixed(0)} टन',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : const Color(0xFF334155),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
