import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../utils/motion_utils.dart';

enum AppButtonVariant {
  gradientPrimary,
  secondary,
  tonal,
  danger,
  ghost,
}

/// Primary button component with multiple variants, loading states,
/// and subtle tactile scale-down (0.97) micro-interaction on tap.
/// Reference: Build Plan Section T8.2.
class AppButton extends StatefulWidget {
  const AppButton({
    super.key,
    String? text,
    String? label,
    this.onPressed,
    this.variant = AppButtonVariant.gradientPrimary,
    this.isLoading = false,
    this.icon,
    this.fullWidth = true,
    this.height = 48.0,
  }) : text = text ?? label ?? '';

  final String text;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool isLoading;
  final IconData? icon;
  final bool fullWidth;
  final double height;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _isPressed = false;

  void _onPointerDown(PointerDownEvent event) {
    if (widget.onPressed != null && !widget.isLoading) {
      setState(() => _isPressed = true);
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (_isPressed) {
      setState(() => _isPressed = false);
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (_isPressed) {
      setState(() => _isPressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isEnabled = widget.onPressed != null && !widget.isLoading;
    final reduceMotion = AppMotion.isReducedMotion(context);

    Widget childContent = Row(
      mainAxisSize: widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(
                widget.variant == AppButtonVariant.ghost ||
                        widget.variant == AppButtonVariant.tonal
                    ? colorScheme.primary
                    : Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 10),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 20),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            widget.text,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: _getTextColor(colorScheme, isEnabled),
            ),
          ),
        ),
      ],
    );

    Widget buttonWidget;

    if (widget.variant == AppButtonVariant.gradientPrimary) {
      buttonWidget = Container(
        height: widget.height,
        width: widget.fullWidth ? double.infinity : null,
        decoration: BoxDecoration(
          gradient: isEnabled ? AppColors.heroGradient : null,
          color: isEnabled ? null : theme.disabledColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(14),
          boxShadow: isEnabled
              ? [
                  BoxShadow(
                    color: const Color(0xFF0E7C66).withOpacity(0.24),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: isEnabled ? widget.onPressed : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Center(child: childContent),
            ),
          ),
        ),
      );
    } else {
      ButtonStyle style;
      switch (widget.variant) {
        case AppButtonVariant.secondary:
          style = OutlinedButton.styleFrom(
            minimumSize:
                Size(widget.fullWidth ? double.infinity : 0, widget.height),
            side: BorderSide(color: theme.dividerColor, width: 1),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            foregroundColor: colorScheme.onSurface,
          );
          buttonWidget = OutlinedButton(
            onPressed: isEnabled ? widget.onPressed : null,
            style: style,
            child: childContent,
          );
          break;

        case AppButtonVariant.tonal:
          style = FilledButton.styleFrom(
            minimumSize:
                Size(widget.fullWidth ? double.infinity : 0, widget.height),
            backgroundColor: colorScheme.primaryContainer,
            foregroundColor: colorScheme.onPrimaryContainer,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            elevation: 0,
          );
          buttonWidget = FilledButton(
            onPressed: isEnabled ? widget.onPressed : null,
            style: style,
            child: childContent,
          );
          break;

        case AppButtonVariant.danger:
          style = FilledButton.styleFrom(
            minimumSize:
                Size(widget.fullWidth ? double.infinity : 0, widget.height),
            backgroundColor: colorScheme.error,
            foregroundColor: colorScheme.onError,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            elevation: 0,
          );
          buttonWidget = FilledButton(
            onPressed: isEnabled ? widget.onPressed : null,
            style: style,
            child: childContent,
          );
          break;

        case AppButtonVariant.ghost:
          style = TextButton.styleFrom(
            minimumSize:
                Size(widget.fullWidth ? double.infinity : 0, widget.height),
            foregroundColor: colorScheme.primary,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          );
          buttonWidget = TextButton(
            onPressed: isEnabled ? widget.onPressed : null,
            style: style,
            child: childContent,
          );
          break;

        case AppButtonVariant.gradientPrimary:
          buttonWidget = const SizedBox.shrink();
          break;
      }
    }

    final scale = (!reduceMotion && _isPressed && isEnabled)
        ? AppMotion.buttonPressScale
        : 1.0;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: widget.isLoading ? '${widget.text}, loading' : widget.text,
      child: Listener(
        onPointerDown: _onPointerDown,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        child: AnimatedScale(
          scale: scale,
          duration:
              reduceMotion ? Duration.zero : AppMotion.buttonPressDuration,
          curve: AppMotion.defaultCurve,
          child: buttonWidget,
        ),
      ),
    );
  }

  Color _getTextColor(ColorScheme colorScheme, bool isEnabled) {
    if (!isEnabled) return colorScheme.onSurface.withOpacity(0.38);
    switch (widget.variant) {
      case AppButtonVariant.gradientPrimary:
      case AppButtonVariant.danger:
        return Colors.white;
      case AppButtonVariant.secondary:
        return colorScheme.onSurface;
      case AppButtonVariant.tonal:
        return colorScheme.onPrimaryContainer;
      case AppButtonVariant.ghost:
        return colorScheme.primary;
    }
  }
}
