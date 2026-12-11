import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/seed.dart';
import 'package:expensetracker/core/error/failure.dart';

part 'app_database.g.dart';

/// The app's single SQLite database.
///
/// Tables, indexes, triggers, the `account_movements` view and the aggregate
/// queries are defined in `schema.drift`. Only the data layer
/// (`lib/features/*/data`) may use this class; UI code goes through
/// repositories.
@DriftDatabase(include: {'schema.drift'})
class AppDatabase extends _$AppDatabase {
  /// Wraps an opened [QueryExecutor]. Use `DatabaseOpener` in the app and
  /// `NativeDatabase.memory()` in tests.
  AppDatabase(super.e);

  /// Bump on every schema change and add a step to [migration].
  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await seedDatabase(this, clock.now());
    },
    onUpgrade: (m, from, to) async {
      if (from > to) {
        throw const StorageFailure(
          StorageFailureReason.newerSchema,
          'This data was created by a newer version of the app. '
          'Please update the app.',
        );
      }
      // One `if (from < N)` block per version, in ascending order.
      if (from < 2) {
        // Recurring rules first: transactions.recurring_id references it.
        await m.createTable(recurringRules);
        await m.addColumn(transactions, transactions.recurringId);
        await m.createIndex(txRecurringOnce);
        for (final column in [
          appSettings.themeMode,
          appSettings.hideAmounts,
          appSettings.appLockEnabled,
          appSettings.budgetAlertsEnabled,
          appSettings.backupReminderDays,
          appSettings.quickBallEnabled,
          appSettings.quickBallSide,
          appSettings.quickBallYPermille,
        ]) {
          await m.addColumn(appSettings, column);
        }
        await m.addColumn(userAccount, userAccount.pinHash);
        await m.createTable(goals);
        await m.createTable(goalContributions);
        await m.createIndex(goalContributionsByGoal);
        await m.createTable(tags);
        await m.createTable(transactionTags);
        await m.createIndex(transactionTagsByTag);
        await m.createTable(attachments);
        await m.createIndex(attachmentsByTransaction);
        await m.createTable(templates);
        // Users who had the biometric lock keep being locked on resume.
        await customStatement(
          'UPDATE app_settings SET app_lock_enabled = biometric_enabled',
        );
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

/// Current time as unix seconds (UTC), from the injectable [clock].
int nowSeconds() => clock.now().toUtc().millisecondsSinceEpoch ~/ 1000;

/// Converts stored unix seconds to a local [DateTime].
DateTime fromSeconds(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true).toLocal();
