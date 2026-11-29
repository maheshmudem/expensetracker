import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';

/// The person using this device.
class UserProfile {
  /// Creates a profile.
  const UserProfile({
    required this.displayName,
    required this.email,
    required this.createdAt,
  });

  /// Name shown in the app.
  final String displayName;

  /// Email used to sign in. Never leaves the device.
  final String email;

  /// When the account was created.
  final DateTime createdAt;

  /// Up to two initials for the avatar.
  String get initials {
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

/// Where the user stands with respect to sign-in.
enum AuthStatus {
  /// Nobody has registered on this device yet.
  noAccount,

  /// An account exists but nobody is signed in.
  signedOut,

  /// Signed in, but the biometric lock is engaged.
  locked,

  /// Signed in and using the app.
  unlocked,
}

/// Input rules shared by the forms and the repository.
abstract final class AuthRules {
  /// Minimum password length.
  static const int minPasswordLength = 8;

  /// Maximum password length.
  static const int maxPasswordLength = 128;

  /// Failed attempts allowed before the first lockout.
  static const int maxAttempts = 5;

  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  /// Error text for [name], or `null` when valid.
  static String? validateName(String? name) {
    final value = name?.trim() ?? '';
    if (value.isEmpty) return 'Name is required';
    if (value.length > 60) return 'Name is too long';
    return null;
  }

  /// Error text for [email], or `null` when valid.
  static String? validateEmail(String? email) {
    final value = email?.trim() ?? '';
    if (value.isEmpty) return 'Email is required';
    if (value.length > 254 || !_email.hasMatch(value)) {
      return 'Enter a valid email';
    }
    return null;
  }

  /// Error text for a new [password], or `null` when valid.
  ///
  /// Length only: composition rules make passwords worse, not better.
  static String? validateNewPassword(String? password) {
    final value = password ?? '';
    if (value.isEmpty) return 'Password is required';
    if (value.length < minPasswordLength) {
      return 'Use at least $minPasswordLength characters';
    }
    if (value.length > maxPasswordLength) return 'Password is too long';
    return null;
  }

  /// How long sign-in is blocked after [failedAttempts] wrong passwords.
  ///
  /// Nothing for the first 4; then 30 s, doubling each time, capped at 15 min.
  static Duration lockoutFor(int failedAttempts) {
    if (failedAttempts < maxAttempts) return Duration.zero;
    final exponent = (failedAttempts - maxAttempts).clamp(0, 5);
    final seconds = 30 * (1 << exponent);
    return Duration(seconds: seconds > 900 ? 900 : seconds);
  }
}

/// The local account: registration, password checks and the session.
abstract interface class AuthRepository {
  /// The registered user, or `null` when nobody has registered.
  Stream<UserProfile?> watchUser();

  /// Signed-out, signed-in or no account. Never returns [AuthStatus.locked].
  Future<AuthStatus> currentStatus();

  /// Creates the single account of this device and signs in.
  Future<Result<void>> register({
    required String name,
    required String email,
    required String password,
  });

  /// Checks credentials and signs in. Counts failures and enforces lockout
  /// ([AuthFailure] with [AuthFailureReason.lockedOut]).
  Future<Result<void>> signIn({
    required String email,
    required String password,
  });

  /// Checks only the password (unlock, sensitive actions). Same lockout.
  Future<Result<void>> verifyPassword(String password);

  /// Ends the session. Data stays on the device.
  Future<Result<void>> signOut();

  /// Replaces the password after verifying [currentPassword].
  Future<Result<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  /// Changes name and email.
  Future<Result<void>> updateProfile({
    required String name,
    required String email,
  });
}
