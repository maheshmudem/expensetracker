import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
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

/// Everything that must be ready before the first real screen:
/// the database is open and old soft-deleted transactions are purged.
final appStartupProvider = FutureProvider<void>((ref) async {
  await ref.watch(databaseProvider.future);
  await ref
      .read(transactionRepositoryProvider)
      .purgeDeleted(const Duration(days: 30));
});

/// Sign-in state of the app. Drives the router.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthStatus>(AuthController.new);

/// Owns the [AuthStatus] state machine:
///
/// ```text
/// noAccount --register--> unlocked
/// signedOut --signIn----> unlocked
/// unlocked  --lock------> locked     (only when biometric lock is on)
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
      // A remembered session still needs the biometric check on cold start.
      if (settings.biometricEnabled) return AuthStatus.locked;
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
    final passed = await ref
        .read(biometricAuthProvider)
        .authenticate('Unlock ExpenseTracker');
    if (!passed) {
      return const Err(
        AuthFailure(
          AuthFailureReason.biometricUnavailable,
          'Biometric check did not succeed. Try again or use your password.',
        ),
      );
    }
    state = const AsyncData(AuthStatus.unlocked);
    return const Ok(null);
  }

  /// Unlocks with the account password (fallback for biometrics).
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
