import 'package:flutter/material.dart';

/// Design system color constants for RaahAI Frontend v2.
/// Reference: Build Plan Section 3.
class AppColors {
  const AppColors._();

  // --- Light Theme Tokens ---
  static const Color primaryLight = Color(0xFF0E7C66);
  static const Color primaryDeepLight = Color(0xFF064E3B);
  static const Color primarySoftLight = Color(0xFFD1FAE5);
  static const Color accentLight = Color(0xFFF5A524);
  static const Color aiLight = Color(0xFF7C3AED);
  static const Color backgroundLight = Color(0xFFF5F8F7);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color borderLight = Color(0xFFE3ECE9);
  static const Color textPrimaryLight = Color(0xFF0F1F1B);
  static const Color textSecondaryLight = Color(0xFF5B6F69);

  // Status & semantic lights
  static const Color successLight = Color(0xFF16A34A);
  static const Color warningLight = Color(0xFFF59E0B);
  static const Color dangerLight = Color(0xFFDC2626);
  static const Color infoLight = Color(0xFF2563EB);

  // --- Dark Theme Tokens ---
  static const Color primaryDark = Color(0xFF34D3A5);
  static const Color primaryDeepDark = Color(0xFF0E7C66);
  static const Color primarySoftDark = Color(0xFF12332B);
  static const Color accentDark = Color(0xFFFBBF4A);
  static const Color aiDark = Color(0xFFA78BFA);
  static const Color backgroundDark = Color(0xFF0B1412);
  static const Color surfaceDark = Color(0xFF121E1B);
  static const Color borderDark = Color(0xFF1F2F2B);
  static const Color textPrimaryDark = Color(0xFFEAF4F1);
  static const Color textSecondaryDark = Color(0xFF9DB3AC);

  // Status & semantic darks (slightly lighter tints for dark backgrounds)
  static const Color successDark = Color(0xFF22C55E);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color dangerDark = Color(0xFFEF4444);
  static const Color infoDark = Color(0xFF3B82F6);

  // --- Severity Colours (Constant across modes) ---
  static const Color severityLow = Color(0xFF16A34A);
  static const Color severityMedium = Color(0xFFF59E0B);
  static const Color severityHigh = Color(0xFFEA580C);
  static const Color severityCritical = Color(0xFFDC2626);

  // --- Hero Gradient (135 degrees: #064E3B -> #0E7C66 -> #10B981) ---
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment(-0.7, -0.7), // approx 135 deg
    end: Alignment(0.7, 0.7),
    colors: [
      Color(0xFF064E3B),
      Color(0xFF0E7C66),
      Color(0xFF10B981),
    ],
  );
}
