import 'package:flutter/material.dart';

/// ============================================================
/// AgriNext Card Color & Styling Engine
/// Purpose-built for modern agriculture:
/// - Mandi Market Price Trends (Bullish Green / Bearish Red / Stable)
/// - Marketplace Cards (Farmer Produce / Buyer Demands / Machinery Services)
/// - Weather Forecast & Soil Cards
/// - AI Problem & Diagnostic Alerts (Pests, Diseases, Soil Health)
/// - Crop Categories (Grains, Vegetables, Cash Crops, Fruits)
/// ============================================================

enum MarketplaceCardType {
  farmerListing,    // Green / Organic
  buyerRequirement, // Blue / Corporate Commerce
  serviceProvider,  // Amber / Machinery & Equipment
}

enum AiAlertSeverity {
  critical, // Pests, Fungal Blight, Severe Locust Alert (Crimson)
  warning,  // Fertilizer Deficit, Rain Delay, Frost Risk (Amber)
  success,  // Healthy Crop, Optimal Harvest, High Yield (Emerald)
  info,     // General Advice, Govt Scheme, Organic Tip (Azure)
}

/// Consolidated Card Style Definition
class AgriCardStyle {
  final Color background;
  final Color border;
  final Color accentColor;
  final Color textColor;
  final Color subtextColor;
  final Color badgeBackground;
  final Color badgeTextColor;
  final LinearGradient? gradient;
  final List<BoxShadow> shadows;

  const AgriCardStyle({
    required this.background,
    required this.border,
    required this.accentColor,
    required this.textColor,
    required this.subtextColor,
    required this.badgeBackground,
    required this.badgeTextColor,
    this.gradient,
    this.shadows = const [],
  });

  BoxDecoration toDecoration({double borderRadius = 18.0}) {
    return BoxDecoration(
      color: gradient == null ? background : null,
      gradient: gradient,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: border, width: 1.2),
      boxShadow: shadows,
    );
  }
}

class CardColorHelper {
  CardColorHelper._();

  // ------------------------------------------------------------
  // 1. MANDI MARKET TREND STYLING
  // ------------------------------------------------------------

  /// Bullish (Rate Increase), Bearish (Rate Decrease), Stable
  static AgriCardStyle forMandiTrend({
    required double changePercent,
    bool isDark = false,
  }) {
    if (changePercent > 0) {
      // Bullish / Profit
      return AgriCardStyle(
        background: isDark ? const Color(0xFF0F2417) : const Color(0xFFF0FDF4),
        border: isDark ? const Color(0xFF1E462B) : const Color(0xFFBBF7D0),
        accentColor: const Color(0xFF16A34A),
        textColor: isDark ? const Color(0xFFDCFCE7) : const Color(0xFF14532D),
        subtextColor: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
        badgeBackground: isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7),
        badgeTextColor: const Color(0xFF16A34A),
        shadows: [
          BoxShadow(
            color: const Color(0xFF16A34A).withValues(alpha: isDark ? 0.15 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      );
    } else if (changePercent < 0) {
      // Bearish / Down
      return AgriCardStyle(
        background: isDark ? const Color(0xFF261012) : const Color(0xFFFEF2F2),
        border: isDark ? const Color(0xFF4C1D24) : const Color(0xFFFECACA),
        accentColor: const Color(0xFFDC2626),
        textColor: isDark ? const Color(0xFFFEE2E2) : const Color(0xFF7F1D1D),
        subtextColor: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
        badgeBackground: isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2),
        badgeTextColor: const Color(0xFFDC2626),
        shadows: [
          BoxShadow(
            color: const Color(0xFFDC2626).withValues(alpha: isDark ? 0.15 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      );
    } else {
      // Stable / Neutral
      return AgriCardStyle(
        background: isDark ? const Color(0xFF1A1F24) : const Color(0xFFF8FAFC),
        border: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        accentColor: const Color(0xFF64748B),
        textColor: isDark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B),
        subtextColor: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        badgeBackground: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        badgeTextColor: const Color(0xFF475569),
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      );
    }
  }

  // ------------------------------------------------------------
  // 2. AGRICULTURAL MARKETPLACE STYLING (AgriConnect)
  // ------------------------------------------------------------

  static AgriCardStyle forMarketplace({
    required MarketplaceCardType type,
    bool isDark = false,
  }) {
    switch (type) {
      case MarketplaceCardType.farmerListing:
        // Farmer Produce For Sale (Fresh Lush Green)
        return AgriCardStyle(
          background: isDark ? const Color(0xFF102316) : Colors.white,
          border: isDark ? const Color(0xFF1F442A) : const Color(0xFFDCFCE7),
          accentColor: const Color(0xFF2E7D32),
          textColor: isDark ? const Color(0xFFF0FDF4) : const Color(0xFF0F172A),
          subtextColor: isDark ? const Color(0xFF86EFAC) : const Color(0xFF475569),
          badgeBackground: const Color(0xFF2E7D32).withValues(alpha: isDark ? 0.25 : 0.12),
          badgeTextColor: isDark ? const Color(0xFF4ADE80) : const Color(0xFF2E7D32),
          shadows: [
            BoxShadow(
              color: const Color(0xFF2E7D32).withValues(alpha: isDark ? 0.2 : 0.06),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        );

      case MarketplaceCardType.buyerRequirement:
        // Buyer Bulk Requirement (Commerce Indigo/Azure)
        return AgriCardStyle(
          background: isDark ? const Color(0xFF0F1B2E) : Colors.white,
          border: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFDBEAFE),
          accentColor: const Color(0xFF0284C7),
          textColor: isDark ? const Color(0xFFF0F9FF) : const Color(0xFF0F172A),
          subtextColor: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF475569),
          badgeBackground: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.25 : 0.12),
          badgeTextColor: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
          shadows: [
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.2 : 0.06),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        );

      case MarketplaceCardType.serviceProvider:
        // Machinery, Drone & Labor Services (Industrial Amber/Harvest)
        return AgriCardStyle(
          background: isDark ? const Color(0xFF261A0C) : Colors.white,
          border: isDark ? const Color(0xFF4A3416) : const Color(0xFFFEF3C7),
          accentColor: const Color(0xFFD97706),
          textColor: isDark ? const Color(0xFFFFFBEB) : const Color(0xFF0F172A),
          subtextColor: isDark ? const Color(0xFFFCD34D) : const Color(0xFF475569),
          badgeBackground: const Color(0xFFD97706).withValues(alpha: isDark ? 0.25 : 0.12),
          badgeTextColor: isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
          shadows: [
            BoxShadow(
              color: const Color(0xFFD97706).withValues(alpha: isDark ? 0.2 : 0.06),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        );
    }
  }

  // ------------------------------------------------------------
  // 3. AI FARMING DIAGNOSTIC & ALERT STYLING
  // ------------------------------------------------------------

  static AgriCardStyle forAiDiagnosis({
    required AiAlertSeverity severity,
    bool isDark = false,
  }) {
    switch (severity) {
      case AiAlertSeverity.critical:
        return AgriCardStyle(
          background: isDark ? const Color(0xFF2E0F14) : const Color(0xFFFFF1F2),
          border: isDark ? const Color(0xFF5A1A24) : const Color(0xFFFECDD3),
          accentColor: const Color(0xFFE11D48),
          textColor: isDark ? const Color(0xFFFFE4E6) : const Color(0xFF881337),
          subtextColor: isDark ? const Color(0xFFFDA4AF) : const Color(0xFF9F1239),
          badgeBackground: const Color(0xFFE11D48).withValues(alpha: isDark ? 0.25 : 0.12),
          badgeTextColor: const Color(0xFFE11D48),
          shadows: [
            BoxShadow(
              color: const Color(0xFFE11D48).withValues(alpha: isDark ? 0.25 : 0.08),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        );

      case AiAlertSeverity.warning:
        return AgriCardStyle(
          background: isDark ? const Color(0xFF2B1D0E) : const Color(0xFFFFFBEB),
          border: isDark ? const Color(0xFF573A1B) : const Color(0xFFFDE68A),
          accentColor: const Color(0xFFD97706),
          textColor: isDark ? const Color(0xFFFEF3C7) : const Color(0xFF78350F),
          subtextColor: isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E),
          badgeBackground: const Color(0xFFD97706).withValues(alpha: isDark ? 0.25 : 0.12),
          badgeTextColor: const Color(0xFFD97706),
          shadows: [
            BoxShadow(
              color: const Color(0xFFD97706).withValues(alpha: isDark ? 0.2 : 0.08),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        );

      case AiAlertSeverity.success:
        return AgriCardStyle(
          background: isDark ? const Color(0xFF0D2517) : const Color(0xFFF0FDF4),
          border: isDark ? const Color(0xFF1B4D2F) : const Color(0xFFBBF7D0),
          accentColor: const Color(0xFF16A34A),
          textColor: isDark ? const Color(0xFFDCFCE7) : const Color(0xFF14532D),
          subtextColor: isDark ? const Color(0xFF86EFAC) : const Color(0xFF166534),
          badgeBackground: const Color(0xFF16A34A).withValues(alpha: isDark ? 0.25 : 0.12),
          badgeTextColor: const Color(0xFF16A34A),
          shadows: [
            BoxShadow(
              color: const Color(0xFF16A34A).withValues(alpha: isDark ? 0.2 : 0.08),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        );

      case AiAlertSeverity.info:
        return AgriCardStyle(
          background: isDark ? const Color(0xFF0F1F2B) : const Color(0xFFF0F9FF),
          border: isDark ? const Color(0xFF1E3C54) : const Color(0xFFBAE6FD),
          accentColor: const Color(0xFF0284C7),
          textColor: isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0C4A6E),
          subtextColor: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
          badgeBackground: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.25 : 0.12),
          badgeTextColor: const Color(0xFF0284C7),
          shadows: [
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.2 : 0.08),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        );
    }
  }

  // ------------------------------------------------------------
  // 4. WEATHER & ENVIRONMENT CARD STYLING
  // ------------------------------------------------------------

  static AgriCardStyle forWeather({
    required String condition,
    bool isDark = false,
  }) {
    final lower = condition.toLowerCase();

    if (lower.contains('rain') || lower.contains('shower')) {
      // Rainy Weather Card
      return AgriCardStyle(
        background: isDark ? const Color(0xFF0E1A29) : const Color(0xFFF0F7FF),
        border: isDark ? const Color(0xFF1D3552) : const Color(0xFFC7DCFA),
        accentColor: const Color(0xFF2563EB),
        textColor: isDark ? const Color(0xFFEFF6FF) : const Color(0xFF1E3A8A),
        subtextColor: isDark ? const Color(0xFF93C5FD) : const Color(0xFF3B82F6),
        badgeBackground: const Color(0xFF2563EB).withValues(alpha: isDark ? 0.25 : 0.12),
        badgeTextColor: const Color(0xFF2563EB),
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF0D1E30), const Color(0xFF14273E)]
              : [const Color(0xFFE0EFFF), const Color(0xFFF0F7FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      );
    } else if (lower.contains('storm') || lower.contains('thunder')) {
      // Thunderstorm Card
      return AgriCardStyle(
        background: isDark ? const Color(0xFF1C142E) : const Color(0xFFF5F3FF),
        border: isDark ? const Color(0xFF3B2B5C) : const Color(0xFFDDD6FE),
        accentColor: const Color(0xFF7C3AED),
        textColor: isDark ? const Color(0xFFF5F3FF) : const Color(0xFF4C1D95),
        subtextColor: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9),
        badgeBackground: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.25 : 0.12),
        badgeTextColor: const Color(0xFF7C3AED),
      );
    } else {
      // Sunny / Clear Golden Sky
      return AgriCardStyle(
        background: isDark ? const Color(0xFF261C0D) : const Color(0xFFFFFBEB),
        border: isDark ? const Color(0xFF4D381A) : const Color(0xFFFDE68A),
        accentColor: const Color(0xFFF59E0B),
        textColor: isDark ? const Color(0xFFFEF3C7) : const Color(0xFF78350F),
        subtextColor: isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
        badgeBackground: const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.25 : 0.12),
        badgeTextColor: const Color(0xFFD97706),
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF2E200E), const Color(0xFF1F160A)]
              : [const Color(0xFFFEF3C7), const Color(0xFFFFFDF5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      );
    }
  }

  // ------------------------------------------------------------
  // 5. CROP CATEGORY COLOR ACCENTS
  // ------------------------------------------------------------

  static Color cropCategoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'grains':
      case 'cereals':
      case 'wheat':
      case 'rice':
        return const Color(0xFFF59E0B); // Golden Harvest
      case 'vegetables':
      case 'tomato':
      case 'potato':
        return const Color(0xFF10B981); // Fresh Green
      case 'fruits':
        return const Color(0xFFF97316); // Vibrant Coral
      case 'pulses':
      case 'legumes':
        return const Color(0xFF8B5CF6); // Rich Violet
      case 'cotton':
      case 'cash crops':
        return const Color(0xFF06B6D4); // Cyan
      case 'oilseeds':
      case 'mustard':
        return const Color(0xFFEAB308); // Sunflower Yellow
      default:
        return const Color(0xFF2E7D32); // Classic Agro Green
    }
  }
}
