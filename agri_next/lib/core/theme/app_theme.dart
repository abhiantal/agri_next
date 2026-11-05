import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// ============================================================
/// AgriNext Premium Theme Engine
/// Tailored for Modern Agriculture & Trade:
/// - High-contrast outdoor readability for farmers
/// - Organic, rich emerald, harvest gold, and soil tones
/// - Pristine Light Theme & Deep Forest OLED Dark Theme
/// - Native Indic & English typography rendering
/// ============================================================
class AppTheme {
  AppTheme._();

  // ------------------------------------------------------------
  // BRAND COLOR PALETTE
  // ------------------------------------------------------------
  static const Color primaryGreen = Color(0xFF1B5E20);      // Deep Forest Green
  static const Color secondaryGreen = Color(0xFF2E7D32);    // Lush Agro Green
  static const Color emeraldAccent = Color(0xFF10B981);     // Fresh Sprout Emerald
  static const Color harvestGold = Color(0xFFF59E0B);       // Golden Wheat (Mandi Prosperity)
  static const Color sunAmber = Color(0xFFD97706);          // Sunlight Amber
  static const Color earthTerracotta = Color(0xFF78350F);   // Fertile Soil / Clay
  static const Color skyAzure = Color(0xFF0284C7);          // Irrigation & Clear Skies
  static const Color mintFresh = Color(0xFF34D399);         // Young Seedling Mint
  static const Color dangerAlert = Color(0xFFDC2626);       // Pest / Disease Warning
  static const Color successGreen = Color(0xFF16A34A);      // Verified Trade / High Yield

  // ------------------------------------------------------------
  // EXCLUSIVE BRAND GRADIENTS
  // ------------------------------------------------------------
  static const LinearGradient agroHeroGradient = LinearGradient(
    colors: [Color(0xFF1B5E20), Color(0xFF2E7D32), Color(0xFF059669)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient harvestGoldGradient = LinearGradient(
    colors: [Color(0xFFD97706), Color(0xFFF59E0B)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient skyWeatherGradient = LinearGradient(
    colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient fertileSoilGradient = LinearGradient(
    colors: [Color(0xFF451A03), Color(0xFF78350F)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cardGlowGradientLight = LinearGradient(
    colors: [Colors.white, Color(0xFFF4F9F4)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient cardGlowGradientDark = LinearGradient(
    colors: [Color(0xFF121B14), Color(0xFF0C140E)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  // ------------------------------------------------------------
  // LIGHT THEME (Optimized for Outdoor Sunlight Legibility)
  // ------------------------------------------------------------
  static ThemeData getLightTheme() {
    const lightColorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: primaryGreen,
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFD1E7D1),
      onPrimaryContainer: Color(0xFF0D3310),
      secondary: secondaryGreen,
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFE8F5E9),
      onSecondaryContainer: Color(0xFF1B5E20),
      tertiary: harvestGold,
      onTertiary: Colors.white,
      tertiaryContainer: Color(0xFFFEF3C7),
      onTertiaryContainer: Color(0xFF78350F),
      error: dangerAlert,
      onError: Colors.white,
      errorContainer: Color(0xFFFEE2E2),
      onErrorContainer: Color(0xFF7F1D1D),
      surface: Color(0xFFF8FAF7),
      onSurface: Color(0xFF0F172A),
      surfaceContainerHighest: Color(0xFFEDF2EC),
      onSurfaceVariant: Color(0xFF475569),
      outline: Color(0xFFCBD5E1),
      outlineVariant: Color(0xFFE2E8F0),
    );

    final textTheme = GoogleFonts.interTextTheme(
      ThemeData.light().textTheme.copyWith(
        displayLarge: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
        headlineLarge: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
        headlineMedium: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
        titleLarge: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
        titleMedium: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
        bodyLarge: const TextStyle(color: Color(0xFF334155), fontSize: 16),
        bodyMedium: const TextStyle(color: Color(0xFF475569), fontSize: 14),
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: lightColorScheme,
      scaffoldBackgroundColor: const Color(0xFFF8FAF7),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryGreen,
          foregroundColor: Colors.white,
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: primaryGreen, width: 2.0),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // DARK THEME (Deep Forest OLED Theme)
  // ------------------------------------------------------------
  static ThemeData getDarkTheme() {
    const darkColorScheme = ColorScheme(
      brightness: Brightness.dark,
      primary: emeraldAccent,
      onPrimary: Color(0xFF04210D),
      primaryContainer: Color(0xFF14381C),
      onPrimaryContainer: Color(0xFFA7F3D0),
      secondary: mintFresh,
      onSecondary: Color(0xFF022616),
      secondaryContainer: Color(0xFF0F3B25),
      onSecondaryContainer: Color(0xFF6EE7B7),
      tertiary: harvestGold,
      onTertiary: Color(0xFF451A03),
      tertiaryContainer: Color(0xFF4A2B09),
      onTertiaryContainer: Color(0xFFFDE68A),
      error: Color(0xFFEF4444),
      onError: Colors.white,
      errorContainer: Color(0xFF450A0A),
      onErrorContainer: Color(0xFFFCA5A5),
      surface: Color(0xFF0A0F0B),
      onSurface: Color(0xFFF1F5F9),
      surfaceContainerHighest: Color(0xFF131A15),
      onSurfaceVariant: Color(0xFF94A3B8),
      outline: Color(0xFF233527),
      outlineVariant: Color(0xFF19261C),
    );

    final textTheme = GoogleFonts.interTextTheme(
      ThemeData.dark().textTheme.copyWith(
        displayLarge: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF8FAFC)),
        headlineLarge: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF8FAFC)),
        headlineMedium: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF8FAFC)),
        titleLarge: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFFF8FAFC)),
        titleMedium: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFFE2E8F0)),
        bodyLarge: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 16),
        bodyMedium: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
      ),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: darkColorScheme,
      scaffoldBackgroundColor: const Color(0xFF0A0F0B),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: const Color(0xFF0F1710),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        titleTextStyle: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        color: const Color(0xFF121B14),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: Color(0xFF1F2E22), width: 1.0),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: emeraldAccent,
          foregroundColor: const Color(0xFF04210D),
          elevation: 2,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF121B14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF233527), width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF1F2E22), width: 1.2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: emeraldAccent, width: 2.0),
        ),
      ),
    );
  }
}
