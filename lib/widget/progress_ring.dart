import 'dart:math' as math;

import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';

/// A circular progress ring that animates to [progress].
///
/// It draws in from zero on first build and animates between values after
/// that (instantly under reduced motion). [progress] is clamped to 0..1 for
/// drawing, so over-target values show a full ring.
class ProgressRing extends StatelessWidget {
  /// Creates a ring.
  const ProgressRing({
    required this.progress,
    this.size = 64,
    this.stroke = 8,
    this.color,
    this.trackColor,
    this.child,
    super.key,
  });

  /// Fraction complete (0..1; larger values draw a full ring).
  final double progress;

  /// Diameter.
  final double size;

  /// Ring thickness.
  final double stroke;

  /// Progress colour; defaults to `context.colors.brand`.
  final Color? color;

  /// Track colour; defaults to `context.colors.outlineMuted`.
  final Color? trackColor;

  /// Content in the middle of the ring.
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final target = progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0);
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: target),
        duration: AppMotion.of(context).long,
        curve: AppMotion.standard,
        builder: (context, value, inner) => CustomPaint(
          painter: ProgressRingPainter(
            progress: value,
            stroke: stroke,
            color: color ?? colors.brand,
            trackColor: trackColor ?? colors.outlineMuted,
          ),
          child: inner,
        ),
        child: child == null ? null : Center(child: child),
      ),
    );
  }
}

/// Paints the track and the progress arc of a [ProgressRing].
class ProgressRingPainter extends CustomPainter {
  /// Creates the painter.
  const ProgressRingPainter({
    required this.progress,
    required this.stroke,
    required this.color,
    required this.trackColor,
  });

  /// Fraction drawn (0..1).
  final double progress;

  /// Ring thickness.
  final double stroke;

  /// Arc colour.
  final Color color;

  /// Track colour.
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = trackColor;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (progress <= 0) return;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * progress, false, arc);
  }

  @override
  bool shouldRepaint(ProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.stroke != stroke ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor;
}
