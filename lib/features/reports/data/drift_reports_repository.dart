import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';

/// [ReportsRepository] on the local database. Every figure is computed in
/// SQL from transactions; nothing is cached or stored.
class DriftReportsRepository implements ReportsRepository {
  /// Creates the repository.
  DriftReportsRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<BalanceTrend> watchBalanceTrend(String today, {int days = 14}) {
    final first = LocalDate.addDays(today, -(days - 1));
    return _db.dailyMovements(fromDate: first, toDate: today).watch().asyncMap((
      rows,
    ) async {
      final base = await _db.balanceBefore(date: first).getSingle();
      final deltas = {for (final row in rows) row.day: row.deltaMinor ?? 0};
      var running = base;
      final points = <BalancePoint>[];
      for (final day in LocalDate.range(first, today)) {
        running += deltas[day] ?? 0;
        points.add(BalancePoint(day, running));
      }
      return BalanceTrend(baseMinor: base, points: points);
    });
  }

  @override
  Stream<WeeklySpend> watchWeeklySpend(YearMonth month) {
    final previous = month.previous;
    return _db
        .weeklySpend(
          fromDate: previous.startDate,
          toDateExclusive: month.endDateExclusive,
        )
        .watch()
        .map((rows) {
          final current = List<int>.filled(4, 0);
          final before = List<int>.filled(4, 0);
          for (final row in rows) {
            final week = (row.weekNo ?? 1).clamp(1, 4) - 1;
            final target = row.ym == month.key ? current : before;
            target[week] += row.spentMinor ?? 0;
          }
          return WeeklySpend(month: month, current: current, previous: before);
        });
  }

  @override
  Stream<List<CashflowMonth>> watchCashflow(YearMonth month, {int months = 6}) {
    final first = month.addMonths(-(months - 1));
    return _db
        .monthlyCashflow(
          fromDate: first.startDate,
          toDateExclusive: month.endDateExclusive,
        )
        .watch()
        .map((rows) {
          final byMonth = {for (final row in rows) row.ym: row};
          return [
            for (var i = 0; i < months; i++)
              () {
                final ym = first.addMonths(i);
                final row = byMonth[ym.key];
                return CashflowMonth(
                  month: ym,
                  incomeMinor: row?.incomeMinor ?? 0,
                  expenseMinor: row?.expenseMinor ?? 0,
                );
              }(),
          ];
        });
  }

  @override
  Stream<AssetTotals> watchAssets() {
    return _db.assetsByType().watch().map(
      (rows) => AssetTotals({
        for (final row in rows)
          AccountType.parse(row.type): row.balanceMinor ?? 0,
      }),
    );
  }

  @override
  Stream<ProfileStats> watchProfileStats(String today) {
    final month = YearMonth.parse(today);
    Future<int> total(String type) => _db
        .totalByType(
          type: type,
          fromDate: month.startDate,
          toDateExclusive: month.endDateExclusive,
        )
        .getSingle();

    return _db.transactionCount().watch().asyncMap((rows) async {
      return ProfileStats(
        month: month,
        spentMinor: await total('expense'),
        incomeMinor: await total('income'),
        transactionCount: rows.isEmpty ? 0 : rows.first,
        dayOfMonth: LocalDate.parse(today).day,
      );
    });
  }

  @override
  Stream<Map<String, DayTotals>> watchDailyTotals(YearMonth month) {
    return _db
        .dailyTotals(
          fromDate: month.startDate,
          toDateExclusive: month.endDateExclusive,
        )
        .watch()
        .map(
          (rows) => {
            for (final row in rows)
              row.day: DayTotals(
                expenseMinor: row.expenseMinor ?? 0,
                incomeMinor: row.incomeMinor ?? 0,
              ),
          },
        );
  }

  @override
  Stream<int> watchDayExpense(String day) {
    return _db
        .totalByType(
          type: 'expense',
          fromDate: day,
          toDateExclusive: LocalDate.addDays(day, 1),
        )
        .watchSingle();
  }

  @override
  Stream<List<CategorySpend>> watchCategorySpendBetween(
    String fromDate,
    String toDateExclusive,
  ) {
    return _db
        .categorySpendBetween(
          fromDate: fromDate,
          toDateExclusive: toDateExclusive,
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              CategorySpend(
                categoryId: row.categoryId,
                name: row.name,
                spentMinor: row.spentMinor ?? 0,
              ),
          ],
        );
  }
}
