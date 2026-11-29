import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/money/currency.dart';

/// User preferences stored in the database.
class AppSettings {
  /// Creates settings.
  const AppSettings({
    required this.currency,
    required this.onboardingSeen,
    required this.notificationsEnabled,
    required this.biometricEnabled,
    required this.autoLockSeconds,
  });

  /// Values before the database is available.
  static const AppSettings defaults = AppSettings(
    currency: Currency.usd,
    onboardingSeen: false,
    notificationsEnabled: true,
    biometricEnabled: false,
    autoLockSeconds: 60,
  );

  /// Currency all amounts are shown in.
  final Currency currency;

  /// Whether the onboarding pages were completed or skipped.
  final bool onboardingSeen;

  /// Notification preference (no notifications are sent yet).
  final bool notificationsEnabled;

  /// Whether the app locks and asks for biometrics.
  final bool biometricEnabled;

  /// Seconds in the background after which the app locks.
  final int autoLockSeconds;
}

/// Reads and changes [AppSettings].
abstract interface class SettingsRepository {
  /// Current settings, re-emitted on every change.
  Stream<AppSettings> watch();

  /// Current settings, read once.
  Future<AppSettings> get();

  /// Marks onboarding as done.
  Future<Result<void>> setOnboardingSeen();

  /// Changes the display currency.
  Future<Result<void>> setCurrency(Currency currency);

  /// Stores the notification preference.
  Future<Result<void>> setNotificationsEnabled({required bool enabled});

  /// Turns the biometric lock on or off.
  Future<Result<void>> setBiometricEnabled({required bool enabled});
}
