import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/accounts/data/drift_account_repository.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/recurring/data/drift_recurring_repository.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

void main() {
  group('Recurrence pure rules', () {
    test('Frequency parse and labels', () {
      expect(Frequency.parse('daily'), Frequency.daily);
      expect(Frequency.parse('weekly'), Frequency.weekly);
      expect(Frequency.parse('monthly'), Frequency.monthly);
      expect(Frequency.parse('yearly'), Frequency.yearly);
      expect(Frequency.parse('unknown'), Frequency.monthly);
      expect(Frequency.weekly.label, 'Weekly');
    });

    test('daily and weekly advance with intervals', () {
      expect(
        Recurrence.nextDate('2026-07-26', Frequency.daily, 1, 26),
        '2026-07-27',
      );
      expect(
        Recurrence.nextDate('2026-07-26', Frequency.daily, 5, 26),
        '2026-07-31',
      );
      expect(
        Recurrence.nextDate('2026-07-26', Frequency.weekly, 1, 26),
        '2026-08-02',
      );
      expect(
        Recurrence.nextDate('2026-07-26', Frequency.weekly, 2, 26),
        '2026-08-09',
      );
    });

    test('monthly keeps anchorDay 31 across short months and leap years', () {
      expect(
        Recurrence.nextDate('2026-01-31', Frequency.monthly, 1, 31),
        '2026-02-28',
      );
      expect(
        Recurrence.nextDate('2026-02-28', Frequency.monthly, 1, 31),
        '2026-03-31',
      );
      expect(
        Recurrence.nextDate('2026-03-31', Frequency.monthly, 1, 31),
        '2026-04-30',
      );
      expect(
        Recurrence.nextDate('2026-04-30', Frequency.monthly, 1, 31),
        '2026-05-31',
      );
      // Leap year February has 29 days.
      expect(
        Recurrence.nextDate('2028-01-31', Frequency.monthly, 1, 31),
        '2028-02-29',
      );
      expect(
        Recurrence.nextDate('2028-02-29', Frequency.monthly, 1, 31),
        '2028-03-31',
      );
      // Interval > 1 across year boundary.
      expect(
        Recurrence.nextDate('2026-11-30', Frequency.monthly, 3, 30),
        '2027-02-28',
      );
    });

    test('yearly on Feb 29 clamps to Feb 28 then returns to Feb 29', () {
      var date = '2024-02-29';
      final dates = <String>[];
      for (var i = 0; i < 4; i++) {
        date = Recurrence.nextDate(date, Frequency.yearly, 1, 29);
        dates.add(date);
      }
      expect(dates, ['2025-02-28', '2026-02-28', '2027-02-28', '2028-02-29']);
    });

    test('monthlyEquivalentMinor uses integer math for every frequency', () {
      expect(
        Recurrence.monthlyEquivalentMinor(1500, Frequency.monthly, 1),
        1500,
      );
      expect(
        Recurrence.monthlyEquivalentMinor(1500, Frequency.monthly, 3),
        500,
      );
      expect(
        Recurrence.monthlyEquivalentMinor(12000, Frequency.yearly, 1),
        1000,
      );
      expect(
        Recurrence.monthlyEquivalentMinor(1200, Frequency.weekly, 1),
        5200,
      );
      expect(
        Recurrence.monthlyEquivalentMinor(1200, Frequency.weekly, 2),
        2600,
      );
      expect(Recurrence.monthlyEquivalentMinor(100, Frequency.daily, 1), 3042);
    });

    test('occurrencesInWindow skips past dates and honours endDate', () {
      expect(
        Recurrence.occurrencesInWindow(
          nextDate: '2026-07-01',
          frequency: Frequency.weekly,
          interval: 1,
          anchorDay: 1,
          fromDate: '2026-07-10',
          toDateInclusive: '2026-07-25',
          endDate: '2026-07-20',
        ),
        ['2026-07-15'],
      );
      expect(
        Recurrence.occurrencesInWindow(
          nextDate: '2026-07-01',
          frequency: Frequency.daily,
          interval: 1,
          anchorDay: 1,
          fromDate: '2026-07-20',
          toDateInclusive: '2026-07-10',
        ),
        isEmpty,
      );
    });

    test('RecurringDraft validation catches every invalid field', () {
      expect(
        recurringExpense(0).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'amount'),
      );
      expect(
        recurringTransfer(100, to: 'acc_cash').validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'account'),
      );
      expect(
        const RecurringDraft(
          type: TransactionType.expense,
          amountMinor: 100,
          accountId: 'acc_cash',
          frequency: Frequency.monthly,
          startDate: '2026-07-01',
        ).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'category'),
      );
      expect(
        recurringExpense(100, merchant: 'm' * 81).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'merchant'),
      );
      expect(
        recurringExpense(100, note: 'n' * 501).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'note'),
      );
      expect(
        recurringExpense(100, interval: 0).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'interval'),
      );
      expect(
        recurringExpense(100, interval: 366).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'interval'),
      );
      expect(
        recurringExpense(100, startDate: '2026-02-30').validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'startDate'),
      );
      expect(
        recurringExpense(100, endDate: 'bad-date').validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'endDate'),
      );
      expect(
        recurringExpense(
          100,
          startDate: '2026-07-10',
          endDate: '2026-07-09',
        ).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'endDate'),
      );
      expect(
        recurringExpense(100, remindDaysBefore: -1).validate(),
        isA<ValidationFailure>().having(
          (f) => f.field,
          'field',
          'remindDaysBefore',
        ),
      );
      expect(
        recurringExpense(100, remindDaysBefore: 31).validate(),
        isA<ValidationFailure>().having(
          (f) => f.field,
          'field',
          'remindDaysBefore',
        ),
      );
      expect(recurringExpense(100, remindDaysBefore: 3).validate(), isNull);
    });

    test(
      'RecurringRule getters derive title, subscription, ended and color',
      () {
        const expenseRule = RecurringRule(
          id: 'r1',
          type: TransactionType.expense,
          amountMinor: 1200,
          accountId: 'acc_cash',
          accountName: 'Cash',
          categoryId: 'cat_bills',
          categoryName: 'Bills & Utilities',
          colorArgb: 0xFF37474F,
          merchant: 'Netflix',
          frequency: Frequency.monthly,
          interval: 1,
          anchorDay: 1,
          startDate: '2026-01-01',
          nextDate: '2026-08-01',
          endDate: '2026-07-01',
          isPaused: false,
        );
        expect(expenseRule.title, 'Netflix');
        expect(expenseRule.isSubscription, isTrue);
        expect(expenseRule.monthlyEquivalentMinor, 1200);
        expect(expenseRule.isEnded, isTrue);
        expect(expenseRule.color.toARGB32(), 0xFF37474F);

        const transferRule = RecurringRule(
          id: 'r2',
          type: TransactionType.transfer,
          amountMinor: 5000,
          accountId: 'acc_cash',
          accountName: 'Cash',
          transferAccountId: 'acc_savings',
          transferAccountName: 'Savings',
          frequency: Frequency.monthly,
          interval: 1,
          anchorDay: 1,
          startDate: '2026-01-01',
          nextDate: '2026-08-01',
          isPaused: false,
        );
        expect(transferRule.title, 'Cash → Savings');
        expect(transferRule.isSubscription, isFalse);
        expect(transferRule.isEnded, isFalse);

        const noMerchant = RecurringRule(
          id: 'r3',
          type: TransactionType.income,
          amountMinor: 100000,
          accountId: 'acc_cash',
          accountName: 'Cash',
          categoryId: 'cat_salary',
          categoryName: 'Salary',
          frequency: Frequency.monthly,
          interval: 1,
          anchorDay: 1,
          startDate: '2026-01-01',
          nextDate: '2026-08-01',
          isPaused: false,
        );
        expect(noMerchant.title, 'Salary');
      },
    );
  });

  group('DriftRecurringRepository', () {
    late AppDatabase db;
    late DriftRecurringRepository repo;
    late DriftTransactionRepository transactions;

    setUp(() {
      db = newTestDatabase();
      repo = DriftRecurringRepository(db);
      transactions = DriftTransactionRepository(db);
    });
    tearDown(() => db.close());

    Future<T> atTestNow<T>(Future<T> Function() body) =>
        withClock(testClock, body);

    test('create, getById, pause, delete and category-kind check', () async {
      await atTestNow(() async {
        final badKind = await repo.create(
          recurringExpense(1000, categoryId: 'cat_salary'),
        );
        expect(badKind.failureOrNull, isA<ValidationFailure>());

        final id = (await repo.create(
          recurringExpense(
            1599,
            merchant: '  Netflix  ',
            startDate: '2026-07-15',
            remindDaysBefore: 2,
          ),
        )).valueOrNull!;

        final rule = (await repo.getById(id))!;
        expect(rule.merchant, 'Netflix');
        expect(rule.anchorDay, 15);
        expect(rule.nextDate, '2026-07-15');
        expect(rule.remindDaysBefore, 2);
        expect(rule.isPaused, isFalse);

        expect((await repo.setPaused(id, paused: true)).isOk, isTrue);
        expect((await repo.getById(id))!.isPaused, isTrue);
        expect(
          (await repo.setPaused('missing', paused: false)).failureOrNull,
          isA<NotFoundFailure>(),
        );

        expect((await repo.delete(id)).isOk, isTrue);
        expect(await repo.getById(id), isNull);
        expect(
          (await repo.delete('missing')).failureOrNull,
          isA<NotFoundFailure>(),
        );
      });
    });

    test(
      'materializeDue creates transactions at noon, is idempotent, respects paused & endDate',
      () async {
        await atTestNow(() async {
          final activeId = (await repo.create(
            recurringExpense(
              1500,
              merchant: 'Netflix',
              startDate: '2026-05-15',
              endDate: '2026-07-15',
            ),
          )).valueOrNull!;
          final pausedId = (await repo.create(
            recurringExpense(
              999,
              merchant: 'Paused Sub',
              startDate: '2026-05-01',
            ),
          )).valueOrNull!;
          await repo.setPaused(pausedId, paused: true);

          final inserted1 = await repo.materializeDue('2026-07-26');
          expect(inserted1, 3, reason: 'May 15, Jun 15, Jul 15');

          final list = await transactions.watch().first;
          expect(list, hasLength(3));
          expect(list.map((e) => e.localDate), [
            '2026-07-15',
            '2026-06-15',
            '2026-05-15',
          ]);
          for (final entry in list) {
            expect(entry.recurringId, activeId);
            expect(entry.occurredAt.hour, 12);
            expect(entry.occurredAt.minute, 0);
          }

          final updatedRule = (await repo.getById(activeId))!;
          expect(updatedRule.nextDate, '2026-08-15');
          expect(updatedRule.isEnded, isTrue);

          // Second call inserts nothing.
          expect(await repo.materializeDue('2026-07-26'), 0);

          // Even if next_date is forced backwards, unique index keeps it idempotent.
          await (db.update(
            db.recurringRules,
          )..where((r) => r.id.equals(activeId))).write(
            const RecurringRulesCompanion(nextDate: Value('2026-05-15')),
          );
          expect(await repo.materializeDue('2026-07-26'), 0);
          expect(await transactions.watch().first, hasLength(3));

          // Deleting the rule keeps its generated transactions (ON DELETE SET NULL).
          expect((await repo.delete(activeId)).isOk, isTrue);
          final remaining = await transactions.watch().first;
          expect(remaining, hasLength(3));
          expect(remaining.every((e) => e.recurringId == null), isTrue);
        });
      },
    );

    test('materializeDue caps at 400 occurrences per rule per run', () async {
      await atTestNow(() async {
        final id = (await repo.create(
          recurringExpense(
            100,
            merchant: 'Coffee',
            frequency: Frequency.daily,
            startDate: '2025-01-01',
          ),
        )).valueOrNull!;

        final firstPass = await repo.materializeDue('2026-07-26');
        expect(firstPass, 400);
        final ruleAfterFirst = (await repo.getById(id))!;
        expect(ruleAfterFirst.nextDate, '2026-02-05');

        final secondPass = await repo.materializeDue('2026-07-26');
        expect(secondPass, greaterThan(100));
        expect(await repo.materializeDue('2026-07-26'), 0);
      });
    });

    test(
      'materializeDue supports transfer rules and updates account balances',
      () async {
        await atTestNow(() async {
          await repo.create(
            recurringTransfer(
              25000,
              from: 'acc_cash',
              to: 'acc_savings',
              startDate: '2026-06-01',
            ),
          );
          expect(await repo.materializeDue('2026-07-26'), 2);
          final accounts = await DriftAccountRepository(
            db,
          ).watchAccounts().first;
          final cash = accounts.firstWhere((a) => a.id == 'acc_cash');
          final savings = accounts.firstWhere((a) => a.id == 'acc_savings');
          expect(cash.balanceMinor, -50000);
          expect(savings.balanceMinor, 50000);
        });
      },
    );

    test('update recomputes nextDate cleanly when schedule changes', () async {
      await atTestNow(() async {
        final id = (await repo.create(
          recurringExpense(1500, merchant: 'Rent', startDate: '2026-05-10'),
        )).valueOrNull!;
        await repo.materializeDue('2026-07-26');
        expect((await repo.getById(id))!.nextDate, '2026-08-10');

        // Updating non-schedule fields keeps nextDate as-is.
        expect(
          (await repo.update(
            id,
            recurringExpense(
              1600,
              merchant: 'Rent Updated',
              startDate: '2026-05-10',
            ),
          )).isOk,
          isTrue,
        );
        expect((await repo.getById(id))!.nextDate, '2026-08-10');

        // Changing startDate shifts nextDate to first scheduled date > latest (2026-07-10).
        expect(
          (await repo.update(
            id,
            recurringExpense(
              1600,
              merchant: 'Rent Updated',
              startDate: '2026-05-15',
            ),
          )).isOk,
          isTrue,
        );
        expect((await repo.getById(id))!.nextDate, '2026-07-15');
        expect((await repo.getById(id))!.anchorDay, 15);
      });
    });

    test(
      'providers expose upcoming occurrences and subscription summary',
      () async {
        await atTestNow(() async {
          // Due in 3 days (within 7 days).
          await repo.create(
            recurringExpense(
              1200,
              merchant: 'Spotify',
              startDate: '2026-07-29',
            ),
          );
          // Yearly subscription due tomorrow.
          await repo.create(
            recurringExpense(
              12000,
              merchant: 'Cloud',
              frequency: Frequency.yearly,
              startDate: '2026-07-27',
            ),
          );
          // Paused subscription: excluded from upcoming & summary.
          final pausedId = (await repo.create(
            recurringExpense(5000, merchant: 'Gym', startDate: '2026-07-28'),
          )).valueOrNull!;
          await repo.setPaused(pausedId, paused: true);
          // Income rule: included in upcoming, excluded from subscriptions summary.
          await repo.create(
            const RecurringDraft(
              type: TransactionType.income,
              amountMinor: 300000,
              accountId: 'acc_cash',
              categoryId: 'cat_salary',
              merchant: 'Payday',
              frequency: Frequency.monthly,
              startDate: '2026-08-01',
            ),
          );

          final container = ProviderContainer(
            overrides: [appDatabaseProvider.overrideWithValue(db)],
          );
          addTearDown(container.dispose);

          final upcoming = await firstAsyncData(
            container,
            upcomingRecurringProvider,
          );
          expect(upcoming.map((u) => (u.rule.title, u.date)), [
            ('Cloud', '2026-07-27'),
            ('Spotify', '2026-07-29'),
            ('Payday', '2026-08-01'),
          ]);

          // Wait for rules stream so subscriptionsSummaryProvider has data.
          await firstAsyncData(container, recurringRulesProvider);
          final summary = container
              .read(subscriptionsSummaryProvider)
              .requireValue;
          expect(summary.count, 2);
          expect(summary.monthlyTotalMinor, 2200, reason: '1200 + 12000/12');
        });
      },
    );
  });
}
