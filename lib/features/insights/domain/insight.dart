import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';

/// Category of a generated spending or savings insight.
enum InsightKind {
  /// A category's spending is notably higher than the same period last month.
  categoryUp,

  /// A category's spending is notably lower than the same period last month.
  categoryDown,

  /// Current pace projects spending above the total monthly budget.
  projectedOverBudget,

  /// Current pace projects spending below the total monthly budget.
  projectedUnderBudget,

  /// Single largest expense recorded this month.
  biggestExpense,

  /// Consecutive days without spending, ending today or yesterday.
  noSpendStreak,

  /// Recurring expenses make up a sizeable share of monthly spending.
  subscriptionsShare,

  /// An active goal with a target date is falling behind schedule.
  goalBehind,

  /// An active goal with a target date is making steady progress.
  goalOnTrack,
}

/// Visual tone for rendering an [Insight] card.
enum InsightTone {
  /// Good news (under budget, savings progress, streak).
  positive,

  /// Informational observation.
  neutral,

  /// Needs attention (overspending, rising category, goal behind).
  warning,
}

/// Summary of the largest single expense in the current month.
class BiggestExpenseInfo {
  /// Creates a summary.
  const BiggestExpenseInfo({
    required this.title,
    required this.amountMinor,
    this.categoryId,
  });

  /// Merchant or category label.
  final String title;

  /// Amount in minor units.
  final int amountMinor;

  /// Optional category id for navigation or filtering.
  final String? categoryId;
}

/// One generated insight card.
///
/// Amounts are formatted lazily via [message] so privacy mode (`hideAmounts`)
/// masks figures without recomputing the engine.
class Insight {
  /// Creates an insight.
  const Insight({
    required this.kind,
    required this.tone,
    required this.title,
    required this._messageBuilder,
    this.categoryId,
  });

  /// Kind of insight.
  final InsightKind kind;

  /// Tone for icon and accent colour.
  final InsightTone tone;

  /// Short headline without money amounts.
  final String title;

  final String Function(MoneyFormatter) _messageBuilder;

  /// Optional related category id.
  final String? categoryId;

  /// Formats the body copy using [money] (masks amounts in privacy mode).
  String message(MoneyFormatter money) => _messageBuilder(money);
}

/// Plain-value inputs consumed by [InsightEngine.compute].
class InsightInput {
  /// Creates an input bundle.
  const InsightInput({
    required this.today,
    required this.dayOfMonth,
    required this.daysInMonth,
    this.monthSpentMinor = 0,
    this.totalBudgetLimitMinor = 0,
    this.currentCategorySpend = const [],
    this.previousCategorySpend = const [],
    this.biggestExpense,
    this.expenseDays = const {},
    this.subscriptionsMonthlyMinor = 0,
    this.goals = const [],
  });

  /// Today's date, `YYYY-MM-DD`.
  final String today;

  /// Day number in the current month (1-31).
  final int dayOfMonth;

  /// Total calendar days in the current month (28-31).
  final int daysInMonth;

  /// Total expenses so far this month, in minor units.
  final int monthSpentMinor;

  /// Sum of monthly budget limits across budgeted categories, in minor units.
  final int totalBudgetLimitMinor;

  /// Per-category expenses from the 1st through today.
  final List<CategorySpend> currentCategorySpend;

  /// Per-category expenses from the 1st through the same day last month.
  final List<CategorySpend> previousCategorySpend;

  /// Largest single expense this month, if any.
  final BiggestExpenseInfo? biggestExpense;

  /// Dates (`YYYY-MM-DD`) with expenses > 0 in this and the previous month.
  final Set<String> expenseDays;

  /// Monthly-equivalent total of active expense recurring rules.
  final int subscriptionsMonthlyMinor;

  /// Active (non-archived) savings goals.
  final List<Goal> goals;
}

/// Pure rules engine that ranks up to [maxInsights] actionable insights.
abstract final class InsightEngine {
  /// Maximum insights returned by [compute].
  static const int maxInsights = 5;

  /// Minimum absolute minor-unit change for category up/down insights.
  static const int minCategoryDiffMinor = 1000;

  /// Minimum relative percent change for category up/down insights.
  static const int minCategoryChangePercent = 20;

  /// Earliest day of the month to show a month-end budget projection.
  static const int minProjectionDay = 3;

  /// Minimum subscription share of month spending (percent).
  static const int minSubscriptionSharePercent = 10;

  /// Minimum consecutive days for a no-spend streak insight.
  static const int minNoSpendStreakDays = 2;

  /// Computes ranked insights from [input], returning at most [maxInsights].
  static List<Insight> compute(InsightInput input) {
    final ranked = <(int, Insight)>[];

    final projection = _budgetProjection(input);
    if (projection != null) ranked.add(projection);

    ranked
      ..addAll(_categoryDeltas(input))
      ..addAll(_goalInsights(input));

    final subs = _subscriptionsShare(input);
    if (subs != null) ranked.add(subs);

    final streak = _noSpendStreak(input);
    if (streak != null) ranked.add(streak);

    final biggest = _biggestExpense(input);
    if (biggest != null) ranked.add(biggest);

    ranked.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final item in ranked.take(maxInsights)) item.$2];
  }

  static (int, Insight)? _budgetProjection(InsightInput input) {
    if (input.dayOfMonth < minProjectionDay ||
        input.totalBudgetLimitMinor <= 0 ||
        input.monthSpentMinor <= 0) {
      return null;
    }
    final projectedMinor =
        input.monthSpentMinor * input.daysInMonth ~/ input.dayOfMonth;
    if (projectedMinor > input.totalBudgetLimitMinor) {
      final overBy = projectedMinor - input.totalBudgetLimitMinor;
      return (
        10,
        Insight(
          kind: InsightKind.projectedOverBudget,
          tone: InsightTone.warning,
          title: 'On track to overspend',
          messageBuilder: (money) =>
              'At this pace you will spend ${money.formatWhole(projectedMinor)}, '
              '${money.formatWhole(overBy)} over your monthly budget.',
        ),
      );
    }
    if (projectedMinor < input.totalBudgetLimitMinor) {
      final underBy = input.totalBudgetLimitMinor - projectedMinor;
      return (
        50,
        Insight(
          kind: InsightKind.projectedUnderBudget,
          tone: InsightTone.positive,
          title: 'On track for your budget',
          messageBuilder: (money) =>
              'At this pace you will finish ${money.formatWhole(underBy)} '
              'under your monthly budget.',
        ),
      );
    }
    return null;
  }

  static List<(int, Insight)> _categoryDeltas(InsightInput input) {
    final currentById = {
      for (final c in input.currentCategorySpend) c.categoryId: c,
    };
    final previousById = {
      for (final c in input.previousCategorySpend) c.categoryId: c,
    };
    final ids = {...currentById.keys, ...previousById.keys};

    ({String id, String name, int current, int diff, int pct})? topUp;
    ({String id, String name, int current, int absDiff, int pct})? topDown;

    for (final id in ids) {
      final prev = previousById[id]?.spentMinor ?? 0;
      if (prev <= 0) continue;
      final curr = currentById[id]?.spentMinor ?? 0;
      final diff = curr - prev;
      final absDiff = diff.abs();
      if (absDiff < minCategoryDiffMinor) continue;
      if (absDiff * 100 < prev * minCategoryChangePercent) continue;

      final pct = (absDiff * 100 + prev ~/ 2) ~/ prev;
      final name = currentById[id]?.name ?? previousById[id]!.name;

      if (diff > 0) {
        if (topUp == null || diff > topUp.diff) {
          topUp = (id: id, name: name, current: curr, diff: diff, pct: pct);
        }
      } else if (diff < 0) {
        if (topDown == null || absDiff > topDown.absDiff) {
          topDown = (
            id: id,
            name: name,
            current: curr,
            absDiff: absDiff,
            pct: pct,
          );
        }
      }
    }

    final results = <(int, Insight)>[];
    if (topUp != null) {
      final u = topUp;
      results.add((
        30,
        Insight(
          kind: InsightKind.categoryUp,
          tone: InsightTone.warning,
          title: '${u.name} is up ${u.pct}%',
          categoryId: u.id,
          messageBuilder: (money) =>
              'You spent ${money.format(u.current)} on ${u.name} so far, '
              'up ${money.format(u.diff)} from the same period last month.',
        ),
      ));
    }
    if (topDown != null) {
      final d = topDown;
      results.add((
        60,
        Insight(
          kind: InsightKind.categoryDown,
          tone: InsightTone.positive,
          title: '${d.name} is down ${d.pct}%',
          categoryId: d.id,
          messageBuilder: (money) =>
              'You spent ${money.format(d.current)} on ${d.name} so far, '
              'down ${money.format(d.absDiff)} from the same period last month.',
        ),
      ));
    }
    return results;
  }

  static (int, Insight)? _subscriptionsShare(InsightInput input) {
    final subs = input.subscriptionsMonthlyMinor;
    final spent = input.monthSpentMinor;
    if (subs <= 0 || spent <= 0) return null;
    if (subs * 100 < spent * minSubscriptionSharePercent) return null;

    final rawPct = (subs * 100 + spent ~/ 2) ~/ spent;
    final tone = rawPct >= 30 ? InsightTone.warning : InsightTone.neutral;
    return (
      40,
      Insight(
        kind: InsightKind.subscriptionsShare,
        tone: tone,
        title: 'Subscriptions share',
        messageBuilder: (money) => rawPct <= 100
            ? 'Recurring bills make up $rawPct% of this month\'s spending '
                  '(${money.format(subs)}/mo).'
            : 'Recurring bills total ${money.format(subs)} per month.',
      ),
    );
  }

  static (int, Insight)? _noSpendStreak(InsightInput input) {
    if (input.expenseDays.isEmpty) return null;
    final anchor = input.expenseDays.contains(input.today)
        ? LocalDate.addDays(input.today, -1)
        : input.today;

    var hasEarlierExpense = false;
    for (final day in input.expenseDays) {
      if (day.compareTo(anchor) < 0) {
        hasEarlierExpense = true;
        break;
      }
    }
    if (!hasEarlierExpense) return null;

    var streak = 0;
    var cursor = anchor;
    while (streak < 60 && !input.expenseDays.contains(cursor)) {
      streak++;
      cursor = LocalDate.addDays(cursor, -1);
    }
    if (streak < minNoSpendStreakDays) return null;

    final endedYesterday = anchor != input.today;
    return (
      70,
      Insight(
        kind: InsightKind.noSpendStreak,
        tone: InsightTone.positive,
        title: '$streak-day no-spend streak',
        messageBuilder: (_) => endedYesterday
            ? 'You had a $streak-day streak without spending ending yesterday.'
            : 'You have gone $streak days in a row without spending.',
      ),
    );
  }

  static List<(int, Insight)> _goalInsights(InsightInput input) {
    final todayDate = LocalDate.parse(input.today);
    final todayUtc = DateTime.utc(
      todayDate.year,
      todayDate.month,
      todayDate.day,
    );

    Goal? mostUrgentBehind;
    int? urgentDaysLeft;
    Goal? bestOnTrack;

    for (final goal in input.goals) {
      if (goal.isArchived || goal.isCompleted || goal.targetDate == null) {
        continue;
      }
      final target = LocalDate.parse(goal.targetDate!);
      final targetUtc = DateTime.utc(target.year, target.month, target.day);
      final daysLeft = targetUtc.difference(todayUtc).inDays;

      final isBehind =
          daysLeft <= 0 ||
          (daysLeft <= 30 && goal.savedMinor * 100 < goal.targetMinor * 80) ||
          (daysLeft <= 60 && goal.savedMinor * 100 < goal.targetMinor * 50);

      if (isBehind) {
        if (mostUrgentBehind == null || daysLeft < urgentDaysLeft!) {
          mostUrgentBehind = goal;
          urgentDaysLeft = daysLeft;
        }
      } else if (goal.savedMinor > 0) {
        if (bestOnTrack == null || goal.percent > bestOnTrack.percent) {
          bestOnTrack = goal;
        }
      }
    }

    final results = <(int, Insight)>[];
    if (mostUrgentBehind != null) {
      final goal = mostUrgentBehind;
      final needed =
          goal.perMonthNeededMinor(input.today) ?? goal.remainingMinor;
      results.add((
        20,
        Insight(
          kind: InsightKind.goalBehind,
          tone: InsightTone.warning,
          title: '${goal.name} is behind schedule',
          messageBuilder: (money) =>
              'Save ${money.formatWhole(needed)} per month to reach '
              '${goal.name} on time.',
        ),
      ));
    }
    if (bestOnTrack != null) {
      final goal = bestOnTrack;
      results.add((
        80,
        Insight(
          kind: InsightKind.goalOnTrack,
          tone: InsightTone.positive,
          title: '${goal.name} is on track',
          messageBuilder: (money) =>
              '${goal.percent}% saved — '
              '${money.formatWhole(goal.remainingMinor)} left to reach your goal.',
        ),
      ));
    }
    return results;
  }

  static (int, Insight)? _biggestExpense(InsightInput input) {
    final biggest = input.biggestExpense;
    if (biggest == null || biggest.amountMinor <= 0) return null;
    return (
      90,
      Insight(
        kind: InsightKind.biggestExpense,
        tone: InsightTone.neutral,
        title: 'Biggest expense this month',
        categoryId: biggest.categoryId,
        messageBuilder: (money) =>
            '${biggest.title} was your largest expense at '
            '${money.format(biggest.amountMinor)}.',
      ),
    );
  }
}
