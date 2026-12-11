import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/categories/data/drift_category_repository.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/reports/data/drift_reports_repository.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

const _july = YearMonth(2026, 7);
const _june = YearMonth(2026, 6);
const _may = YearMonth(2026, 5);

CategoryBudgetStatus _status(int spent, int? limit) => CategoryBudgetStatus(
  category: const Category(
    id: 'c',
    kind: CategoryKind.expense,
    name: 'C',
    iconKey: 'category',
    colorArgb: 0,
    isSystem: false,
    isArchived: false,
  ),
  spentMinor: spent,
  limitMinor: limit,
);

void main() {
  late AppDatabase db;
  late DriftTransactionRepository transactions;
  late DriftBudgetRepository budgets;
  late DriftReportsRepository reports;

  setUp(() {
    db = newTestDatabase();
    transactions = DriftTransactionRepository(db);
    budgets = DriftBudgetRepository(db);
    reports = DriftReportsRepository(db);
  });
  tearDown(() => db.close());

  Future<void> add(TransactionDraft draft) async {
    final result = await withClock(testClock, () => transactions.create(draft));
    expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
  }

  group('CategoryBudgetStatus', () {
    test('classifies with one 80% threshold using integers', () {
      expect(_status(0, null).state, BudgetState.noBudget);
      expect(_status(500, 0).state, BudgetState.noBudget);
      expect(_status(7999, 10000).state, BudgetState.onTrack);
      expect(_status(8000, 10000).state, BudgetState.nearLimit);
      expect(_status(10000, 10000).state, BudgetState.nearLimit);
      expect(_status(10001, 10000).state, BudgetState.over);
    });

    test('never divides by zero', () {
      final none = _status(500, 0);
      expect(none.progress, 0);
      expect(none.percentUsed, 0);
      expect(none.remainingMinor, 0);
      expect(none.overspentMinor, 0);
    });

    test('progress, remaining and overspend', () {
      final over = _status(15000, 10000);
      expect(over.progress, 1);
      expect(over.percentUsed, 150);
      expect(over.remainingMinor, 0);
      expect(over.overspentMinor, 5000);
      expect(_status(2500, 10000).remainingMinor, 7500);
    });
  });

  group('BudgetSummary', () {
    test('totals and counts', () {
      final summary = BudgetSummary([
        _status(5000, 10000),
        _status(9000, 10000),
        _status(12000, 10000),
        _status(700, null),
      ]);
      expect(summary.totalLimitMinor, 30000);
      expect(summary.totalSpentMinor, 26700);
      expect(summary.budgetedSpentMinor, 26000);
      expect(summary.remainingMinor, 4000);
      expect(summary.overCount, 1);
      expect(summary.nearCount, 1);
      expect(summary.okCount, 3);
    });

    test('score is the share of budget not overspent', () {
      expect(BudgetSummary([_status(5000, 10000)]).score, 100);
      expect(BudgetSummary([_status(12000, 10000)]).score, 80);
      expect(BudgetSummary([_status(99999, 10000)]).score, 0);
      expect(BudgetSummary([_status(500, null)]).score, isNull);
      expect(BudgetSummary(const []).score, isNull);
    });
  });

  group('budget repository', () {
    CategoryBudgetStatus food(List<CategoryBudgetStatus> list) =>
        list.firstWhere((s) => s.category.id == 'cat_food');

    test('lists all active expense categories with spending', () async {
      await add(expense(1234));
      await add(expense(1000, at: DateTime(2026, 6, 30, 23, 59)));
      await add(income(999999));

      final status = await budgets.watchStatus(_july).first;
      expect(status, hasLength(8));
      expect(food(status).spentMinor, 1234, reason: 'June is excluded');
      expect(food(status).limitMinor, isNull);
    });

    test('limits are effective-dated and past months keep theirs', () async {
      await budgets.setLimit(
        categoryId: 'cat_food',
        month: _june,
        limitMinor: 40000,
      );
      await budgets.setLimit(
        categoryId: 'cat_food',
        month: _july,
        limitMinor: 50000,
      );

      expect(food(await budgets.watchStatus(_may).first).limitMinor, isNull);
      expect(food(await budgets.watchStatus(_june).first).limitMinor, 40000);
      expect(food(await budgets.watchStatus(_july).first).limitMinor, 50000);
      expect(
        food(
          await budgets.watchStatus(const YearMonth(2027, 1)).first,
        ).limitMinor,
        50000,
        reason: 'carries forward',
      );
    });

    test('setting the same month twice overwrites', () async {
      await budgets.setLimit(
        categoryId: 'cat_food',
        month: _july,
        limitMinor: 100,
      );
      await budgets.setLimit(
        categoryId: 'cat_food',
        month: _july,
        limitMinor: 200,
      );
      expect(await db.select(db.budgets).get(), hasLength(1));
      expect(food(await budgets.watchStatus(_july).first).limitMinor, 200);
    });

    test('rejects negative limits and unknown categories', () async {
      expect(
        (await budgets.setLimit(
          categoryId: 'cat_food',
          month: _july,
          limitMinor: -1,
        )).isOk,
        isFalse,
      );
      expect(
        (await budgets.setLimit(
          categoryId: 'nope',
          month: _july,
          limitMinor: 1,
        )).isOk,
        isFalse,
      );
    });

    test('archived categories appear only in months with spending', () async {
      await add(
        expense(500, categoryId: 'cat_travel', at: DateTime(2026, 6, 10)),
      );
      await withClock(
        testClock,
        () => DriftCategoryRepository(
          db,
        ).setArchived('cat_travel', archived: true),
      );

      final july = await budgets.watchStatus(_july).first;
      expect(july.any((s) => s.category.id == 'cat_travel'), isFalse);
      final june = await budgets.watchStatus(_june).first;
      expect(june.any((s) => s.category.id == 'cat_travel'), isTrue);
    });
  });

  group('reports', () {
    test('balance trend accumulates daily movements from the base', () async {
      await add(income(100000, at: DateTime(2026, 7, 1, 9)));
      await add(expense(2000, at: DateTime(2026, 7, 13, 9)));
      await add(expense(3000, at: DateTime(2026, 7, 26, 9)));
      await add(transfer(5000, at: DateTime(2026, 7, 20, 9)));

      final trend = await reports.watchBalanceTrend('2026-07-26').first;
      expect(trend.points, hasLength(14));
      expect(trend.points.first.day, '2026-07-13');
      expect(trend.baseMinor, 100000);
      expect(trend.points.first.balanceMinor, 98000);
      expect(trend.points[7].balanceMinor, 98000, reason: 'transfer nets zero');
      expect(trend.currentMinor, 95000);
      expect(trend.changeMinor, -5000);
      expect(trend.changePercent, -5);
    });

    test('balance trend of an empty database is flat zero', () async {
      final trend = await reports.watchBalanceTrend('2026-07-26').first;
      expect(trend.currentMinor, 0);
      expect(trend.changeMinor, 0);
      expect(trend.changePercent, isNull);
    });

    test(
      'weekly spend buckets days 1-7, 8-14, 15-21 and 22 to month end',
      () async {
        for (final (day, amount) in [
          (1, 1),
          (7, 10),
          (8, 100),
          (21, 1000),
          (22, 10000),
          (26, 100000),
        ]) {
          await add(expense(amount, at: DateTime(2026, 7, day, 12)));
        }
        await add(expense(7, at: DateTime(2026, 6, 30, 12)));
        await add(income(555, at: DateTime(2026, 7, 2, 12)));

        final weekly = await reports.watchWeeklySpend(_july).first;
        expect(weekly.current, [11, 100, 1000, 110000]);
        expect(weekly.previous, [0, 0, 0, 7], reason: 'day 30 falls in week 4');
        expect(weekly.currentTotal, 111111);
        expect(weekly.previousTotal, 7);
      },
    );

    test('weekly change is null when the previous month was empty', () async {
      await add(expense(100));
      expect(
        (await reports.watchWeeklySpend(_july).first).changePercent,
        isNull,
      );
    });

    test(
      'cashflow returns every month zero-filled and excludes transfers',
      () async {
        await add(income(300000, at: DateTime(2026, 7, 1, 9)));
        await add(expense(120000, at: DateTime(2026, 7, 2, 9)));
        await add(expense(5000, at: DateTime(2026, 5, 2, 9)));
        await add(transfer(99999, at: DateTime(2026, 7, 3, 9)));
        await add(expense(1, at: DateTime(2026, 1, 31, 9)));

        final flow = await reports.watchCashflow(_july).first;
        expect(flow.map((m) => m.month.key), [
          '2026-02',
          '2026-03',
          '2026-04',
          '2026-05',
          '2026-06',
          '2026-07',
        ]);
        expect(flow.last.incomeMinor, 300000);
        expect(flow.last.expenseMinor, 120000);
        expect(flow.last.netMinor, 180000);
        expect(flow[3].netMinor, -5000);
        expect(flow[0].incomeMinor + flow[0].expenseMinor, 0);
      },
    );

    test('assets by type equal the balance trend total', () async {
      await add(income(100000));
      await add(transfer(30000));
      await add(transfer(20000, to: 'acc_invest'));
      await add(expense(1500));

      final assets = await reports.watchAssets().first;
      expect(assets.of(AccountType.cash), 48500);
      expect(assets.of(AccountType.savings), 30000);
      expect(assets.of(AccountType.investment), 20000);
      expect(assets.totalMinor, 98500);

      final trend = await reports.watchBalanceTrend('2026-07-26').first;
      expect(trend.currentMinor, assets.totalMinor);
    });

    test('profile stats for the current month', () async {
      await add(expense(26000));
      await add(income(100000));
      await add(expense(999, at: DateTime(2026, 6, 1)));

      final stats = await reports.watchProfileStats('2026-07-26').first;
      expect(stats.spentMinor, 26000);
      expect(stats.incomeMinor, 100000);
      expect(stats.savedMinor, 74000);
      expect(stats.transactionCount, 3);
      expect(stats.averagePerDayMinor, 1000);
    });

    test('daily totals, day expense and category spend between', () async {
      await add(expense(1500, at: DateTime(2026, 7, 26, 9)));
      await add(
        expense(
          2500,
          categoryId: 'cat_transport',
          at: DateTime(2026, 7, 26, 12),
        ),
      );
      await add(income(50000, at: DateTime(2026, 7, 26, 14)));
      await add(transfer(9999, at: DateTime(2026, 7, 26, 15)));
      await add(expense(700, at: DateTime(2026, 7, 10, 10)));
      await add(expense(999, at: DateTime(2026, 6, 30, 10)));

      final daily = await reports.watchDailyTotals(_july).first;
      expect(daily.keys, ['2026-07-10', '2026-07-26']);
      expect(
        daily['2026-07-26'],
        const DayTotals(expenseMinor: 4000, incomeMinor: 50000),
      );
      expect(daily['2026-07-26']!.netMinor, 46000);
      expect(
        daily['2026-07-26'].hashCode,
        const DayTotals(expenseMinor: 4000, incomeMinor: 50000).hashCode,
      );

      expect(await reports.watchDayExpense('2026-07-26').first, 4000);
      expect(await reports.watchDayExpense('2026-07-25').first, 0);

      final catSpend = await reports
          .watchCategorySpendBetween('2026-07-01', '2026-07-27')
          .first;
      expect(catSpend.toSet(), {
        const CategorySpend(
          categoryId: 'cat_food',
          name: 'Food & Dining',
          spentMinor: 2200,
        ),
        const CategorySpend(
          categoryId: 'cat_transport',
          name: 'Transport',
          spentMinor: 2500,
        ),
      });

      await withClock(testClock, () async {
        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        expect(await firstAsyncData(container, todaySpendProvider), 4000);
        expect(
          (await firstAsyncData(
            container,
            dailyTotalsProvider(_july),
          ))['2026-07-10']?.expenseMinor,
          700,
        );
      });
    });
  });
}
