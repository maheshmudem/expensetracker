import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Budget storage.
final budgetRepositoryProvider = Provider<BudgetRepository>(
  (ref) => DriftBudgetRepository(ref.watch(appDatabaseProvider)),
);

/// Spent versus limit of every expense category in a month.
///
/// Shared by Home, Budget, Reports and Profile so they always agree.
final budgetStatusProvider =
    StreamProvider.family<List<CategoryBudgetStatus>, YearMonth>(
      (ref, month) => ref.watch(budgetRepositoryProvider).watchStatus(month),
    );
