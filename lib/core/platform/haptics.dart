import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tactile feedback, behind an interface so tests can count calls.
abstract interface class Haptics {
  /// Tick for selection changes (tabs, chips, radial menu items).
  void selection();

  /// Light tap (snap, small confirmation).
  void light();

  /// Confirmation of a completed action (save, goal reached).
  void success();

  /// Warning (delete, wrong PIN).
  void warning();
}

/// [Haptics] using the platform's haptic engine.
class PlatformHaptics implements Haptics {
  /// Creates the haptics helper.
  const PlatformHaptics();

  @override
  void selection() => HapticFeedback.selectionClick();

  @override
  void light() => HapticFeedback.lightImpact();

  @override
  void success() => HapticFeedback.mediumImpact();

  @override
  void warning() => HapticFeedback.heavyImpact();
}

/// Haptic feedback. Overridden with a fake in tests.
final hapticsProvider = Provider<Haptics>((ref) => const PlatformHaptics());
