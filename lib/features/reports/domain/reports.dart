import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';

/// Total balance on one day.
class BalancePoint {
  /// Creates a point.
  const BalancePoint(this.day, this.balanceMinor);

  /// `YYYY-MM-DD`.
  final String day;

  /// Sum of all account balances at the end of [day], in minor units.
  final int balanceMinor;
}

/// Total balance over the last days, for the Home header and chart.
class BalanceTrend {
  /// Creates a trend from its starting balance and daily points.
  const BalanceTrend({required this.baseMinor, required this.points});

  /// Balance just before the first point.
  final int baseMinor;

  /// One point per day, oldest first; never empty.
  final List<BalancePoint> points;

  /// Balance today.
  int get currentMinor => points.last.balanceMinor;

  /// Change over the period, in minor units.
  int get changeMinor => currentMinor - baseMinor;

  /// Change over the period in percent, or `null` when it started at zero.
  double? get changePercent =>
      baseMinor == 0 ? null : changeMinor * 100 / baseMinor.abs();
}

/// Expenses per week bucket for a month and the month before it.
///
/// Buckets: W1 = days 1-7, W2 = 8-14, W3 = 15-21, W4 = 22 to month end.
class WeeklySpend {
  /// Creates the comparison; both lists have four entries.
  const WeeklySpend({
    required this.month,
    required this.current,
    required this.previous,
  });

  /// The selected month.
  final YearMonth month;

  /// Minor units spent in W1..W4 of [month].
  final List<int> current;

  /// Minor units spent in W1..W4 of the previous month.
  final List<int> previous;

  /// Total spent in [month].
  int get currentTotal => current.fold(0, (a, b) => a + b);

  /// Total spent in the previous month.
  int get previousTotal => previous.fold(0, (a, b) => a + b);

  /// Change versus the previous month in percent; `null` if that was zero.
  double? get changePercent => previousTotal == 0
      ? null
      : (currentTotal - previousTotal) * 100 / previousTotal;
}

/// Income and expense totals of one month.
class CashflowMonth {
  /// Creates a month of cashflow.
  const CashflowMonth({
    required this.month,
    required this.incomeMinor,
    required this.expenseMinor,
  });

  /// The month.
  final YearMonth month;

  /// Income in minor units.
  final int incomeMinor;

  /// Expenses in minor units.
  final int expenseMinor;

  /// Income minus expenses.
  int get netMinor => incomeMinor - expenseMinor;
}

/// Net worth split by account type.
class AssetTotals {
  /// Creates totals from a per-type map; missing types count as zero.
  const AssetTotals(this._byType);

  final Map<AccountType, int> _byType;

  /// Balance of all accounts of [type], in minor units.
  int of(AccountType type) => _byType[type] ?? 0;

  /// Sum over all types.
  int get totalMinor => _byType.values.fold(0, (a, b) => a + b);
}

/// Figures shown on the Profile screen for the current month.
class ProfileStats {
  /// Creates the stats.
  const ProfileStats({
    required this.month,
    required this.spentMinor,
    required this.incomeMinor,
    required this.transactionCount,
    required this.dayOfMonth,
  });

  /// Current month.
  final YearMonth month;

  /// Expenses this month.
  final int spentMinor;

  /// Income this month.
  final int incomeMinor;

  /// Number of transactions ever recorded.
  final int transactionCount;

  /// Today's day number, the divisor for [averagePerDayMinor].
  final int dayOfMonth;

  /// Average daily spending so far this month, rounded half up.
  int get averagePerDayMinor =>
      dayOfMonth <= 0 ? 0 : (spentMinor + dayOfMonth ~/ 2) ~/ dayOfMonth;

  /// Income minus expenses this month.
  int get savedMinor => incomeMinor - spentMinor;
}

/// Expense and income totals of one calendar day (calendar heat map).
class DayTotals {
  /// Creates daily totals.
  const DayTotals({required this.expenseMinor, required this.incomeMinor});

  /// Expenses on this day, in minor units.
  final int expenseMinor;

  /// Income on this day, in minor units.
  final int incomeMinor;

  /// Income minus expenses.
  int get netMinor => incomeMinor - expenseMinor;

  @override
  bool operator ==(Object other) =>
      other is DayTotals &&
      other.expenseMinor == expenseMinor &&
      other.incomeMinor == incomeMinor;

  @override
  int get hashCode => Object.hash(expenseMinor, incomeMinor);
}

/// Expenses grouped by category over a date range (for insights).
class CategorySpend {
  /// Creates a category spend entry.
  const CategorySpend({
    required this.categoryId,
    required this.name,
    required this.spentMinor,
  });

  /// Primary key of the category.
  final String categoryId;

  /// Category name.
  final String name;

  /// Total expenses in the range, in minor units.
  final int spentMinor;

  @override
  bool operator ==(Object other) =>
      other is CategorySpend &&
      other.categoryId == categoryId &&
      other.name == name &&
      other.spentMinor == spentMinor;

  @override
  int get hashCode => Object.hash(categoryId, name, spentMinor);
}

/// Computed figures for Home, Reports and Profile.
abstract interface class ReportsRepository {
  /// Total balance for each of the [days] days ending on [today].
  Stream<BalanceTrend> watchBalanceTrend(String today, {int days = 14});

  /// Weekly expenses of [month] versus the month before.
  Stream<WeeklySpend> watchWeeklySpend(YearMonth month);

  /// Income and expenses for [months] months ending with [month].
  Stream<List<CashflowMonth>> watchCashflow(YearMonth month, {int months = 6});

  /// Net worth by account type.
  Stream<AssetTotals> watchAssets();

  /// Profile figures for the month containing [today].
  Stream<ProfileStats> watchProfileStats(String today);

  /// Expense and income per day (`YYYY-MM-DD`) in [month].
  Stream<Map<String, DayTotals>> watchDailyTotals(YearMonth month);

  /// Total expenses on a single calendar day (`YYYY-MM-DD`).
  Stream<int> watchDayExpense(String day);

  /// Expenses grouped by category in `[fromDate, toDateExclusive)`.
  Stream<List<CategorySpend>> watchCategorySpendBetween(
    String fromDate,
    String toDateExclusive,
  );
}
