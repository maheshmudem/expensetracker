import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:local_auth/local_auth.dart';

/// Fingerprint / face prompt.
///
/// Biometrics gate the user interface only. The data itself is protected
/// by the database key in the platform keystore (see docs/security).
abstract interface class BiometricAuth {
  /// Whether the device has biometrics set up.
  Future<bool> isAvailable();

  /// Shows the system prompt with [reason]; `true` when the user passed.
  Future<bool> authenticate(String reason);
}

/// [BiometricAuth] using the `local_auth` plugin.
class LocalBiometricAuth implements BiometricAuth {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Object catch (error) {
      AppLogger.error('Biometric check failed: ${error.runtimeType}');
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on Object catch (error) {
      AppLogger.error('Biometric prompt failed: ${error.runtimeType}');
      return false;
    }
  }
}
