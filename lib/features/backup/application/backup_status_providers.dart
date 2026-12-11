import 'package:clock/clock.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/backup/data/drift_backup_status_repository.dart';
import 'package:expensetracker/features/backup/domain/backup_status.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Backup metadata storage.
final backupStatusRepositoryProvider = Provider<BackupStatusRepository>(
  (ref) => DriftBackupStatusRepository(ref.watch(appDatabaseProvider)),
);

/// Live backup timestamps from `app_meta`.
final backupStatusProvider = StreamProvider<BackupStatus>(
  (ref) => ref.watch(backupStatusRepositoryProvider).watch(),
);

/// Whether the user is due to create an encrypted backup.
final backupReminderDueProvider = Provider<bool>((ref) {
  // Re-evaluate whenever the calendar date rolls over.
  ref.watch(todayProvider);
  final status = ref.watch(backupStatusProvider).value;
  if (status == null) return false;
  final reminderDays = ref.watch(
    settingsProvider.select(
      (value) => (value.value ?? AppSettings.defaults).backupReminderDays,
    ),
  );
  return BackupReminderRule.isDue(
    lastBackupAt: status.lastBackupAt,
    installedAt: status.installedAt,
    reminderDays: reminderDays,
    now: clock.now(),
  );
});
