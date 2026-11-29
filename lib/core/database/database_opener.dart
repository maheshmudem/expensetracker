import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:expensetracker/core/security/db_key_store.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw;

/// Marker thrown from the open callback when the cipher is not linked.
const String _cipherMissing = 'cipher_unavailable';

/// Opens the encrypted database file and manages its life cycle.
class DatabaseOpener {
  /// Creates an opener that stores the database inside [directory].
  DatabaseOpener({required this.keyStore, required this.directory});

  /// File name of the live database.
  static const String fileName = 'expensetracker.sqlite';

  /// Source of the encryption key.
  final DbKeyStore keyStore;

  /// Resolves the folder that holds the database (app support directory).
  final Future<Directory> Function() directory;

  /// Path of the live database file.
  Future<File> databaseFile() async {
    final dir = await directory();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return File(p.join(dir.path, fileName));
  }

  /// Opens the database, creating key and file on first launch.
  ///
  /// | key | file | result                                             |
  /// |-----|------|----------------------------------------------------|
  /// | yes | yes  | open                                               |
  /// | no  | no   | first launch: new key, new database                |
  /// | yes | no   | stale key (reinstall): new key, new database       |
  /// | no  | yes  | [StorageFailureReason.keyMissing]; nothing deleted |
  Future<AppDatabase> open() async {
    final file = await databaseFile();
    final exists = file.existsSync();
    var key = await keyStore.read();

    if (key == null && exists) {
      throw const StorageFailure(
        StorageFailureReason.keyMissing,
        'Your data is on this device but its encryption key is missing. '
        'Restore a backup or erase the data to continue.',
      );
    }
    if (key == null || !exists) key = await keyStore.create();

    final db = AppDatabase(encryptedExecutor(file, key));
    try {
      // Forces the file to open, decrypt and migrate now, not on first use.
      await db.customSelect('SELECT 1').get();
      return db;
    } on Object catch (error) {
      await db.close();
      if (error is StorageFailure) rethrow;
      AppLogger.error('Database open failed: ${error.runtimeType}');
      if (error.toString().contains(_cipherMissing)) {
        throw const StorageFailure(
          StorageFailureReason.cipherUnavailable,
          'Secure storage is not available in this build of the app.',
        );
      }
      throw const StorageFailure(
        StorageFailureReason.openFailed,
        'Your data could not be opened. Restore a backup or erase the data '
        'to continue.',
      );
    }
  }

  /// Deletes the database, its journal files and the key. Irreversible.
  Future<void> erase() async {
    final file = await databaseFile();
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final target = File('${file.path}$suffix');
      if (target.existsSync()) target.deleteSync();
    }
    await keyStore.delete();
  }
}

/// A background-isolate executor for the encrypted database at [file].
QueryExecutor encryptedExecutor(File file, String hexKey) {
  return NativeDatabase.createInBackground(
    file,
    setup: (db) => applyKey(db, hexKey),
  );
}

/// Applies [hexKey] to a freshly opened connection and verifies it.
///
/// Throws if the encrypted SQLite build is missing: storing financial data
/// in plaintext by accident must be impossible, also in release builds.
void applyKey(raw.Database db, String hexKey, {bool wal = true}) {
  if (db.select('PRAGMA cipher;').isEmpty) {
    throw StateError(_cipherMissing);
  }
  db
    ..execute("PRAGMA key = 'raw:$hexKey';")
    // `PRAGMA key` always succeeds; only a read proves the key is right.
    ..select('SELECT count(*) FROM sqlite_master;')
    ..execute('PRAGMA foreign_keys = ON;');
  if (wal) db.execute('PRAGMA journal_mode = WAL;');
}
