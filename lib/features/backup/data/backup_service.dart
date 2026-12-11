import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/database/database_opener.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/security/db_key_store.dart';
import 'package:expensetracker/core/security/password_hasher.dart';
import 'package:expensetracker/features/backup/domain/backup_rules.dart';
import 'package:expensetracker/features/backup/domain/csv_encoder.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw;

/// Creates and restores encrypted backups and plain CSV exports.
///
/// Backup file layout (`.etbak`):
///
/// ```text
/// "ETBK1"                      5 bytes, magic and format version
/// header length                4 bytes, big endian
/// header                       UTF-8 JSON, not secret (see [_header])
/// payload                      a complete encrypted SQLite database
/// ```
///
/// The payload is a copy of the live database re-encrypted with a key
/// derived (Argon2id) from a passphrase the user chooses. The device key
/// never leaves the device, and a backup can be restored on another phone.
class BackupService {
  /// Creates the service.
  BackupService({required this.opener, required this.hasher});

  static const List<int> _magic = [0x45, 0x54, 0x42, 0x4B, 0x31]; // ETBK1
  static const int _formatVersion = 1;

  /// Locates the live database and its key.
  final DatabaseOpener opener;

  /// Derives the backup key from the passphrase.
  final PasswordHasher hasher;

  /// Builds a CSV of [entries]. The result is NOT encrypted.
  String buildCsv(List<TransactionEntry> entries, MoneyFormatter money) {
    final date = DateFormat('yyyy-MM-dd');
    final time = DateFormat('HH:mm');
    return CsvEncoder.encode([
      const [
        'Date',
        'Time',
        'Type',
        'Amount',
        'Currency',
        'Category',
        'Account',
        'To account',
        'Merchant',
        'Note',
        'Tags',
      ],
      for (final e in entries)
        [
          date.format(e.occurredAt),
          time.format(e.occurredAt),
          e.type.label,
          money.formatPlain(
            e.type == TransactionType.expense ? -e.amountMinor : e.amountMinor,
          ),
          money.currency.code,
          e.categoryName ?? '',
          e.accountName,
          e.transferAccountName ?? '',
          e.merchant ?? '',
          e.note ?? '',
          e.tags.map((t) => t.name).join(', '),
        ],
    ]);
  }

  /// Writes an encrypted backup of [db] into [directory].
  Future<Result<File>> createBackup({
    required AppDatabase db,
    required String passphrase,
    required Directory directory,
  }) {
    return guard(() async {
      final problem = BackupRules.validatePassphrase(passphrase);
      if (problem != null) throw ValidationFailure(problem);
      final deviceKey = await opener.keyStore.read();
      if (deviceKey == null) {
        throw const BackupFailure(
          BackupFailureReason.io,
          'The encryption key is not available.',
        );
      }

      final stamp = DateFormat('yyyyMMdd-HHmmss').format(clock.now());
      final temp = File(p.join(directory.path, 'backup-$stamp.tmp'));
      final target = File(
        p.join(
          directory.path,
          'expensetracker-$stamp.${BackupRules.fileExtension}',
        ),
      );
      try {
        if (temp.existsSync()) temp.deleteSync();
        // A consistent snapshot, still encrypted with the device key.
        await db.customStatement('VACUUM INTO ?', [temp.path]);

        final salt = PasswordHasher.randomBytes(16);
        final backupKey = await hasher.deriveHexKey(passphrase, salt);
        await _rekeyInIsolate(temp.path, deviceKey, backupKey);

        final header = utf8.encode(jsonEncode(_header(db.schemaVersion, salt)));
        final sink = target.openWrite()
          ..add(_magic)
          ..add(_uint32(header.length))
          ..add(header);
        await sink.addStream(temp.openRead());
        await sink.close();

        await (db.update(
          db.appMeta,
        )).write(AppMetaCompanion(lastBackupAt: Value(nowSeconds())));
        return target;
      } on FileSystemException {
        throw const BackupFailure(
          BackupFailureReason.io,
          'The backup file could not be written.',
        );
      } finally {
        if (temp.existsSync()) temp.deleteSync();
      }
    });
  }

  /// Replaces all data on this device with the contents of [backup].
  ///
  /// [closeLive] must close the currently open database, if any. On any
  /// failure the existing data is left exactly as it was. After success the
  /// caller must reopen the database (invalidate `databaseProvider`).
  Future<Result<void>> restore({
    required File backup,
    required String passphrase,
    required Future<void> Function() closeLive,
  }) {
    return guard(() async {
      final live = await opener.databaseFile();
      final temp = File('${live.path}.restore');
      final previous = File('${live.path}.bak');
      try {
        final bytes = await backup.readAsBytes();
        final (header, payloadOffset) = _parseHeader(bytes);

        if ((header['schemaVersion'] as int) > _currentSchemaVersion) {
          throw const BackupFailure(
            BackupFailureReason.newerSchema,
            'This backup was made with a newer version of the app. '
            'Update the app and try again.',
          );
        }

        final kdf = header['kdf'] as Map<String, dynamic>;
        final backupKey = await hasher.deriveHexKey(
          passphrase,
          base64.decode(kdf['salt'] as String),
          memoryKb: kdf['m'] as int,
          iterations: kdf['t'] as int,
          parallelism: kdf['p'] as int,
        );

        await temp.writeAsBytes(
          Uint8List.sublistView(bytes, payloadOffset),
          flush: true,
        );

        // Reuse the device key if there is one. Otherwise this is the
        // "key lost" recovery path: make a new key, but store it only after
        // the backup has been verified, so a failed restore changes nothing.
        final storedKey = await opener.keyStore.read();
        final deviceKey =
            storedKey ?? DbKeyStore.generateHexKey(Random.secure());
        final outcome = await _verifyInIsolate(temp.path, backupKey, deviceKey);
        switch (outcome) {
          case _RestoreCheck.wrongKey:
            throw const BackupFailure(
              BackupFailureReason.wrongPassphrase,
              'The passphrase is not correct for this backup.',
            );
          case _RestoreCheck.corrupt:
            throw const BackupFailure(
              BackupFailureReason.corruptFile,
              'This backup file is damaged and cannot be restored.',
            );
          case _RestoreCheck.ok:
        }

        // Point of no return for the old data: swap files.
        await closeLive();
        if (storedKey == null) await opener.keyStore.save(deviceKey);
        _deleteSidecars(live);
        if (previous.existsSync()) previous.deleteSync();
        if (live.existsSync()) live.renameSync(previous.path);
        temp.renameSync(live.path);

        try {
          // Opens, migrates if the backup is older, and marks the restore.
          final db = await opener.open();
          await (db.update(
            db.appMeta,
          )).write(AppMetaCompanion(lastRestoreAt: Value(nowSeconds())));
          await db.close();
          if (previous.existsSync()) previous.deleteSync();
        } on Object {
          // Roll back to the data that was there before.
          _deleteSidecars(live);
          if (live.existsSync()) live.deleteSync();
          if (previous.existsSync()) previous.renameSync(live.path);
          if (storedKey == null) await opener.keyStore.delete();
          rethrow;
        }
      } on FileSystemException catch (error) {
        AppLogger.error('Restore I/O error: ${error.runtimeType}');
        throw const BackupFailure(
          BackupFailureReason.io,
          'The backup file could not be read.',
        );
      } finally {
        if (temp.existsSync()) temp.deleteSync();
      }
    });
  }

  /// Schema version this build understands.
  static int get _currentSchemaVersion => _schemaVersion;

  Map<String, Object> _header(int schemaVersion, Uint8List salt) => {
    'format': _formatVersion,
    'schemaVersion': schemaVersion,
    'createdAt': clock.now().toUtc().toIso8601String(),
    'kdf': {
      'name': 'argon2id',
      'm': hasher.memoryKb,
      't': hasher.iterations,
      'p': hasher.parallelism,
      'salt': base64.encode(salt),
    },
  };

  (Map<String, dynamic>, int) _parseHeader(Uint8List bytes) {
    const corrupt = BackupFailure(
      BackupFailureReason.corruptFile,
      'This is not an ExpenseTracker backup file.',
    );
    if (bytes.length < _magic.length + 4) throw corrupt;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) throw corrupt;
    }
    final length = ByteData.sublistView(
      bytes,
      _magic.length,
      _magic.length + 4,
    ).getUint32(0);
    final start = _magic.length + 4;
    if (length <= 0 || length > 4096 || start + length >= bytes.length) {
      throw corrupt;
    }
    try {
      final header =
          jsonDecode(utf8.decode(bytes.sublist(start, start + length)))
              as Map<String, dynamic>;
      final kdf = header['kdf'];
      if (header['format'] != _formatVersion ||
          header['schemaVersion'] is! int ||
          kdf is! Map<String, dynamic> ||
          kdf['m'] is! int ||
          kdf['t'] is! int ||
          kdf['p'] is! int ||
          kdf['salt'] is! String) {
        throw corrupt;
      }
      // Bound the work a hostile file can demand from the key derivation.
      if ((kdf['m'] as int) > 262144 || (kdf['t'] as int) > 10) throw corrupt;
      return (header, start + length);
    } on FormatException {
      throw corrupt;
    }
  }

  void _deleteSidecars(File live) {
    for (final suffix in const ['-wal', '-shm', '-journal']) {
      final file = File('${live.path}$suffix');
      if (file.existsSync()) file.deleteSync();
    }
  }

  static Uint8List _uint32(int value) =>
      (ByteData(4)..setUint32(0, value)).buffer.asUint8List();
}

/// Kept in sync with `AppDatabase.schemaVersion`; asserted by a test.
const int _schemaVersion = 2;

/// Schema version the backup code accepts, exposed for the sync test.
int get backupSchemaVersion => _schemaVersion;

enum _RestoreCheck { ok, wrongKey, corrupt }

// The isolate helpers are top-level functions on purpose: a closure created
// inside a method would capture the open database and could not be sent.
Future<void> _rekeyInIsolate(String path, String fromKey, String toKey) =>
    Isolate.run(() => _rekey(path, fromKey, toKey));

Future<_RestoreCheck> _verifyInIsolate(
  String path,
  String backupKey,
  String deviceKey,
) => Isolate.run(() => _verifyAndRekey(path, backupKey, deviceKey));

void _rekey(String path, String fromKey, String toKey) {
  final db = raw.sqlite3.open(path);
  try {
    applyKey(db, fromKey, wal: false);
    db
      ..execute('PRAGMA journal_mode = DELETE;')
      ..execute("PRAGMA rekey = 'raw:$toKey';");
  } finally {
    db.close();
  }
}

_RestoreCheck _verifyAndRekey(String path, String backupKey, String deviceKey) {
  final db = raw.sqlite3.open(path);
  try {
    try {
      applyKey(db, backupKey, wal: false);
    } on raw.SqliteException {
      return _RestoreCheck.wrongKey;
    }
    try {
      final check = db.select('PRAGMA integrity_check;');
      if (check.length != 1 || check.first.values.first != 'ok') {
        return _RestoreCheck.corrupt;
      }
      // Must look like our database before it replaces the live one.
      db.select('SELECT id FROM app_meta LIMIT 1;');
      db
        ..execute('PRAGMA journal_mode = DELETE;')
        ..execute("PRAGMA rekey = 'raw:$deviceKey';");
    } on raw.SqliteException {
      return _RestoreCheck.corrupt;
    }
    return _RestoreCheck.ok;
  } finally {
    db.close();
  }
}
