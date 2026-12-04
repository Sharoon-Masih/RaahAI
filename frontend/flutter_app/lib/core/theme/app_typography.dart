import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design system typography for RaahAI Frontend v2.
/// Reference: Build Plan Section 3.
/// Headings: Plus Jakarta Sans (700 to 800)
/// Body: Inter (400 to 600)
/// Urdu: Noto Nastaliq Urdu
/// Tabular figures for counts and IDs.
class AppTypography {
  const AppTypography._();

  static TextTheme createTextTheme(Color textPrimary, Color textSecondary) {
    return TextTheme(
      // Display 32/40 (700-800)
      displayLarge: GoogleFonts.plusJakartaSans(
        fontSize: 32,
        height: 40 / 32,
        fontWeight: FontWeight.w800,
        color: textPrimary,
      ),
      displayMedium: GoogleFonts.plusJakartaSans(
        fontSize: 28,
        height: 36 / 28,
        fontWeight: FontWeight.w800,
        color: textPrimary,
      ),
      displaySmall: GoogleFonts.plusJakartaSans(
        fontSize: 26, // H1
        height: 32 / 26,
        fontWeight: FontWeight.w700,
        color: textPrimary,
      ),

      // Headings: H1: 26, H2: 20, H3: 17
      headlineLarge: GoogleFonts.plusJakartaSans(
        fontSize: 26, // H1
        height: 32 / 26,
        fontWeight: FontWeight.w700,
        color: textPrimary,
      ),
      headlineMedium: GoogleFonts.plusJakartaSans(
        fontSize: 20, // H2
        height: 26 / 20,
        fontWeight: FontWeight.w700,
        color: textPrimary,
      ),
      headlineSmall: GoogleFonts.plusJakartaSans(
        fontSize: 17, // H3
        height: 22 / 17,
        fontWeight: FontWeight.w600,
        color: textPrimary,
      ),

      // Titles
      titleLarge: GoogleFonts.plusJakartaSans(
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w700,
        color: textPrimary,
      ),
      titleMedium: GoogleFonts.plusJakartaSans(
        fontSize: 17,
        height: 22 / 17,
        fontWeight: FontWeight.w600,
        color: textPrimary,
      ),
      titleSmall: GoogleFonts.inter(
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w600,
        color: textPrimary,
      ),

      // Body: Body 15 (400-600)
      bodyLarge: GoogleFonts.inter(
        fontSize: 15,
        height: 22 / 15,
        fontWeight: FontWeight.w500,
        color: textPrimary,
      ),
      bodyMedium: GoogleFonts.inter(
        fontSize: 15,
        height: 22 / 15,
        fontWeight: FontWeight.w400,
        color: textPrimary,
      ),
      bodySmall: GoogleFonts.inter(
        fontSize: 13, // Small 13
        height: 18 / 13,
        fontWeight: FontWeight.w400,
        color: textSecondary,
      ),

      // Labels & Captions: Caption 12
      labelLarge: GoogleFonts.inter(
        fontSize: 14,
        height: 18 / 14,
        fontWeight: FontWeight.w600,
        color: textPrimary,
      ),
      labelMedium: GoogleFonts.inter(
        fontSize: 13,
        height: 16 / 13,
        fontWeight: FontWeight.w500,
        color: textSecondary,
      ),
      labelSmall: GoogleFonts.inter(
        fontSize: 12, // Caption 12
        height: 16 / 12,
        fontWeight: FontWeight.w400,
        color: textSecondary,
      ),
    );
  }

  /// Tabular figures text style for numbers, IDs, timestamps and financial amounts.
  static TextStyle tabularFigures(TextStyle baseStyle) {
    return baseStyle.copyWith(
      fontFeatures: const [
        FontFeature.tabularFigures(),
      ],
    );
  }

  /// Urdu typography using Noto Nastaliq Urdu with appropriate height.
  static TextStyle urdu({
    double fontSize = 16,
    FontWeight fontWeight = FontWeight.w400,
    Color? color,
    double height = 2.0,
  }) {
    return GoogleFonts.notoNastaliqUrdu(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
    );
  }
}
