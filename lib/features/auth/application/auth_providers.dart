import 'package:clock/clock.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Account and session storage.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => DriftAuthRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(passwordHasherProvider),
  ),
);

/// The registered user, or `null`.
final userProvider = StreamProvider<UserProfile?>(
  (ref) => ref.watch(authRepositoryProvider).watchUser(),
);

/// Whether an unlock PIN is set on the local account.
final hasPinProvider = StreamProvider<bool>(
  (ref) => ref.watch(authRepositoryProvider).watchHasPin(),
);

/// Everything that must be ready before the first real screen:
/// the database is open, old soft-deleted transactions are purged, due
/// recurring rules are materialized and local reminders are scheduled.
final appStartupProvider = FutureProvider<void>((ref) async {
  await ref.watch(databaseProvider.future);
  await ref
      .read(transactionRepositoryProvider)
      .purgeDeleted(const Duration(days: 30));
  await ref
      .read(recurringRepositoryProvider)
      .materializeDue(LocalDate.of(clock.now()));
  try {
    await ref.read(reminderSchedulerProvider).reschedule();
  } on Object catch (error) {
    // Platform notification issues must never block the app from opening.
    AppLogger.error('Startup reminder schedule failed: ${error.runtimeType}');
  }
});

/// Sign-in state of the app. Drives the router.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthStatus>(AuthController.new);

/// Owns the [AuthStatus] state machine:
///
/// ```text
/// noAccount --register--> unlocked
/// signedOut --signIn----> unlocked
/// unlocked  --lock------> locked     (only when app lock is on)
/// locked    --unlock----> unlocked
/// any       --signOut---> signedOut
/// ```
class AuthController extends AsyncNotifier<AuthStatus> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  Future<AuthStatus> build() async {
    await ref.watch(appStartupProvider.future);
    final status = await _repo.currentStatus();
    if (status == AuthStatus.unlocked) {
      final settings = await ref.read(settingsRepositoryProvider).get();
      // A remembered session still needs unlocking on cold start when app lock
      // is enabled.
      if (settings.appLockEnabled) return AuthStatus.locked;
    }
    return status;
  }

  /// Creates the account and signs in.
  Future<Result<void>> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await _repo.register(
      name: name,
      email: email,
      password: password,
    );
    if (result.isOk) state = const AsyncData(AuthStatus.unlocked);
    return result;
  }

  /// Signs in with email and password.
  Future<Result<void>> signIn({
    required String email,
    required String password,
  }) async {
    final result = await _repo.signIn(email: email, password: password);
    if (result.isOk) state = const AsyncData(AuthStatus.unlocked);
    return result;
  }

  /// Ends the session.
  Future<Result<void>> signOut() async {
    final result = await _repo.signOut();
    if (result.isOk) state = const AsyncData(AuthStatus.signedOut);
    return result;
  }

  /// Engages the lock screen. Does nothing unless signed in and unlocked.
  void lock() {
    if (state.value == AuthStatus.unlocked) {
      state = const AsyncData(AuthStatus.locked);
    }
  }

  /// Unlocks with the system biometric prompt.
  Future<Result<void>> unlockWithBiometric() async {
    if (state.value != AuthStatus.locked) return const Ok(null);
    final settings = await ref.read(settingsRepositoryProvider).get();
    if (!settings.biometricEnabled) {
      return const Err(
        AuthFailure(
          AuthFailureReason.biometricUnavailable,
          'Biometric unlock is not enabled.',
        ),
      );
    }
    final passed = await ref
        .read(biometricAuthProvider)
        .authenticate('Unlock ExpenseTracker');
    if (!passed) {
      return const Err(
        AuthFailure(
          AuthFailureReason.biometricUnavailable,
          'Biometric check did not succeed. Try again or use your PIN or password.',
        ),
      );
    }
    state = const AsyncData(AuthStatus.unlocked);
    return const Ok(null);
  }

  /// Unlocks with the configured PIN.
  Future<Result<void>> unlockWithPin(String pin) async {
    final result = await _repo.verifyPin(pin);
    if (result.isOk) state = const AsyncData(AuthStatus.unlocked);
    return result;
  }

  /// Unlocks with the account password (fallback for PIN or biometrics).
  Future<Result<void>> unlockWithPassword(String password) async {
    final result = await _repo.verifyPassword(password);
    if (result.isOk) state = const AsyncData(AuthStatus.unlocked);
    return result;
  }
}

/// Turns the biometric lock on or off.
///
/// Turning it on requires a successful prompt first, so the user cannot
/// lock themselves out with biometrics that do not work.
Future<Result<void>> setBiometricLock(
  WidgetRef ref, {
  required bool enabled,
}) async {
  if (enabled) {
    final biometric = ref.read(biometricAuthProvider);
    if (!await biometric.isAvailable()) {
      return const Err(
        AuthFailure(
          AuthFailureReason.biometricUnavailable,
          'Set up fingerprint or face unlock in your device settings first.',
        ),
      );
    }
    if (!await biometric.authenticate('Confirm to enable biometric lock')) {
      return const Err(
        AuthFailure(
          AuthFailureReason.biometricUnavailable,
          'Biometric check did not succeed.',
        ),
      );
    }
  }
  return ref
      .read(settingsRepositoryProvider)
      .setBiometricEnabled(enabled: enabled);
}
