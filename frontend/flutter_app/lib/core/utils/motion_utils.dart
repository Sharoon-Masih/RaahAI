import 'package:flutter/material.dart';

/// Centralized motion tokens and reduced-motion awareness for RaahAI Frontend v2.
/// Reference: Build Plan Section T8.2.
class AppMotion {
  AppMotion._();

  /// Maximum number of items in a list that receive staggered animation delay.
  static const int maxStaggerItems = 8;

  /// Stagger delay between sequential list items (80ms).
  static const Duration staggerDelay = Duration(milliseconds: 80);

  /// Count-up animation duration for stat tiles (1200ms easeOutCubic).
  static const Duration countUpDuration = Duration(milliseconds: 1200);

  /// Subtle scale-down duration for button press feedback (100ms).
  static const Duration buttonPressDuration = Duration(milliseconds: 100);

  /// Modal bottom sheet transition duration.
  static const Duration sheetDuration = Duration(milliseconds: 350);

  /// Animated success checkmark duration (600ms).
  static const Duration successCheckmarkDuration = Duration(milliseconds: 600);

  /// Standard ease out cubic curve for modern fluid UI motion.
  static const Curve defaultCurve = Curves.easeOutCubic;

  /// Spring-like bounce curve for success and sheet micro-interactions.
  static const Curve springCurve = Curves.elasticOut;

  /// Button press scale factor (0.97).
  static const double buttonPressScale = 0.97;

  /// Check whether the OS or user has requested reduced motion.
  static bool isReducedMotion(BuildContext context) {
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  /// Returns 0ms if reduced motion is requested, otherwise [normalDuration].
  static Duration durationOrZero(BuildContext context, Duration normalDuration) {
    return isReducedMotion(context) ? Duration.zero : normalDuration;
  }
}
