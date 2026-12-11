import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:flutter/services.dart';

/// Best-effort check for rooted (Android) or jailbroken (iOS) devices.
///
/// Used only to show a warning: such checks can be bypassed and can misfire,
/// so they must never block the user from their own data.
abstract interface class DeviceIntegrity {
  /// Whether the device looks rooted or jailbroken.
  Future<bool> isCompromised();
}

/// [DeviceIntegrity] backed by the native checks in `MainActivity.kt` and
/// `AppDelegate.swift` (method channel `expensetracker/device_integrity`).
class PlatformDeviceIntegrity implements DeviceIntegrity {
  /// Creates the checker.
  const PlatformDeviceIntegrity();

  static const MethodChannel _channel = MethodChannel(
    'expensetracker/device_integrity',
  );

  @override
  Future<bool> isCompromised() async {
    try {
      return await _channel.invokeMethod<bool>('isCompromised') ?? false;
    } on Object catch (error) {
      // Missing on desktop/web or in tests: treat as not compromised.
      AppLogger.error('Integrity check unavailable: ${error.runtimeType}');
      return false;
    }
  }
}
