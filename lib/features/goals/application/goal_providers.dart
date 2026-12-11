import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/goals/data/drift_goal_repository.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Savings goal storage.
final goalRepositoryProvider = Provider<GoalRepository>(
  (ref) => DriftGoalRepository(ref.watch(appDatabaseProvider)),
);

/// Non-archived savings goals.
final goalsProvider = StreamProvider<List<Goal>>(
  (ref) => ref.watch(goalRepositoryProvider).watchGoals(),
);

/// All savings goals including archived ones.
final allGoalsProvider = StreamProvider<List<Goal>>(
  (ref) => ref.watch(goalRepositoryProvider).watchGoals(includeArchived: true),
);

/// One savings goal by id; `null` when it does not exist.
final goalProvider = StreamProvider.autoDispose.family<Goal?, String>(
  (ref, id) => ref.watch(goalRepositoryProvider).watchGoal(id),
);

/// Contributions for one goal, newest first.
final goalContributionsProvider = StreamProvider.autoDispose
    .family<List<GoalContribution>, String>(
      (ref, goalId) =>
          ref.watch(goalRepositoryProvider).watchContributions(goalId),
    );

/// Combined saved, target and status counts across non-archived goals.
final goalsSummaryProvider = Provider<AsyncValue<GoalsSummary>>((ref) {
  return ref.watch(goalsProvider).whenData((goals) {
    var saved = 0;
    var target = 0;
    var active = 0;
    var completed = 0;
    for (final goal in goals) {
      saved += goal.savedMinor;
      target += goal.targetMinor;
      if (goal.isCompleted) {
        completed++;
      } else {
        active++;
      }
    }
    return GoalsSummary(
      savedMinor: saved,
      targetMinor: target,
      activeCount: active,
      completedCount: completed,
    );
  });
});
