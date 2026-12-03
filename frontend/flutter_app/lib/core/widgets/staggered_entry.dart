import 'dart:async';
import 'package:flutter/material.dart';
import '../utils/motion_utils.dart';

/// Wraps a list item or card to provide subtle slide-up + fade entrance
/// with an 80ms stagger delay (capped at [maxIndex] items).
/// Automatically respects OS reduced motion settings.
class StaggeredEntryItem extends StatefulWidget {
  const StaggeredEntryItem({
    super.key,
    required this.index,
    required this.child,
    this.maxIndex = AppMotion.maxStaggerItems,
    this.slideOffset = const Offset(0, 0.08),
    this.animationDuration = const Duration(milliseconds: 320),
  });

  final int index;
  final Widget child;
  final int maxIndex;
  final Offset slideOffset;
  final Duration animationDuration;

  @override
  State<StaggeredEntryItem> createState() => _StaggeredEntryItemState();
}

class _StaggeredEntryItemState extends State<StaggeredEntryItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;
  Timer? _delayTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.defaultCurve,
    );

    _slideAnimation = Tween<Offset>(
      begin: widget.slideOffset,
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: AppMotion.defaultCurve,
    ));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.isReducedMotion(context)) {
      _controller.value = 1.0;
      return;
    }

    if (!_controller.isAnimating && !_controller.isCompleted && _delayTimer == null) {
      final clampedIndex = widget.index.clamp(0, widget.maxIndex);
      final delay = Duration(milliseconds: clampedIndex * 80);

      if (delay == Duration.zero) {
        _controller.forward();
      } else {
        _delayTimer = Timer(delay, () {
          if (mounted) {
            _controller.forward();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.isReducedMotion(context)) {
      return widget.child;
    }

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: widget.child,
      ),
    );
  }
}
