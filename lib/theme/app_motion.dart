import 'package:flutter/material.dart';

/// Motion tokens: one place for durations and curves.
///
/// Every duration collapses to zero when the system asks for reduced motion
/// (`MediaQuery.disableAnimations`), so animations never get in the way of
/// users who turned them off.
class AppMotion {
  const AppMotion._(this._enabled);

  /// Motion settings for the current context.
  factory AppMotion.of(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return reduce ? _reduced : _normal;
  }

  static const AppMotion _normal = AppMotion._(true);
  static const AppMotion _reduced = AppMotion._(false);

  final bool _enabled;

  /// Whether animations should play at all.
  bool get enabled => _enabled;

  Duration _d(int ms) => _enabled ? Duration(milliseconds: ms) : Duration.zero;

  /// 120 ms: taps, toggles, icon swaps.
  Duration get fast => _d(120);

  /// 220 ms: small transitions.
  Duration get short => _d(220);

  /// 350 ms: page and sheet transitions.
  Duration get medium => _d(350);

  /// 600 ms: counters, charts, progress rings.
  Duration get long => _d(600);

  /// 40 ms: delay between items of a staggered list.
  Duration get stagger => _d(40);

  /// Standard ease for most motion.
  static const Curve standard = Curves.easeOutCubic;

  /// Emphasised entrance.
  static const Curve emphasized = Curves.easeOutQuart;

  /// Playful overshoot (radial menu, pops).
  static const Curve spring = Curves.elasticOut;

  /// Gentle overshoot for snapping.
  static const Curve overshoot = Curves.easeOutBack;
}
