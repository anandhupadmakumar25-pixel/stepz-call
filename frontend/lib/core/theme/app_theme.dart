import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  // Clean Monochrome Light Grey & Pure White Palette
  static const Color canvasLightGrey = Color(0xFFF3F4F6);
  static const Color pearlWhite = Color(0xFFF9FAFB);
  static const Color softGrey = Color(0xFFE5E7EB);
  static const Color background = Color(0xFFF3F4F6);
  static const Color backgroundLight = Color(0xFFF9FAFB);
  static const Color sidebarBackground = Color(0xFFFFFFFF);
  static const Color sidebarNavy = Color(0xFFFFFFFF);
  static const Color navBackground = Color(0xFFFFFFFF);

  // Pristine Surfaces & Pure White Elevations
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSecondary = Color(0xFFF9FAFB);
  static const Color surfaceElevated = Color(0xFFFFFFFF);
  static const Color cardWhite = Color(0xFFFFFFFF);

  // Clean Neutral Grey Borders
  static const Color border = Color(0xFFE5E7EB);
  static const Color borderThin = Color(0xFFE5E7EB);
  static const Color borderSubtle = Color(0xFFF3F4F6);
  static const Color cardBorder = Color(0xFFE5E7EB);

  // Flat Crisp Card Tokens (Zero Glass Blur / Zero Gold)
  static const Color glassSurface = Color(0xFFFFFFFF);
  static const Color glassSurfaceLight = Color(0xFFFFFFFF);
  static const Color glassCard = Color(0xFFFFFFFF);
  static const Color glassCardSubtle = Color(0xFFF9FAFB);
  static const Color glassCardFill = Color(0xFFFFFFFF);
  static const Color glassCardHover = Color(0xFFFFFFFF);
  static const Color glassBorder = Color(0xFFE5E7EB);
  static const Color glassCardBorder = Color(0xFFE5E7EB);
  static const Color glassBorderHighlight = Color(0xFFD1D5DB);
  static const Color glassBorderGold = Color(0xFFD1D5DB);
  static const Color glassBorderCyan = Color(0xFFBFDBFE);

  // Corporate Blue Primary Action Tones (kept under legacy token names for compatibility)
  static const Color emerald = Color(0xFF2563EB);
  static const Color emeraldDark = Color(0xFF1D4ED8);
  static const Color emeraldLight = Color(0xFFEFF6FF);
  static const Color emeraldMint = Color(0xFF3B82F6);
  static const Color indigo = Color(0xFF2563EB);
  static const Color indigoAccent = Color(0xFF1D4ED8);
  static const Color accentViolet = Color(0xFF1E40AF);
  static const Color accentVioletLight = Color(0xFFDBEAFE);
  static const Color accentVioletDark = Color(0xFF1E3A8A);

  // Neutral Charcoal & Blue Accents (replacing gold)
  static const Color goldLuxury = Color(0xFF374151);
  static const Color goldLuxuryDark = Color(0xFF111827);
  static const Color goldLuxuryLight = Color(0xFFF3F4F6);
  static const Color goldAccent = Color(0xFF2563EB);
  static const Color sapphireRoyal = Color(0xFF2563EB);
  static const Color sapphireGlow = Color(0xFF1D4ED8);

  // Aliases mapped to Blue / Charcoal
  static const Color neonViolet = Color(0xFF374151);
  static const Color neonCyan = Color(0xFF2563EB);
  static const Color neonTeal = Color(0xFF1D4ED8);
  static const Color neonCoral = Color(0xFFDC2626);
  static const Color neonPeach = Color(0xFFD97706);
  static const Color neonSunset = Color(0xFFD97706);
  static const Color neonPink = Color(0xFFBE185D);
  static const Color neonLavender = Color(0xFF2563EB);

  // High-Contrast Black & Slate Typography
  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF374151);
  static const Color textMuted = Color(0xFF6B7280);
  static const Color textDark = Color(0xFF111827);
  static const Color textDarkSecondary = Color(0xFF374151);
  static const Color textDarkMuted = Color(0xFF6B7280);
  static const Color charcoal = Color(0xFF111827);
  static const Color charcoalBody = Color(0xFF374151);
  static const Color charcoalMuted = Color(0xFF6B7280);

  // Status Indicators
  static const Color mint = Color(0xFF16A34A);
  static const Color success = Color(0xFF16A34A);
  static const Color successLight = Color(0xFFECFDF5);
  static const Color coral = Color(0xFFDC2626);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerLight = Color(0xFFFEF2F2);
  static const Color amber = Color(0xFFD97706);
  static const Color warning = Color(0xFFD97706);
  static const Color warningLight = Color(0xFFFFFBEB);
  static const Color cyan = Color(0xFF2563EB);
  static const Color info = Color(0xFF2563EB);
  static const Color infoLight = Color(0xFFEFF6FF);

  // Navigation
  static const Color navHover = Color(0xFFF3F4F6);
  static const Color navActive = Color(0xFF2563EB);
  static const Color primaryDark = Color(0xFF1E40AF);
  static const Color secondaryDark = Color(0xFF111827);

  // Clean Solid-Feel Corporate Blue & Monochrome Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient luxuryGoldGradient = LinearGradient(
    colors: [Color(0xFF374151), Color(0xFF111827)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient emeraldGoldGradient = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sapphireGradient = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF1E40AF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient coralGradient = LinearGradient(
    colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cyanGradient = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient emeraldGradient = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient sunsetGradient = LinearGradient(
    colors: [Color(0xFF374151), Color(0xFF111827)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient glassCardGradient = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppTheme {
  static ThemeData get lightTheme {
    final textTheme = GoogleFonts.interTextTheme(ThemeData.light().textTheme);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.canvasLightGrey,
      primaryColor: AppColors.emerald,
      colorScheme: const ColorScheme.light(
        primary: AppColors.emerald,
        secondary: AppColors.goldLuxury,
        surface: AppColors.surface,
        error: AppColors.coral,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: AppColors.textPrimary,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.emerald.withValues(alpha: 0.14),
        secondarySelectedColor: AppColors.emerald.withValues(alpha: 0.14),
        checkmarkColor: AppColors.emeraldDark,
        labelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppColors.textPrimary,
        ),
        secondaryLabelStyle: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
        side: const BorderSide(color: AppColors.border),
      ),
      textTheme: textTheme.copyWith(
        displayLarge: GoogleFonts.inter(
          fontSize: 30,
          fontWeight: FontWeight.w900,
          color: AppColors.textPrimary,
          letterSpacing: -1.0,
        ),
        displayMedium: GoogleFonts.inter(
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: AppColors.textPrimary,
          letterSpacing: -0.7,
        ),
        headlineMedium: GoogleFonts.inter(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          letterSpacing: -0.4,
        ),
        titleLarge: GoogleFonts.inter(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          letterSpacing: -0.2,
        ),
        titleMedium: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        bodyLarge: GoogleFonts.inter(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary,
          height: 1.5,
        ),
        bodyMedium: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary,
          height: 1.45,
        ),
        bodySmall: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w400,
          color: AppColors.textMuted,
        ),
        labelLarge: GoogleFonts.inter(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
          letterSpacing: 0.1,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFE5E7EB), width: 1.0),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textMuted),
        labelStyle: GoogleFonts.inter(fontSize: 13, color: AppColors.textSecondary),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.emerald, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.coral, width: 1.0),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.emerald,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.2),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          side: const BorderSide(color: Color(0xFFD1D5DB), width: 1.0),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE2E8F0),
        thickness: 1,
        space: 1,
      ),
    );
  }

  // Set darkTheme alias to lightTheme so the entire app is fully Light Grey & Champagne Gold / Emerald Green
  static ThemeData get darkTheme => lightTheme;
}
