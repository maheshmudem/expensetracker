import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/categories/domain/category.dart';

/// Where spending stands against a category's monthly limit.
enum BudgetState {
  /// No limit set (or limit 0).
  noBudget,

  /// Below 80% of the limit.
  onTrack,

  /// At or above 80% but not over.
  nearLimit,

  /// Spent more than the limit.
  over,
}

/// Spending versus limit of one expense category in one month.
class CategoryBudgetStatus {
  /// Creates a status.
  const CategoryBudgetStatus({
    required this.category,
    required this.spentMinor,
    this.limitMinor,
  });

  /// Percentage of the limit from which a budget counts as "near limit".
  /// The single source of truth for every screen.
  static const int nearLimitPercent = 80;

  /// The expense category.
  final Category category;

  /// Expenses in the month, in minor units.
  final int spentMinor;

  /// Monthly limit in minor units; `null` or 0 means no budget.
  final int? limitMinor;

  /// Whether a limit greater than zero is set.
  bool get hasBudget => (limitMinor ?? 0) > 0;

  /// The limit, or 0 without a budget.
  int get limit => limitMinor ?? 0;

  /// Fraction spent, clamped to 0..1; 0 without a budget.
  double get progress => hasBudget ? (spentMinor / limit).clamp(0.0, 1.0) : 0.0;

  /// Whole percent spent, uncapped; 0 without a budget.
  int get percentUsed => hasBudget ? spentMinor * 100 ~/ limit : 0;

  /// Money left, never negative.
  int get remainingMinor =>
      hasBudget && limit > spentMinor ? limit - spentMinor : 0;

  /// Amount above the limit, never negative.
  int get overspentMinor =>
      hasBudget && spentMinor > limit ? spentMinor - limit : 0;

  /// Integer-only classification; see [nearLimitPercent].
  BudgetState get state {
    if (!hasBudget) return BudgetState.noBudget;
    if (spentMinor > limit) return BudgetState.over;
    if (spentMinor * 100 >= limit * nearLimitPercent) {
      return BudgetState.nearLimit;
    }
    return BudgetState.onTrack;
  }

  /// Whether spending exceeds the limit.
  bool get isOverBudget => state == BudgetState.over;

  /// Whether spending is close to, but not above, the limit.
  bool get isNearLimit => state == BudgetState.nearLimit;
}

/// Totals over all budgeted categories of one month.
class BudgetSummary {
  /// Computes the summary of [items].
  BudgetSummary(List<CategoryBudgetStatus> items)
    : totalLimitMinor = items.fold(0, (sum, i) => sum + i.limit),
      totalSpentMinor = items.fold(0, (sum, i) => sum + i.spentMinor),
      budgetedSpentMinor = items
          .where((i) => i.hasBudget)
          .fold(0, (sum, i) => sum + i.spentMinor),
      overspentMinor = items.fold(0, (sum, i) => sum + i.overspentMinor),
      overCount = items.where((i) => i.isOverBudget).length,
      nearCount = items.where((i) => i.isNearLimit).length,
      okCount = items.where((i) => !i.isOverBudget).length;

  /// Sum of all limits.
  final int totalLimitMinor;

  /// Spending across every category, budgeted or not.
  final int totalSpentMinor;

  /// Spending in categories that have a limit.
  final int budgetedSpentMinor;

  /// Sum of the amounts above each limit.
  final int overspentMinor;

  /// Number of categories over their limit.
  final int overCount;

  /// Number of categories near their limit.
  final int nearCount;

  /// Number of categories not over their limit.
  final int okCount;

  /// Unspent part of the total limit, never negative.
  int get remainingMinor => totalLimitMinor > budgetedSpentMinor
      ? totalLimitMinor - budgetedSpentMinor
      : 0;

  /// Fraction of the total limit spent, clamped to 0..1.
  double get progress => totalLimitMinor > 0
      ? (budgetedSpentMinor / totalLimitMinor).clamp(0.0, 1.0)
      : 0.0;

  /// Share of budgeted money that was not overspent, 0-100.
  ///
  /// `round(100 x (1 - total overspend / total limits))`, clamped.
  /// `null` when no budget is set, shown as "—".
  int? get score {
    if (totalLimitMinor <= 0) return null;
    final value = (100 * (totalLimitMinor - overspentMinor) / totalLimitMinor)
        .round();
    return value.clamp(0, 100);
  }
}

/// Reads and changes monthly budgets.
abstract interface class BudgetRepository {
  /// Spent versus limit for every expense category in [month].
  Stream<List<CategoryBudgetStatus>> watchStatus(YearMonth month);

  /// Sets the limit of a category from [month] onwards. Earlier months keep
  /// their limits; 0 removes the budget.
  Future<Result<void>> setLimit({
    required String categoryId,
    required YearMonth month,
    required int limitMinor,
  });
}
