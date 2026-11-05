import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../models/mandi_price_model.dart';

class MandiPriceTicker extends StatelessWidget {
  final List<MandiPriceModel> records;
  final ValueChanged<MandiPriceModel>? onTap;

  const MandiPriceTicker({
    super.key,
    required this.records,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (records.isEmpty) return const SizedBox.shrink();

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        itemCount: records.length,
        separatorBuilder: (_, _) => Container(
          width: 1,
          height: 18,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
        ),
        itemBuilder: (context, index) {
          final item = records[index];
          final isGain = item.priceChangePercent >= 0;
          final changeStr =
              '${isGain ? '+' : ''}${item.priceChangePercent.toStringAsFixed(1)}%';

          return InkWell(
            onTap: () => onTap?.call(item),
            borderRadius: BorderRadius.circular(6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.commodity.split(' ').first,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '₹${item.modalPrice.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: isGain
                        ? AppTheme.emeraldAccent.withValues(alpha: 0.15)
                        : AppTheme.dangerAlert.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isGain
                            ? Icons.arrow_drop_up_rounded
                            : Icons.arrow_drop_down_rounded,
                        size: 14,
                        color: isGain ? AppTheme.emeraldAccent : AppTheme.dangerAlert,
                      ),
                      Text(
                        changeStr,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color:
                              isGain ? AppTheme.emeraldAccent : AppTheme.dangerAlert,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
