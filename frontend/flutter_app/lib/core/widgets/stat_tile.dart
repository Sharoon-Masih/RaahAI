import 'package:flutter/material.dart';
import '../theme/app_theme_extension.dart';
import '../utils/motion_utils.dart';

/// StatTile for dashboard and overview screens with count-up animation,
/// title, icon, and optional change/trend badge.
class StatTile extends StatefulWidget {
  const StatTile({
    super.key,
    required this.title,
    required this.count,
    required this.icon,
    this.iconColor,
    this.trendLabel,
    this.isPositiveTrend = true,
    this.onTap,
  });

  final String title;
  final int count;
  final IconData icon;
  final Color? iconColor;
  final String? trendLabel;
  final bool isPositiveTrend;
  final VoidCallback? onTap;

  @override
  State<StatTile> createState() => _StatTileState();
}

class _StatTileState extends State<StatTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late Animation<double> _countAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: AppMotion.countUpDuration,
    );
    _countAnimation = Tween<double>(
      begin: 0,
      end: widget.count.toDouble(),
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: AppMotion.defaultCurve,
    ));
    _animController.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.isReducedMotion(context)) {
      _animController.duration = Duration.zero;
      _animController.value = 1.0;
    } else {
      _animController.duration = AppMotion.countUpDuration;
    }
  }

  @override
  void didUpdateWidget(covariant StatTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.count != widget.count) {
      _countAnimation = Tween<double>(
        begin: oldWidget.count.toDouble(),
        end: widget.count.toDouble(),
      ).animate(CurvedAnimation(
        parent: _animController,
        curve: AppMotion.defaultCurve,
      ));
      if (AppMotion.isReducedMotion(context)) {
        _animController.value = 1.0;
      } else {
        _animController
          ..reset()
          ..forward();
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final primary = theme.colorScheme.primary;
    final iconColor = widget.iconColor ?? primary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: appTheme.borderColor, width: 1),
            boxShadow: appTheme.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: iconColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      widget.icon,
                      size: 22,
                      color: iconColor,
                    ),
                  ),
                  if (widget.trendLabel != null)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: (widget.isPositiveTrend
                                  ? appTheme.statusApproved
                                  : appTheme.statusObjectionRaised)
                              .withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.isPositiveTrend
                                  ? Icons.trending_up_rounded
                                  : Icons.trending_down_rounded,
                              size: 14,
                              color: widget.isPositiveTrend
                                  ? appTheme.statusApproved
                                  : appTheme.statusObjectionRaised,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                widget.trendLabel!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: widget.isPositiveTrend
                                      ? appTheme.statusApproved
                                      : appTheme.statusObjectionRaised,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              AnimatedBuilder(
                animation: _countAnimation,
                builder: (context, _) {
                  return Text(
                    _countAnimation.value.toInt().toString(),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  );
                },
              ),
              const SizedBox(height: 4),
              Text(
                widget.title,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.textTheme.bodySmall?.color?.withOpacity(0.7),
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
