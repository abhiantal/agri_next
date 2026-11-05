import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../models/mandi_price_model.dart';
import '../services/mandi_trend_analytics_service.dart';

class MandiTrendDialog extends StatelessWidget {
  final MandiPriceModel record;

  const MandiTrendDialog({super.key, required this.record});

  static Future<void> show(BuildContext context, MandiPriceModel record) {
    return showDialog(
      context: context,
      builder: (_) => MandiTrendDialog(record: record),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final analytics = MandiTrendAnalyticsService();
    final signal = analytics.getSellingSignal(record);
    final advice = analytics.getSignalAdvice(signal);
    final trendPoints = analytics.generate7DayTrend(record);

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      title: Row(
        children: [
          const Icon(Icons.analytics_rounded, color: AppTheme.emeraldAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${record.commodity} भाव विश्लेषण',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${record.market} (${record.district}, ${record.state})',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
            const SizedBox(height: 12),

            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.emeraldAccent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.emeraldAccent.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.lightbulb_rounded,
                        color: AppTheme.harvestGold,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'AgroMitra बाजार संकेत: ${signal.name.toUpperCase()}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.emeraldAccent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    advice,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: isDark ? Colors.white : const Color(0xFF166534),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 14),

            const Text(
              '7-दिवसीय मॉडल भाव रुझान (₹/क्विंटल):',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(trendPoints.length, (i) {
                final val = trendPoints[i];
                final maxVal = trendPoints.reduce((a, b) => a > b ? a : b);
                final minVal = trendPoints.reduce((a, b) => a < b ? a : b);
                final heightFactor = (maxVal == minVal)
                    ? 0.5
                    : ((val - minVal) / (maxVal - minVal)).clamp(0.2, 1.0);

                return Column(
                  children: [
                    Text(
                      val.toStringAsFixed(0),
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      width: 16,
                      height: 50 * heightFactor,
                      decoration: BoxDecoration(
                        color: i == trendPoints.length - 1
                            ? AppTheme.emeraldAccent
                            : (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'D${i + 1}',
                      style: const TextStyle(fontSize: 9, color: Colors.grey),
                    ),
                  ],
                );
              }),
            ),

            if (record.mspPrice != null) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('सरकारी न्यूनतम समर्थन मूल्य (MSP):', style: TextStyle(fontSize: 12)),
                  Text(
                    '₹${record.mspPrice!.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.harvestGold,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('बंद करें'),
        ),
        ElevatedButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            context.push(AppRoutes.agroMitra);
          },
          icon: const Icon(Icons.psychology_rounded, size: 16),
          label: const Text('AgroMitra से पूछें'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryGreen,
            foregroundColor: Colors.white,
          ),
        ),
      ],
    );
  }
}
