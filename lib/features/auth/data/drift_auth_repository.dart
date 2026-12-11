import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/security/password_hasher.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';

/// [AuthRepository] on the encrypted local database.
///
/// The password hash lives inside the encrypted database, so it is covered
/// by the same at-rest protection as the financial data and travels with
/// backups.
class DriftAuthRepository implements AuthRepository {
  /// Creates the repository.
  DriftAuthRepository(this._db, this._hasher);

  final AppDatabase _db;
  final PasswordHasher _hasher;

  static const AuthFailure _invalid = AuthFailure(
    AuthFailureReason.invalidCredentials,
    'Incorrect email or password.',
  );

  Future<UserAccountRow?> _user() =>
      _db.select(_db.userAccount).getSingleOrNull();

  @override
  Stream<UserProfile?> watchUser() {
    return _db
        .select(_db.userAccount)
        .watchSingleOrNull()
        .map(
          (row) => row == null
              ? null
              : UserProfile(
                  displayName: row.displayName,
                  email: row.email,
                  createdAt: fromSeconds(row.createdAt),
                ),
        );
  }

  @override
  Future<AuthStatus> currentStatus() async {
    if (await _user() == null) return AuthStatus.noAccount;
    final session = await _db.select(_db.authSession).getSingle();
    return session.isSignedIn ? AuthStatus.unlocked : AuthStatus.signedOut;
  }

  @override
  Future<Result<void>> register({
    required String name,
    required String email,
    required String password,
  }) {
    return guard(() async {
      final problem =
          AuthRules.validateName(name) ??
          AuthRules.validateEmail(email) ??
          AuthRules.validateNewPassword(password);
      if (problem != null) throw ValidationFailure(problem);
      if (await _user() != null) {
        throw const AuthFailure(
          AuthFailureReason.accountExists,
          'An account already exists on this device. Please sign in.',
        );
      }
      final hash = await _hasher.hash(password);
      final ts = nowSeconds();
      await _db.transaction(() async {
        await _db
            .into(_db.userAccount)
            .insert(
              UserAccountCompanion.insert(
                id: const Value(1),
                displayName: name.trim(),
                email: email.trim(),
                passwordHash: hash,
                passwordChangedAt: ts,
                createdAt: ts,
                updatedAt: ts,
              ),
            );
        await _setSession(signedIn: true);
      });
    });
  }

  @override
  Future<Result<void>> signIn({
    required String email,
    required String password,
  }) {
    return guard(() async {
      final user = await _requireUser();
      _checkLockout(user);
      final emailMatches =
          user.email.toLowerCase() == email.trim().toLowerCase();
      // Always run the hash so a wrong email takes as long as a wrong
      // password.
      final passwordMatches = await _hasher.verify(password, user.passwordHash);
      if (!emailMatches || !passwordMatches) {
        await _recordFailure(user);
        throw _invalid;
      }
      await _recordSuccess(user, password);
      await _setSession(signedIn: true);
    });
  }

  @override
  Future<Result<void>> verifyPassword(String password) {
    return guard(() async {
      final user = await _requireUser();
      _checkLockout(user);
      if (!await _hasher.verify(password, user.passwordHash)) {
        await _recordFailure(user);
        throw const AuthFailure(
          AuthFailureReason.invalidCredentials,
          'Incorrect password.',
        );
      }
      await _recordSuccess(user, password);
    });
  }

  @override
  Future<Result<void>> signOut() => guard(() => _setSession(signedIn: false));

  @override
  Future<Result<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    return guard(() async {
      final problem = AuthRules.validateNewPassword(newPassword);
      if (problem != null) throw ValidationFailure(problem, field: 'new');
      final user = await _requireUser();
      _checkLockout(user);
      if (!await _hasher.verify(currentPassword, user.passwordHash)) {
        await _recordFailure(user);
        throw const AuthFailure(
          AuthFailureReason.invalidCredentials,
          'The current password is incorrect.',
        );
      }
      final hash = await _hasher.hash(newPassword);
      final ts = nowSeconds();
      await _db
          .update(_db.userAccount)
          .write(
            UserAccountCompanion(
              passwordHash: Value(hash),
              passwordChangedAt: Value(ts),
              failedAttempts: const Value(0),
              lockoutUntil: const Value(null),
              updatedAt: Value(ts),
            ),
          );
    });
  }

  @override
  Future<Result<void>> updateProfile({
    required String name,
    required String email,
  }) {
    return guard(() async {
      final problem =
          AuthRules.validateName(name) ?? AuthRules.validateEmail(email);
      if (problem != null) throw ValidationFailure(problem);
      await _requireUser();
      await _db
          .update(_db.userAccount)
          .write(
            UserAccountCompanion(
              displayName: Value(name.trim()),
              email: Value(email.trim()),
              updatedAt: Value(nowSeconds()),
            ),
          );
    });
  }

  @override
  Future<bool> hasPin() async => (await _user())?.pinHash != null;

  @override
  Stream<bool> watchHasPin() {
    return _db
        .select(_db.userAccount)
        .watchSingleOrNull()
        .map((row) => row?.pinHash != null);
  }

  @override
  Future<Result<void>> setPin({
    required String currentPassword,
    required String pin,
  }) {
    return guard(() async {
      final problem = AuthRules.validatePin(pin);
      if (problem != null) throw ValidationFailure(problem, field: 'pin');
      final user = await _requireUser();
      _checkLockout(user);
      if (!await _hasher.verify(currentPassword, user.passwordHash)) {
        await _recordFailure(user);
        throw const AuthFailure(
          AuthFailureReason.invalidCredentials,
          'The current password is incorrect.',
        );
      }
      final hash = await _hasher.hash(pin);
      final ts = nowSeconds();
      await _db
          .update(_db.userAccount)
          .write(
            UserAccountCompanion(
              pinHash: Value(hash),
              failedAttempts: const Value(0),
              lockoutUntil: const Value(null),
              updatedAt: Value(ts),
            ),
          );
    });
  }

  @override
  Future<Result<void>> removePin() {
    return guard(() async {
      await _requireUser();
      await _db
          .update(_db.userAccount)
          .write(
            UserAccountCompanion(
              pinHash: const Value(null),
              updatedAt: Value(nowSeconds()),
            ),
          );
    });
  }

  @override
  Future<Result<void>> verifyPin(String pin) {
    return guard(() async {
      final user = await _requireUser();
      _checkLockout(user);
      final storedHash = user.pinHash;
      if (storedHash == null) {
        throw const AuthFailure(
          AuthFailureReason.invalidCredentials,
          'No PIN is set.',
        );
      }
      if (!await _hasher.verify(pin, storedHash)) {
        await _recordFailure(user);
        throw const AuthFailure(
          AuthFailureReason.invalidCredentials,
          'Incorrect PIN.',
        );
      }
      await _recordPinSuccess(user, pin, storedHash);
    });
  }

  Future<UserAccountRow> _requireUser() async {
    final user = await _user();
    if (user == null) {
      throw const AuthFailure(
        AuthFailureReason.noAccount,
        'No account exists on this device yet. Please register.',
      );
    }
    return user;
  }

  void _checkLockout(UserAccountRow user) {
    final until = user.lockoutUntil;
    if (until != null && until > nowSeconds()) {
      final seconds = until - nowSeconds();
      throw AuthFailure(
        AuthFailureReason.lockedOut,
        'Too many attempts. Try again in ${_wait(seconds)}.',
        lockedUntil: fromSeconds(until),
      );
    }
  }

  String _wait(int seconds) =>
      seconds >= 60 ? '${(seconds / 60).ceil()} min' : '$seconds s';

  Future<void> _recordFailure(UserAccountRow user) async {
    final attempts = user.failedAttempts + 1;
    final lockout = AuthRules.lockoutFor(attempts);
    await _db
        .update(_db.userAccount)
        .write(
          UserAccountCompanion(
            failedAttempts: Value(attempts),
            lockoutUntil: Value(
              lockout == Duration.zero
                  ? null
                  : nowSeconds() + lockout.inSeconds,
            ),
          ),
        );
  }

  Future<void> _recordSuccess(UserAccountRow user, String password) async {
    final rehash = _hasher.needsRehash(user.passwordHash)
        ? await _hasher.hash(password)
        : null;
    if (rehash == null && user.failedAttempts == 0) return;
    await _db
        .update(_db.userAccount)
        .write(
          UserAccountCompanion(
            failedAttempts: const Value(0),
            lockoutUntil: const Value(null),
            passwordHash: rehash == null ? const Value.absent() : Value(rehash),
          ),
        );
  }

  Future<void> _recordPinSuccess(
    UserAccountRow user,
    String pin,
    String storedHash,
  ) async {
    final rehash = _hasher.needsRehash(storedHash)
        ? await _hasher.hash(pin)
        : null;
    if (rehash == null &&
        user.failedAttempts == 0 &&
        user.lockoutUntil == null) {
      return;
    }
    await _db
        .update(_db.userAccount)
        .write(
          UserAccountCompanion(
            failedAttempts: const Value(0),
            lockoutUntil: const Value(null),
            pinHash: rehash == null ? const Value.absent() : Value(rehash),
          ),
        );
  }

  Future<void> _setSession({required bool signedIn}) async {
    await _db
        .update(_db.authSession)
        .write(
          AuthSessionCompanion(
            isSignedIn: Value(signedIn),
            signedInAt: Value(signedIn ? nowSeconds() : null),
          ),
        );
  }
}
