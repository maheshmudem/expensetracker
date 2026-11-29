import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Debug-only logger.
///
/// Rules: never pass keys, passwords, hashes, emails, amounts, merchants,
/// notes or SQL arguments. Log error *types* and codes, not their text.
/// In release builds every call is a no-op.
abstract final class AppLogger {
  /// Logs a diagnostic message.
  static void info(String message) {
    if (kReleaseMode) return;
    developer.log(message, name: 'expensetracker');
  }

  /// Logs an error with an optional [stackTrace].
  static void error(String message, [StackTrace? stackTrace]) {
    if (kReleaseMode) return;
    developer.log(
      message,
      name: 'expensetracker',
      level: 1000,
      stackTrace: stackTrace,
    );
  }
}
