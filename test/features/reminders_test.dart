import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/platform/notification_gateway.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/backup/application/backup_status_providers.dart';
import 'package:expensetracker/features/backup/data/drift_backup_status_repository.dart';
import 'package:expensetracker/features/backup/domain/backup_status.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/recurring/data/drift_recurring_repository.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/reminders/domain/budget_alerts.dart';
import 'package:expensetracker/features/reminders/domain/reminder_planner.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

Category _cat(String id, String name) => Category(
  id: id,
  kind: CategoryKind.expense,
  name: name,
  iconKey: 'restaurant',
  colorArgb: 0xFFEF6C00,
  isSystem: false,
  isArchived: false,
);

CategoryBudgetStatus _budget(Category c, int spent, int? limit) =>
    CategoryBudgetStatus(category: c, spentMinor: spent, limitMinor: limit);

void main() {
  group('BackupReminderRule', () {
    test('daysSince and isDue respect installedAt, lastBackupAt and 0=off', () {
      final installed = DateTime(2026, 6, 1, 18);
      final now = DateTime(2026, 7, 1, 10);

      expect(
        BackupReminderRule.daysSince(installedAt: installed, now: now),
        30,
      );
      expect(
        BackupReminderRule.isDue(
          installedAt: installed,
          reminderDays: 30,
          now: now,
        ),
        isTrue,
      );
      expect(
        BackupReminderRule.isDue(
          installedAt: installed,
          reminderDays: 31,
          now: now,
        ),
        isFalse,
      );
      expect(
        BackupReminderRule.isDue(
          installedAt: installed,
          reminderDays: 0,
          now: now,
        ),
        isFalse,
        reason: '0 turns reminder off',
      );

      // A recent backup resets the counter.
      final backedUp = DateTime(2026, 6, 20, 12);
      expect(
        BackupReminderRule.daysSince(
          lastBackupAt: backedUp,
          installedAt: installed,
          now: now,
        ),
        11,
      );
      expect(
        BackupReminderRule.isDue(
          lastBackupAt: backedUp,
          installedAt: installed,
          reminderDays: 30,
          now: now,
        ),
        isFalse,
      );

      // Clock skew before install clamps to 0.
      expect(
        BackupReminderRule.daysSince(
          installedAt: DateTime(2026, 8, 1),
          now: now,
        ),
        0,
      );
    });
  });

  group('ReminderPlanner', () {
    RecurringRule rule({
      String id = 'r1',
      TransactionType type = TransactionType.expense,
      String merchant = 'Netflix',
      String nextDate = '2026-07-28',
      Frequency frequency = Frequency.monthly,
      int? remindDaysBefore = 1,
      bool isPaused = false,
      String? endDate,
    }) {
      return RecurringRule(
        id: id,
        type: type,
        amountMinor: 1599,
        accountId: 'acc_cash',
        accountName: 'Cash',
        transferAccountId: type == TransactionType.transfer
            ? 'acc_savings'
            : null,
        transferAccountName: type == TransactionType.transfer
            ? 'Savings'
            : null,
        categoryId: type == TransactionType.transfer ? null : 'cat_bills',
        categoryName: type == TransactionType.transfer ? null : 'Bills',
        merchant: merchant,
        frequency: frequency,
        interval: 1,
        anchorDay: 28,
        startDate: nextDate,
        nextDate: nextDate,
        endDate: endDate,
        remindDaysBefore: remindDaysBefore,
        isPaused: isPaused,
      );
    }

    test('stableId is deterministic, 31-bit positive, and distinct', () {
      final a = ReminderPlanner.stableId('recurring:r1:2026-07-28');
      final b = ReminderPlanner.stableId('recurring:r1:2026-07-28');
      final c = ReminderPlanner.stableId('recurring:r1:2026-08-28');
      expect(a, b);
      expect(a, isNot(c));
      expect(a, greaterThanOrEqualTo(1));
      expect(a, lessThanOrEqualTo(0x7FFFFFFF));
    });

    test(
      'plans bill/income/transfer reminders without amounts and respects horizon',
      () {
        final now = DateTime(2026, 7, 26, 8, 0);
        final planned = ReminderPlanner.plan(
          now: now,
          rules: [
            // Due Jul 26, remind 0 days before -> today 09:00 (> 08:00).
            rule(
              id: 'today',
              merchant: 'Water',
              nextDate: '2026-07-26',
              remindDaysBefore: 0,
            ),
            // Due Jul 28, remind 1 day before -> Jul 27 09:00.
            rule(
              id: 'tomorrow',
              merchant: 'Netflix',
              nextDate: '2026-07-28',
              remindDaysBefore: 1,
            ),
            // Income due Jul 30, remind 3 days before -> Jul 27 09:00.
            rule(
              id: 'inc',
              type: TransactionType.income,
              merchant: 'Salary',
              nextDate: '2026-07-30',
              remindDaysBefore: 3,
            ),
            // Transfer due Aug 1, remind 2 days before -> Jul 30 09:00.
            rule(
              id: 'tr',
              type: TransactionType.transfer,
              merchant: '',
              nextDate: '2026-08-01',
              remindDaysBefore: 2,
            ),
            // Paused rule -> skipped.
            rule(id: 'paused', nextDate: '2026-07-27', isPaused: true),
            // No reminder configured -> skipped.
            rule(id: 'none', nextDate: '2026-07-27', remindDaysBefore: null),
            // Beyond 10-day horizon -> skipped.
            rule(id: 'far', nextDate: '2026-09-10', remindDaysBefore: 1),
          ],
          backup: null,
          backupReminderDays: 0,
          enabled: true,
          horizonDays: 10,
        );

        expect(planned, hasLength(4));
        expect(planned[0].at, DateTime(2026, 7, 26, 9));
        expect(planned[0].title, 'Upcoming bill');
        expect(planned[0].body, 'Water is due today');

        final bodies = planned.map((p) => p.body).toList();
        expect(bodies, contains('Netflix is due tomorrow'));
        expect(bodies, contains('Salary is due in 3 days'));
        expect(bodies, contains('Cash → Savings is due in 2 days'));

        final titles = planned.map((p) => p.title).toList();
        expect(
          titles,
          containsAll([
            'Upcoming bill',
            'Upcoming income',
            'Upcoming transfer',
          ]),
        );

        // No reminder ever contains monetary amounts.
        for (final p in planned) {
          expect(p.title, isNot(contains('15.99')));
          expect(p.body, isNot(contains('15.99')));
          expect(p.body, isNot(contains(r'$')));
        }
      },
    );

    test(
      'disabled flag returns empty; backup reminder handles before/after 10:00',
      () {
        final overdue = BackupStatus(installedAt: DateTime(2026, 6, 1, 12));

        expect(
          ReminderPlanner.plan(
            now: DateTime(2026, 7, 26, 8),
            rules: const [],
            backup: overdue,
            backupReminderDays: 30,
            enabled: false,
          ),
          isEmpty,
        );

        // Overdue before 10:00 -> scheduled today at 10:00.
        final morning = ReminderPlanner.plan(
          now: DateTime(2026, 7, 26, 8),
          rules: const [],
          backup: overdue,
          backupReminderDays: 30,
          enabled: true,
        );
        expect(morning.single.at, DateTime(2026, 7, 26, 10));
        expect(morning.single.title, 'Backup reminder');

        // Overdue after 10:00 -> scheduled tomorrow at 10:00.
        final afternoon = ReminderPlanner.plan(
          now: DateTime(2026, 7, 26, 14, 30),
          rules: const [],
          backup: overdue,
          backupReminderDays: 30,
          enabled: true,
        );
        expect(afternoon.single.at, DateTime(2026, 7, 27, 10));

        // Future due day inside horizon -> 10:00 on that due day.
        final upcomingBackup = BackupStatus(
          installedAt: DateTime(2026, 7, 1),
          lastBackupAt: DateTime(2026, 7, 10, 18),
        );
        final future = ReminderPlanner.plan(
          now: DateTime(2026, 7, 26, 14, 30),
          rules: const [],
          backup: upcomingBackup,
          backupReminderDays: 30,
          enabled: true,
        );
        expect(future.single.at, DateTime(2026, 8, 9, 10));
      },
    );
  });

  group('BudgetAlerts', () {
    test('detects upward threshold crossings only', () {
      final food = _cat('cat_food', 'Food');
      final shop = _cat('cat_shop', 'Shopping');
      final bills = _cat('cat_bills', 'Bills');
      final health = _cat('cat_health', 'Health');

      final alerts = BudgetAlerts.levelUps(
        [
          _budget(food, 5000, 10000), // onTrack -> nearLimit (UP)
          _budget(shop, 8500, 10000), // nearLimit -> over (UP)
          _budget(bills, 12000, 10000), // over -> nearLimit (DOWN)
          _budget(health, 0, null), // noBudget -> onTrack (NOT alert)
        ],
        [
          _budget(food, 8000, 10000),
          _budget(shop, 10500, 10000),
          _budget(bills, 8000, 10000),
          _budget(health, 2000, 10000),
        ],
      );

      expect(alerts, [
        BudgetAlert(category: food, state: BudgetState.nearLimit),
        BudgetAlert(category: shop, state: BudgetState.over),
      ]);
      expect(alerts[0].message, 'Food is near its budget');
      expect(alerts[1].message, 'Shopping is over budget');
      expect(
        alerts[0].hashCode,
        BudgetAlert(category: food, state: BudgetState.nearLimit).hashCode,
      );
    });
  });

  group('Providers: ReminderScheduler, BudgetAlertController, BackupStatus', () {
    late AppDatabase db;
    late RecordingNotificationGateway gateway;

    setUp(() {
      db = newTestDatabase();
      gateway = RecordingNotificationGateway();
    });
    tearDown(() => db.close());

    test(
      'ReminderScheduler reschedules or cancels according to settings',
      () async {
        await withClock(testClock, () async {
          final recurring = DriftRecurringRepository(db);
          final settings = DriftSettingsRepository(db);
          await recurring.create(
            recurringExpense(
              1599,
              merchant: 'Netflix',
              startDate: '2026-07-29',
              remindDaysBefore: 1,
            ),
          );

          final container = ProviderContainer(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              notificationGatewayProvider.overrideWithValue(gateway),
            ],
          );
          addTearDown(container.dispose);

          await container.read(reminderSchedulerProvider).reschedule();
          expect(gateway.scheduleCalls, 1);
          expect(
            gateway.scheduled.any((r) => r.body == 'Netflix is due tomorrow'),
            isTrue,
          );

          await settings.setNotificationsEnabled(enabled: false);
          await container.read(reminderSchedulerProvider).reschedule();
          expect(gateway.cancelCalls, 1);
          expect(gateway.scheduled, isEmpty);
        });
      },
    );

    test(
      'BudgetAlertController baselines first emission, fires showNow and dismisses',
      () async {
        await withClock(testClock, () async {
          final settings = DriftSettingsRepository(db);
          final container = ProviderContainer(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              notificationGatewayProvider.overrideWithValue(gateway),
            ],
          );
          addTearDown(container.dispose);

          // Load settings so controller reads live values.
          await firstAsyncData(container, settingsProvider);
          final controller = container.read(
            budgetAlertControllerProvider.notifier,
          );
          final food = _cat('cat_food', 'Food');
          const july = YearMonth(2026, 7);

          // First emission is baseline: no alert even if already over.
          expect(
            controller.onStatus(july, [_budget(food, 5000, 10000)]),
            isEmpty,
          );
          expect(gateway.shown, isEmpty);

          // Second emission moves to nearLimit -> alert + showNow without amounts.
          final near = controller.onStatus(july, [_budget(food, 8500, 10000)]);
          expect(near, hasLength(1));
          expect(gateway.shown, hasLength(1));
          expect(gateway.shown.single.body, 'Food is near its budget');
          expect(gateway.shown.single.body, isNot(contains('85')));
          expect(container.read(budgetAlertControllerProvider), hasLength(1));

          // Moving to over updates active alert and shows notification.
          final over = controller.onStatus(july, [_budget(food, 11000, 10000)]);
          expect(over.single.state, BudgetState.over);
          expect(gateway.shown.last.body, 'Food is over budget');
          expect(container.read(budgetAlertControllerProvider), hasLength(1));

          // Dismiss clears the in-app banner.
          controller.dismiss('cat_food');
          expect(container.read(budgetAlertControllerProvider), isEmpty);

          // Turning budgetAlertsEnabled off suppresses alerts.
          await settings.setBudgetAlertsEnabled(enabled: false);
          await pumpEventQueue();
          final shop = _cat('cat_shop', 'Shopping');
          controller.onStatus(const YearMonth(2026, 8), [
            _budget(shop, 0, 10000),
          ]);
          expect(
            controller.onStatus(const YearMonth(2026, 8), [
              _budget(shop, 12000, 10000),
            ]),
            isEmpty,
          );
        });
      },
    );

    test('BackupStatusRepository and backupReminderDueProvider', () async {
      await withClock(testClock, () async {
        // Set installedAt to 35 days before testNow.
        final oldTs =
            testNow
                .subtract(const Duration(days: 35))
                .toUtc()
                .millisecondsSinceEpoch ~/
            1000;
        await db
            .update(db.appMeta)
            .write(AppMetaCompanion(createdAt: Value(oldTs)));

        final repo = DriftBackupStatusRepository(db);
        final status = await repo.get();
        expect(status.lastBackupAt, isNull);
        expect(status, await repo.watch().first);
        expect(status.hashCode, (await repo.watch().first).hashCode);

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        await firstAsyncData(container, backupStatusProvider);
        await firstAsyncData(container, settingsProvider);
        expect(container.read(backupReminderDueProvider), isTrue);

        // Recording a backup today clears the reminder.
        await db
            .update(db.appMeta)
            .write(AppMetaCompanion(lastBackupAt: Value(nowSeconds())));
        await pumpEventQueue();
        expect(container.read(backupReminderDueProvider), isFalse);
      });
    });
  });
}
