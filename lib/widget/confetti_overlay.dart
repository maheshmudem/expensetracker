import 'dart:math' as math;

import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Imperatively triggers bursts on a [ConfettiOverlay].
class ConfettiController extends ChangeNotifier {
  int _burstCount = 0;

  /// Number of bursts requested so far.
  int get burstCount => _burstCount;

  /// Triggers a single finite confetti burst.
  void burst() {
    _burstCount++;
    notifyListeners();
  }
}

/// Lightweight, zero-dependency celebration overlay driven by [controller].
///
/// Spawns colourful particles from the top-centre with gravity, drag and spin
/// over a finite duration. Under reduced motion (`!AppMotion.of(context).enabled`),
/// bursts are a clean no-op. Always wrapped in [IgnorePointer] so taps pass
/// through unimpeded.
class ConfettiOverlay extends StatefulWidget {
  /// Creates a confetti overlay controlled by [controller].
  const ConfettiOverlay({
    required this.controller,
    this.particleCount = 45,
    super.key,
  });

  /// Controller used to trigger bursts.
  final ConfettiController controller;

  /// Number of particles spawned per burst.
  final int particleCount;

  @override
  State<ConfettiOverlay> createState() => _ConfettiOverlayState();
}

class _ConfettiOverlayState extends State<ConfettiOverlay>
    with SingleTickerProviderStateMixin {
  static const Duration _duration = Duration(milliseconds: 1400);

  late final AnimationController _animation;
  final math.Random _random = math.Random();
  List<_ConfettiParticle> _particles = const [];

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(vsync: this, duration: _duration);
    widget.controller.addListener(_onBurst);
  }

  @override
  void didUpdateWidget(ConfettiOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onBurst);
      widget.controller.addListener(_onBurst);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onBurst);
    _animation.dispose();
    super.dispose();
  }

  void _onBurst() {
    if (!mounted) return;
    if (!AppMotion.of(context).enabled) return;

    final colors = context.colors;
    final palette = <Color>[
      colors.brand,
      colors.success,
      colors.warning,
      colors.info,
      AppTheme.catFood,
      AppTheme.catShopping,
      AppTheme.catHealth,
      AppTheme.secondary,
    ];

    _particles = List<_ConfettiParticle>.generate(widget.particleCount, (i) {
      final angle = -math.pi / 2 + (_random.nextDouble() - 0.5) * 1.9;
      final speed = 180 + _random.nextDouble() * 340;
      return _ConfettiParticle(
        originX: 0.5 + (_random.nextDouble() - 0.5) * 0.22,
        originY: 0.06 + _random.nextDouble() * 0.05,
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed * 0.65,
        gravity: 780 + _random.nextDouble() * 320,
        drag: 1.4 + _random.nextDouble() * 0.9,
        width: 5.5 + _random.nextDouble() * 4.5,
        height: 3.5 + _random.nextDouble() * 3.5,
        rotation: _random.nextDouble() * math.pi * 2,
        spin: (_random.nextDouble() - 0.5) * 14,
        tiltPhase: _random.nextDouble() * math.pi * 2,
        tiltSpeed: 6 + _random.nextDouble() * 8,
        isCircle: i % 5 == 0,
        color: palette[i % palette.length],
      );
    });

    _animation.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          if (_particles.isEmpty ||
              _animation.isDismissed ||
              _animation.isCompleted) {
            return const SizedBox.shrink();
          }
          return SizedBox.expand(
            child: CustomPaint(
              painter: _ConfettiPainter(
                particles: _particles,
                progress: _animation.value,
                durationSeconds: _duration.inMilliseconds / 1000.0,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ConfettiParticle {
  const _ConfettiParticle({
    required this.originX,
    required this.originY,
    required this.vx,
    required this.vy,
    required this.gravity,
    required this.drag,
    required this.width,
    required this.height,
    required this.rotation,
    required this.spin,
    required this.tiltPhase,
    required this.tiltSpeed,
    required this.isCircle,
    required this.color,
  });

  final double originX;
  final double originY;
  final double vx;
  final double vy;
  final double gravity;
  final double drag;
  final double width;
  final double height;
  final double rotation;
  final double spin;
  final double tiltPhase;
  final double tiltSpeed;
  final bool isCircle;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter({
    required this.particles,
    required this.progress,
    required this.durationSeconds,
  });

  final List<_ConfettiParticle> particles;
  final double progress;
  final double durationSeconds;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress * durationSeconds;
    final opacity = progress < 0.72
        ? 1.0
        : ((1.0 - progress) / 0.28).clamp(0.0, 1.0);
    if (opacity <= 0) return;

    final paint = Paint()..style = PaintingStyle.fill;

    for (final p in particles) {
      // Analytical damped motion with constant gravity.
      final damp = (1.0 - math.exp(-p.drag * t)) / p.drag;
      final x = p.originX * size.width + p.vx * damp;
      final y = p.originY * size.height + p.vy * damp + 0.5 * p.gravity * t * t;

      if (y > size.height + 20 || x < -20 || x > size.width + 20) continue;

      paint.color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.rotation + p.spin * t);
      final flutter = math
          .cos(p.tiltPhase + p.tiltSpeed * t)
          .abs()
          .clamp(0.25, 1.0);
      canvas.scale(1.0, flutter);

      if (p.isCircle) {
        canvas.drawCircle(Offset.zero, p.width * 0.45, paint);
      } else {
        final rect = Rect.fromCenter(
          center: Offset.zero,
          width: p.width,
          height: p.height,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.particles != particles;
}
