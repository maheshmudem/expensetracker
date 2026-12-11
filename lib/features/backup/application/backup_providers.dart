import 'dart:async';
import 'dart:io';

import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/backup/data/backup_service.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Backup, restore and export logic.
final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    opener: ref.watch(databaseOpenerProvider),
    hasher: ref.watch(passwordHasherProvider),
  ),
);

/// Folder for files that are about to be shared. Overridden in tests.
final exportDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) => () async {
    final dir = Directory(
      p.join((await getTemporaryDirectory()).path, 'export'),
    );
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  },
);

/// Use cases behind the Backup screen.
final backupControllerProvider = Provider<BackupController>(
  BackupController.new,
);

/// Orchestrates backup, restore, export and erase.
class BackupController {
  /// Creates the controller.
  BackupController(this._ref);

  final Ref _ref;

  BackupService get _service => _ref.read(backupServiceProvider);

  /// Writes every transaction to an unencrypted CSV file and returns it.
  /// The caller shares it and then calls [cleanExports].
  Future<Result<File>> exportCsv() {
    return guard(() async {
      final entries = await _ref
          .read(transactionRepositoryProvider)
          .watch(limit: 1 << 30)
          .first;
      final csv = _service.buildCsv(entries, _ref.read(moneyFormatterProvider));
      final dir = await _ref.read(exportDirectoryProvider)();
      final file = File(p.join(dir.path, 'expensetracker-transactions.csv'));
      try {
        await file.writeAsString(csv, flush: true);
      } on FileSystemException {
        throw const BackupFailure(
          BackupFailureReason.io,
          'The export file could not be written.',
        );
      }
      return file;
    });
  }

  /// Writes an encrypted backup protected by [passphrase] and returns it.
  Future<Result<File>> createBackup(String passphrase) async {
    final dir = await _ref.read(exportDirectoryProvider)();
    final result = await _service.createBackup(
      db: _ref.read(appDatabaseProvider),
      passphrase: passphrase,
      directory: dir,
    );
    if (result.isOk) {
      unawaited(
        _ref.read(reminderSchedulerProvider).reschedule().catchError((
          Object error,
        ) {
          AppLogger.error(
            'Post-backup reminder schedule failed: ${error.runtimeType}',
          );
        }),
      );
    }
    return result;
  }

  /// Replaces all data with [backup] and restarts the app's data layer.
  Future<Result<void>> restore(File backup, String passphrase) async {
    final live = _ref.read(databaseProvider).value;
    final result = await _service.restore(
      backup: backup,
      passphrase: passphrase,
      closeLive: () async => live?.close(),
    );
    // Reopen in every case: on failure the old file is back in place, but
    // the previous connection may already be closed.
    _ref.invalidate(databaseProvider);
    return result;
  }

  /// Permanently deletes all data and the encryption key, then starts over.
  Future<Result<void>> eraseEverything() async {
    final live = _ref.read(databaseProvider).value;
    final result = await guard(() async {
      await live?.close();
      await _ref.read(databaseOpenerProvider).erase();
    });
    _ref.invalidate(databaseProvider);
    return result;
  }

  /// Deletes shared files so plaintext exports do not linger on disk.
  Future<void> cleanExports() async {
    try {
      final dir = await _ref.read(exportDirectoryProvider)();
      for (final entity in dir.listSync()) {
        if (entity is File) entity.deleteSync();
      }
    } on FileSystemException {
      // Best effort; the OS clears the temp directory as well.
    }
  }
}
