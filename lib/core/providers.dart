import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/database/database_opener.dart';
import 'package:expensetracker/core/security/biometric_auth.dart';
import 'package:expensetracker/core/security/db_key_store.dart';
import 'package:expensetracker/core/security/device_integrity.dart';
import 'package:expensetracker/core/security/password_hasher.dart';
import 'package:expensetracker/core/security/secure_store.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Platform keystore. Overridden with an in-memory fake in tests.
final secureStoreProvider = Provider<SecureStore>(
  (ref) => const PlatformSecureStore(),
);

/// Password hashing parameters. Overridden with cheap ones in tests.
final passwordHasherProvider = Provider<PasswordHasher>(
  (ref) => const PasswordHasher(),
);

/// Biometric prompt. Overridden with a fake in tests.
final biometricAuthProvider = Provider<BiometricAuth>(
  (ref) => LocalBiometricAuth(),
);

/// Root / jailbreak heuristics. Overridden with a fake in tests.
final deviceIntegrityProvider = Provider<DeviceIntegrity>(
  (ref) => const PlatformDeviceIntegrity(),
);

/// Whether the device looks rooted or jailbroken (checked once per launch).
final deviceCompromisedProvider = FutureProvider<bool>(
  (ref) => ref.watch(deviceIntegrityProvider).isCompromised(),
);

/// Opens, erases and locates the encrypted database file.
final databaseOpenerProvider = Provider<DatabaseOpener>(
  (ref) => DatabaseOpener(
    keyStore: DbKeyStore(ref.watch(secureStoreProvider)),
    directory: getApplicationSupportDirectory,
  ),
);

/// The opened database. Loading while the file is decrypted and migrated;
/// an error (a `StorageFailure`) when it cannot be opened.
///
/// Invalidate after a restore or erase to reopen it; every provider that
/// reads data rebuilds automatically.
final databaseProvider = FutureProvider<AppDatabase>((ref) async {
  final db = await ref.watch(databaseOpenerProvider).open();
  ref.onDispose(db.close);
  return db;
});

/// Synchronous access to the database for repositories.
///
/// Only read after startup has finished; the router guarantees that no
/// data screen is shown before.
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => ref.watch(databaseProvider).requireValue,
);

/// Today's calendar date, `YYYY-MM-DD`.
///
/// Refreshed when the app returns to the foreground so that "today" and
/// "this month" roll over without a restart.
final todayProvider = NotifierProvider<TodayNotifier, String>(
  TodayNotifier.new,
);

/// Holds the current calendar date.
class TodayNotifier extends Notifier<String> {
  @override
  String build() => LocalDate.of(clock.now());

  /// Re-reads the clock; listeners rebuild only if the date changed.
  void refresh() => state = LocalDate.of(clock.now());
}

/// The month containing [todayProvider].
final currentMonthProvider = Provider<YearMonth>(
  (ref) => YearMonth.parse(ref.watch(todayProvider)),
);
