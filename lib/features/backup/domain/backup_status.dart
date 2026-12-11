/// Timestamps describing when this device last backed up its database.
class BackupStatus {
  /// Creates a backup status snapshot.
  const BackupStatus({required this.installedAt, this.lastBackupAt});

  /// When the last encrypted backup completed, or `null` if never backed up.
  final DateTime? lastBackupAt;

  /// When the database was first created on this device.
  final DateTime installedAt;

  @override
  bool operator ==(Object other) =>
      other is BackupStatus &&
      other.lastBackupAt == lastBackupAt &&
      other.installedAt == installedAt;

  @override
  int get hashCode => Object.hash(lastBackupAt, installedAt);
}

/// Pure rules for deciding whether a backup reminder is due.
abstract final class BackupReminderRule {
  /// Whole calendar days elapsed since [lastBackupAt] (or [installedAt] when
  /// no backup has ever been made), clamped to zero or more.
  static int daysSince({
    DateTime? lastBackupAt,
    required DateTime installedAt,
    required DateTime now,
  }) {
    final reference = lastBackupAt ?? installedAt;
    final refDay = DateTime.utc(reference.year, reference.month, reference.day);
    final nowDay = DateTime.utc(now.year, now.month, now.day);
    final diff = nowDay.difference(refDay).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// Whether a backup reminder should be shown at [now].
  ///
  /// A [reminderDays] of `0` (or negative) turns the reminder off.
  static bool isDue({
    DateTime? lastBackupAt,
    required DateTime installedAt,
    required int reminderDays,
    required DateTime now,
  }) {
    if (reminderDays <= 0) return false;
    return daysSince(
          lastBackupAt: lastBackupAt,
          installedAt: installedAt,
          now: now,
        ) >=
        reminderDays;
  }
}

/// Reads [BackupStatus] from the local database.
abstract interface class BackupStatusRepository {
  /// Live backup status, re-emitted whenever `app_meta` changes.
  Stream<BackupStatus> watch();

  /// One-shot read of the current backup status.
  Future<BackupStatus> get();
}
