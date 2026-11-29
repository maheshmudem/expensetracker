/// A handled, expected error. Never contains user data (amounts, names,
/// passwords), so it is always safe to log or show.
sealed class Failure implements Exception {
  const Failure(this.message);

  /// Text that can be shown to the user.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// User input was rejected.
class ValidationFailure extends Failure {
  /// Creates a validation failure for an optional [field].
  const ValidationFailure(super.message, {this.field});

  /// Name of the offending form field, if any.
  final String? field;
}

/// The change collides with existing data (duplicate name, item in use).
class ConflictFailure extends Failure {
  /// Creates a conflict failure.
  const ConflictFailure(super.message);
}

/// The requested record does not exist any more.
class NotFoundFailure extends Failure {
  /// Creates a not-found failure.
  const NotFoundFailure(super.message);
}

/// Why sign-in or unlock was refused.
enum AuthFailureReason {
  /// Email or password did not match.
  invalidCredentials,

  /// Too many failed attempts; see [AuthFailure.lockedUntil].
  lockedOut,

  /// An account already exists on this device.
  accountExists,

  /// No account exists on this device.
  noAccount,

  /// Biometric hardware is missing, not enrolled or the prompt failed.
  biometricUnavailable,
}

/// Sign-in, registration or unlock failed.
class AuthFailure extends Failure {
  /// Creates an auth failure.
  const AuthFailure(this.reason, super.message, {this.lockedUntil});

  /// Machine readable cause.
  final AuthFailureReason reason;

  /// When the lockout ends, for [AuthFailureReason.lockedOut].
  final DateTime? lockedUntil;
}

/// Why the encrypted database could not be opened.
enum StorageFailureReason {
  /// The database file exists but its key is gone from secure storage.
  keyMissing,

  /// The database could not be opened or decrypted.
  openFailed,

  /// The encrypted SQLite build is not linked into the app.
  cipherUnavailable,

  /// The file was written by a newer version of the app.
  newerSchema,
}

/// The local database is unavailable.
class StorageFailure extends Failure {
  /// Creates a storage failure.
  const StorageFailure(this.reason, super.message);

  /// Machine readable cause.
  final StorageFailureReason reason;
}

/// Why a backup or restore failed.
enum BackupFailureReason {
  /// The passphrase does not decrypt the backup.
  wrongPassphrase,

  /// The backup comes from a newer version of the app.
  newerSchema,

  /// The file is not a valid backup.
  corruptFile,

  /// Reading or writing the file failed.
  io,
}

/// Backup, restore or export failed.
class BackupFailure extends Failure {
  /// Creates a backup failure.
  const BackupFailure(this.reason, super.message);

  /// Machine readable cause.
  final BackupFailureReason reason;
}

/// Anything not anticipated. The original error is deliberately dropped so
/// that user data embedded in exception text cannot leak into logs or UI.
class UnexpectedFailure extends Failure {
  /// Creates an unexpected failure.
  const UnexpectedFailure([
    super.message = 'Something went wrong. Please try again.',
  ]);
}
