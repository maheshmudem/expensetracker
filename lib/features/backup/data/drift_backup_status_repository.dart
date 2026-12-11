import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/features/backup/domain/backup_status.dart';

/// [BackupStatusRepository] on the single-row `app_meta` table.
class DriftBackupStatusRepository implements BackupStatusRepository {
  /// Creates the repository.
  DriftBackupStatusRepository(this._db);

  final AppDatabase _db;

  BackupStatus _map(AppMetaRow row) => BackupStatus(
    lastBackupAt: row.lastBackupAt == null
        ? null
        : fromSeconds(row.lastBackupAt!),
    installedAt: fromSeconds(row.createdAt),
  );

  @override
  Stream<BackupStatus> watch() =>
      _db.select(_db.appMeta).watchSingle().map(_map);

  @override
  Future<BackupStatus> get() async =>
      _map(await _db.select(_db.appMeta).getSingle());
}
