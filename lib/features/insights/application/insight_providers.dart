import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/goals/application/goal_providers.dart';
import 'package:expensetracker/features/insights/domain/insight.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _currentPeriodCategorySpendProvider = StreamProvider<List<CategorySpend>>(
  (ref) {
    final today = ref.watch(todayProvider);
    final month = ref.watch(currentMonthProvider);
    return ref
        .watch(reportsRepositoryProvider)
        .watchCategorySpendBetween(
          month.startDate,
          LocalDate.addDays(today, 1),
        );
  },
);

final _previousPeriodCategorySpendProvider =
    StreamProvider<List<CategorySpend>>((ref) {
      final today = ref.watch(todayProvider);
      final month = ref.watch(currentMonthProvider);
      final previous = month.previous;
      final day = LocalDate.parse(today).day;
      final clampedDay = day > previous.dayCount ? previous.dayCount : day;
      final prevEnd =
          '${previous.key}-${clampedDay.toString().padLeft(2, '0')}';
      return ref
          .watch(reportsRepositoryProvider)
          .watchCategorySpendBetween(
            previous.startDate,
            LocalDate.addDays(prevEnd, 1),
          );
    });

final _monthExpensesProvider = StreamProvider<List<TransactionEntry>>((ref) {
  final today = ref.watch(todayProvider);
  final month = ref.watch(currentMonthProvider);
  return ref
      .watch(transactionRepositoryProvider)
      .watch(
        filter: TransactionFilter(
          type: TransactionType.expense,
          fromDate: month.startDate,
          toDate: today,
        ),
        limit: 500,
      );
});

/// Ranked spending and savings insights for the current month (up to 5).
final insightsProvider = Provider<AsyncValue<List<Insight>>>((ref) {
  final today = ref.watch(todayProvider);
  final month = ref.watch(currentMonthProvider);

  final budgetsAsync = ref.watch(budgetStatusProvider(month));
  final currentSpendAsync = ref.watch(_currentPeriodCategorySpendProvider);
  final previousSpendAsync = ref.watch(_previousPeriodCategorySpendProvider);
  final currentDailyAsync = ref.watch(dailyTotalsProvider(month));
  final previousDailyAsync = ref.watch(dailyTotalsProvider(month.previous));
  final expensesAsync = ref.watch(_monthExpensesProvider);
  final goalsAsync = ref.watch(goalsProvider);
  final subsAsync = ref.watch(subscriptionsSummaryProvider);

  final deps = <AsyncValue<Object?>>[
    budgetsAsync,
    currentSpendAsync,
    previousSpendAsync,
    currentDailyAsync,
    previousDailyAsync,
    expensesAsync,
    goalsAsync,
    subsAsync,
  ];
  for (final dep in deps) {
    if (dep case AsyncError(:final error, :final stackTrace)) {
      return AsyncValue.error(error, stackTrace);
    }
  }
  if (deps.any((d) => !d.hasValue)) {
    return const AsyncValue.loading();
  }

  final budgets = budgetsAsync.requireValue;
  final summary = BudgetSummary(budgets);
  final expenses = expensesAsync.requireValue;

  BiggestExpenseInfo? biggest;
  for (final entry in expenses) {
    if (biggest == null || entry.amountMinor > biggest.amountMinor) {
      biggest = BiggestExpenseInfo(
        title: entry.title,
        amountMinor: entry.amountMinor,
        categoryId: entry.categoryId,
      );
    }
  }

  final expenseDays = <String>{
    for (final e in currentDailyAsync.requireValue.entries)
      if (e.value.expenseMinor > 0) e.key,
    for (final e in previousDailyAsync.requireValue.entries)
      if (e.value.expenseMinor > 0) e.key,
  };

  final input = InsightInput(
    today: today,
    dayOfMonth: LocalDate.parse(today).day,
    daysInMonth: month.dayCount,
    monthSpentMinor: summary.totalSpentMinor,
    totalBudgetLimitMinor: summary.totalLimitMinor,
    currentCategorySpend: currentSpendAsync.requireValue,
    previousCategorySpend: previousSpendAsync.requireValue,
    biggestExpense: biggest,
    expenseDays: expenseDays,
    subscriptionsMonthlyMinor: subsAsync.requireValue.monthlyTotalMinor,
    goals: goalsAsync.requireValue,
  );
  return AsyncValue.data(InsightEngine.compute(input));
});
