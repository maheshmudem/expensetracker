import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/goals/data/drift_goal_repository.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:expensetracker/features/insights/application/insight_providers.dart';
import 'package:expensetracker/features/insights/domain/insight.dart';
import 'package:expensetracker/features/recurring/data/drift_recurring_repository.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

void main() {
  final money = MoneyFormatter(Currency.usd);
  final hidden = MoneyFormatter(Currency.usd, obscured: true);

  group('InsightEngine pure rules', () {
    test('empty input produces no insights', () {
      final result = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-26',
          dayOfMonth: 26,
          daysInMonth: 31,
        ),
      );
      expect(result, isEmpty);
    });

    test('projectedOverBudget and projectedUnderBudget require day >= 3', () {
      // Day 2 suppresses projection.
      expect(
        InsightEngine.compute(
          const InsightInput(
            today: '2026-07-02',
            dayOfMonth: 2,
            daysInMonth: 31,
            monthSpentMinor: 50000,
            totalBudgetLimitMinor: 100000,
          ),
        ),
        isEmpty,
      );

      // Day 15: 80000 * 31 ~/ 15 = 165333 > 100000 -> projectedOverBudget.
      final over = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-15',
          dayOfMonth: 15,
          daysInMonth: 31,
          monthSpentMinor: 80000,
          totalBudgetLimitMinor: 100000,
        ),
      );
      expect(over.single.kind, InsightKind.projectedOverBudget);
      expect(over.single.tone, InsightTone.warning);
      expect(over.single.message(money), contains(r'$1,653'));
      expect(over.single.message(hidden), contains(r'$••••'));
      expect(over.single.message(hidden), isNot(contains('1,653')));

      // Day 15: 20000 * 31 ~/ 15 = 41333 < 100000 -> projectedUnderBudget.
      final under = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-15',
          dayOfMonth: 15,
          daysInMonth: 31,
          monthSpentMinor: 20000,
          totalBudgetLimitMinor: 100000,
        ),
      );
      expect(under.single.kind, InsightKind.projectedUnderBudget);
      expect(under.single.tone, InsightTone.positive);
      expect(under.single.message(money), contains(r'$587'));
    });

    test(
      'categoryUp and categoryDown enforce >= 20% and >= 1000 minor diff',
      () {
        final result = InsightEngine.compute(
          const InsightInput(
            today: '2026-07-26',
            dayOfMonth: 26,
            daysInMonth: 31,
            currentCategorySpend: [
              // Up 50% (+2500): qualifies.
              CategorySpend(
                categoryId: 'cat_food',
                name: 'Food',
                spentMinor: 7500,
              ),
              // Down 50% (-3000): qualifies.
              CategorySpend(
                categoryId: 'cat_shop',
                name: 'Shopping',
                spentMinor: 3000,
              ),
              // Up 50% but only +500 (< 1000): ignored.
              CategorySpend(
                categoryId: 'cat_small',
                name: 'Small',
                spentMinor: 1500,
              ),
              // Up 10% (+2000, < 20%): ignored.
              CategorySpend(
                categoryId: 'cat_bills',
                name: 'Bills',
                spentMinor: 22000,
              ),
            ],
            previousCategorySpend: [
              CategorySpend(
                categoryId: 'cat_food',
                name: 'Food',
                spentMinor: 5000,
              ),
              CategorySpend(
                categoryId: 'cat_shop',
                name: 'Shopping',
                spentMinor: 6000,
              ),
              CategorySpend(
                categoryId: 'cat_small',
                name: 'Small',
                spentMinor: 1000,
              ),
              CategorySpend(
                categoryId: 'cat_bills',
                name: 'Bills',
                spentMinor: 20000,
              ),
            ],
          ),
        );

        expect(result.map((i) => i.kind), [
          InsightKind.categoryUp,
          InsightKind.categoryDown,
        ]);
        expect(result[0].categoryId, 'cat_food');
        expect(result[0].title, 'Food is up 50%');
        expect(result[0].message(money), contains(r'$75.00'));
        expect(result[0].message(hidden), contains(r'$••••'));
        expect(result[1].categoryId, 'cat_shop');
        expect(result[1].title, 'Shopping is down 50%');
      },
    );

    test('biggestExpense and subscriptionsShare', () {
      final result = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-26',
          dayOfMonth: 26,
          daysInMonth: 31,
          monthSpentMinor: 20000,
          subscriptionsMonthlyMinor: 4000, // 20% -> neutral
          biggestExpense: BiggestExpenseInfo(
            title: 'Flight',
            amountMinor: 12000,
            categoryId: 'cat_travel',
          ),
        ),
      );

      expect(result.map((i) => i.kind), [
        InsightKind.subscriptionsShare,
        InsightKind.biggestExpense,
      ]);
      expect(result[0].tone, InsightTone.neutral);
      expect(result[0].message(money), contains('20%'));
      expect(result[0].message(hidden), contains(r'$••••'));
      expect(result[1].categoryId, 'cat_travel');
      expect(result[1].message(money), contains(r'$120.00'));
      expect(result[1].message(hidden), contains(r'$••••'));

      // >= 30% switches subscriptionsShare tone to warning.
      final highSubs = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-26',
          dayOfMonth: 26,
          daysInMonth: 31,
          monthSpentMinor: 10000,
          subscriptionsMonthlyMinor: 12000, // > 100%
        ),
      );
      expect(highSubs.single.tone, InsightTone.warning);
      expect(highSubs.single.message(money), contains(r'$120.00'));
    });

    test('noSpendStreak ending today, ending yesterday, or suppressed', () {
      // Ending today (Jul 24, 25, 26 = 3 days).
      final todayStreak = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-26',
          dayOfMonth: 26,
          daysInMonth: 31,
          expenseDays: {'2026-07-23'},
        ),
      );
      expect(todayStreak.single.kind, InsightKind.noSpendStreak);
      expect(todayStreak.single.title, '3-day no-spend streak');

      // Ending yesterday (spent today + Jul 23 -> Jul 24, 25 = 2 days).
      final yesterdayStreak = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-26',
          dayOfMonth: 26,
          daysInMonth: 31,
          expenseDays: {'2026-07-23', '2026-07-26'},
        ),
      );
      expect(yesterdayStreak.single.kind, InsightKind.noSpendStreak);
      expect(yesterdayStreak.single.title, '2-day no-spend streak');
      expect(yesterdayStreak.single.message(money), contains('yesterday'));

      // Only 1 day without spend -> suppressed.
      expect(
        InsightEngine.compute(
          const InsightInput(
            today: '2026-07-26',
            dayOfMonth: 26,
            daysInMonth: 31,
            expenseDays: {'2026-07-25'},
          ),
        ),
        isEmpty,
      );

      // Only expense is today -> no earlier expense, suppressed.
      expect(
        InsightEngine.compute(
          const InsightInput(
            today: '2026-07-26',
            dayOfMonth: 26,
            daysInMonth: 31,
            expenseDays: {'2026-07-26'},
          ),
        ),
        isEmpty,
      );
    });

    test('goalBehind and goalOnTrack plus max-5 ranking cap', () {
      final result = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-26',
          dayOfMonth: 15,
          daysInMonth: 31,
          monthSpentMinor: 80000,
          totalBudgetLimitMinor: 100000,
          subscriptionsMonthlyMinor: 25000,
          currentCategorySpend: [
            CategorySpend(
              categoryId: 'cat_food',
              name: 'Food',
              spentMinor: 9000,
            ),
            CategorySpend(
              categoryId: 'cat_shop',
              name: 'Shopping',
              spentMinor: 1000,
            ),
          ],
          previousCategorySpend: [
            CategorySpend(
              categoryId: 'cat_food',
              name: 'Food',
              spentMinor: 4000,
            ),
            CategorySpend(
              categoryId: 'cat_shop',
              name: 'Shopping',
              spentMinor: 5000,
            ),
          ],
          expenseDays: {'2026-07-20'},
          biggestExpense: BiggestExpenseInfo(title: 'Rent', amountMinor: 50000),
          goals: [
            Goal(
              id: 'g1',
              name: 'Trip',
              targetMinor: 100000,
              targetDate: '2026-08-10',
              iconKey: 'flight',
              colorArgb: 0,
              savedMinor: 20000,
              isCompleted: false,
              isArchived: false,
            ),
            Goal(
              id: 'g2',
              name: 'Emergency',
              targetMinor: 100000,
              targetDate: '2027-06-01',
              iconKey: 'savings',
              colorArgb: 0,
              savedMinor: 60000,
              isCompleted: false,
              isArchived: false,
            ),
          ],
        ),
      );

      // 8 insights generated, capped to top 5 by priority!
      expect(result, hasLength(5));
      expect(result.map((i) => i.kind), [
        InsightKind.projectedOverBudget,
        InsightKind.goalBehind,
        InsightKind.categoryUp,
        InsightKind.subscriptionsShare,
        InsightKind.categoryDown,
      ]);
      expect(result[1].message(money), contains('Trip'));
      expect(result[1].message(hidden), contains(r'$••••'));

      // Verify goalOnTrack independently.
      final onTrackOnly = InsightEngine.compute(
        const InsightInput(
          today: '2026-07-26',
          dayOfMonth: 26,
          daysInMonth: 31,
          goals: [
            Goal(
              id: 'g2',
              name: 'Emergency',
              targetMinor: 100000,
              targetDate: '2027-06-01',
              iconKey: 'savings',
              colorArgb: 0,
              savedMinor: 60000,
              isCompleted: false,
              isArchived: false,
            ),
          ],
        ),
      );
      expect(onTrackOnly.single.kind, InsightKind.goalOnTrack);
      expect(onTrackOnly.single.message(money), contains('60%'));
      expect(onTrackOnly.single.message(hidden), contains(r'$••••'));
    });
  });

  group('insightsProvider integration', () {
    late AppDatabase db;

    setUp(() => db = newTestDatabase());
    tearDown(() => db.close());

    test('computes insights from live database streams', () async {
      await withClock(testClock, () async {
        final tx = DriftTransactionRepository(db);
        final budgets = DriftBudgetRepository(db);
        final goals = DriftGoalRepository(db);
        final recurring = DriftRecurringRepository(db);

        // June 1..26 food = 5000; July 1..26 food = 12000 (+140%).
        await tx.create(
          expense(5000, at: DateTime(2026, 6, 10, 12), merchant: 'Market'),
        );
        await tx.create(
          expense(12000, at: DateTime(2026, 7, 10, 12), merchant: 'Banquet'),
        );
        await budgets.setLimit(
          categoryId: 'cat_food',
          month: const YearMonth(2026, 7),
          limitMinor: 10000,
        );
        await recurring.create(
          recurringExpense(3000, merchant: 'Gym', startDate: '2026-08-01'),
        );
        final goalId = (await goals.create(
          goalDraft('Holiday', targetMinor: 50000, targetDate: '2026-08-10'),
        )).valueOrNull!;
        await goals.addContribution(
          goalId,
          amountMinor: 5000,
          localDate: '2026-07-05',
        );

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        // Listen and let all backing Drift streams emit.
        final sub = container.listen(insightsProvider, (_, _) {});
        addTearDown(sub.close);
        await pumpEventQueue();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        final state = container.read(insightsProvider);
        expect(state.hasValue, isTrue, reason: '$state');
        final kinds = state.requireValue.map((i) => i.kind).toList();
        expect(kinds, contains(InsightKind.projectedOverBudget));
        expect(kinds, contains(InsightKind.categoryUp));
        expect(kinds, contains(InsightKind.goalBehind));
      });
    });
  });
}
