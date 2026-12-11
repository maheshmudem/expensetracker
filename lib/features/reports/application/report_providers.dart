import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/reports/data/drift_reports_repository.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Computed figures.
final reportsRepositoryProvider = Provider<ReportsRepository>(
  (ref) => DriftReportsRepository(ref.watch(appDatabaseProvider)),
);

/// Total balance over the last 14 days (Home header and chart).
final balanceTrendProvider = StreamProvider<BalanceTrend>(
  (ref) => ref
      .watch(reportsRepositoryProvider)
      .watchBalanceTrend(ref.watch(todayProvider)),
);

/// Month selected on the Reports screen; starts at the current month.
final selectedReportMonthProvider =
    NotifierProvider<SelectedReportMonth, YearMonth>(SelectedReportMonth.new);

/// Holds the Reports month selection.
class SelectedReportMonth extends Notifier<YearMonth> {
  @override
  YearMonth build() => YearMonth.parse(ref.read(todayProvider));

  /// Selects [month].
  void select(YearMonth month) => state = month;
}

/// Weekly expenses of a month versus the month before.
final weeklySpendProvider = StreamProvider.family<WeeklySpend, YearMonth>(
  (ref, month) => ref.watch(reportsRepositoryProvider).watchWeeklySpend(month),
);

/// Six months of income and expenses ending with the given month.
final cashflowProvider = StreamProvider.family<List<CashflowMonth>, YearMonth>(
  (ref, month) => ref.watch(reportsRepositoryProvider).watchCashflow(month),
);

/// Net worth by account type.
final assetsProvider = StreamProvider<AssetTotals>(
  (ref) => ref.watch(reportsRepositoryProvider).watchAssets(),
);

/// Profile figures for the current month.
final profileStatsProvider = StreamProvider<ProfileStats>(
  (ref) => ref
      .watch(reportsRepositoryProvider)
      .watchProfileStats(ref.watch(todayProvider)),
);

/// Expense and income totals keyed by `YYYY-MM-DD` for one month.
final dailyTotalsProvider =
    StreamProvider.family<Map<String, DayTotals>, YearMonth>(
      (ref, month) =>
          ref.watch(reportsRepositoryProvider).watchDailyTotals(month),
    );

/// Total expenses recorded today, in minor units.
final todaySpendProvider = StreamProvider<int>(
  (ref) => ref
      .watch(reportsRepositoryProvider)
      .watchDayExpense(ref.watch(todayProvider)),
);
