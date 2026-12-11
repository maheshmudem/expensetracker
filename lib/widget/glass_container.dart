import 'dart:ui';

import 'package:expensetracker/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// A frosted-glass card: blurs what is behind it and tints it with
/// `context.colors.glass` (or [color]).
class GlassContainer extends StatelessWidget {
  /// Creates a glass card.
  const GlassContainer({
    required this.child,
    this.borderRadius = 20,
    this.blur = 18,
    this.padding,
    this.color,
    this.borderColor,
    this.shadow = true,
    super.key,
  });

  /// Content.
  final Widget child;

  /// Corner radius.
  final double borderRadius;

  /// Blur sigma.
  final double blur;

  /// Inner padding.
  final EdgeInsetsGeometry? padding;

  /// Tint; defaults to `context.colors.glass`.
  final Color? color;

  /// Hairline border; defaults to `context.colors.outline` at half opacity.
  final Color? borderColor;

  /// Whether to paint a soft shadow.
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(borderRadius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: colors.shadow,
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: color ?? colors.glass,
              borderRadius: radius,
              border: Border.all(
                color: borderColor ?? colors.outline.withValues(alpha: 0.5),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
