import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Builds a Material fade-through page transition (250ms ease-out),
/// automatically disabling motion when the OS requests reduced motion.
CustomTransitionPage<void> buildFadeThroughPage({
  required GoRouterState state,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 250),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final reduceMotion =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (reduceMotion) {
        return child;
      }

      final fadeIn = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.25, 1.0, curve: Curves.easeOut),
      );
      final scaleIn = Tween<double>(begin: 0.97, end: 1.0).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ),
      );
      final fadeOut = Tween<double>(begin: 1.0, end: 0.0).animate(
        CurvedAnimation(
          parent: secondaryAnimation,
          curve: const Interval(0.0, 0.35, curve: Curves.easeOut),
        ),
      );

      return FadeTransition(
        opacity: fadeOut,
        child: FadeTransition(
          opacity: fadeIn,
          child: ScaleTransition(
            scale: scaleIn,
            child: child,
          ),
        ),
      );
    },
  );
}
