import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/categories/domain/category.dart';

/// A notification-safe alert raised when a category crosses a budget threshold.
class BudgetAlert {
  /// Creates an alert.
  const BudgetAlert({required this.category, required this.state});

  /// Category that crossed the threshold.
  final Category category;

  /// New state (`nearLimit` or `over`).
  final BudgetState state;

  /// Notification-safe description without monetary figures.
  String get message => state == BudgetState.over
      ? '${category.name} is over budget'
      : '${category.name} is near its budget';

  @override
  bool operator ==(Object other) =>
      other is BudgetAlert &&
      other.category.id == category.id &&
      other.state == state;

  @override
  int get hashCode => Object.hash(category.id, state);
}

/// Pure comparison that detects upward budget threshold crossings.
abstract final class BudgetAlerts {
  /// Returns an alert for every category that moved **up** into
  /// [BudgetState.nearLimit] or [BudgetState.over] between [previous] and
  /// [current].
  static List<BudgetAlert> levelUps(
    List<CategoryBudgetStatus> previous,
    List<CategoryBudgetStatus> current,
  ) {
    final prevStateById = {
      for (final status in previous) status.category.id: status.state,
    };
    return [
      for (final status in current)
        if (_rank(status.state) >
            _rank(prevStateById[status.category.id] ?? BudgetState.noBudget))
          BudgetAlert(category: status.category, state: status.state),
    ];
  }

  static int _rank(BudgetState state) => switch (state) {
    BudgetState.noBudget || BudgetState.onTrack => 0,
    BudgetState.nearLimit => 1,
    BudgetState.over => 2,
  };
}
