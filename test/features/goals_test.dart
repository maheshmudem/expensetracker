import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/goals/application/goal_providers.dart';
import 'package:expensetracker/features/goals/data/drift_goal_repository.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

void main() {
  group('Goal domain', () {
    test('progress, percent, remaining and perMonthNeededMinor', () {
      const goal = Goal(
        id: 'g1',
        name: 'Emergency Fund',
        targetMinor: 100000,
        targetDate: '2026-09-30',
        iconKey: 'savings',
        colorArgb: 0xFF2E7D32,
        savedMinor: 25000,
        isCompleted: false,
        isArchived: false,
      );
      expect(goal.progress, 0.25);
      expect(goal.percent, 25);
      expect(goal.remainingMinor, 75000);
      expect(goal.color.toARGB32(), 0xFF2E7D32);
      // Jul, Aug, Sep = 3 months -> ceil(75000 / 3) = 25000.
      expect(goal.perMonthNeededMinor('2026-07-26'), 25000);
      // Same month = 1 month -> full remaining.
      expect(goal.perMonthNeededMinor('2026-09-15'), 75000);
      // Past target date -> full remaining.
      expect(goal.perMonthNeededMinor('2026-11-01'), 75000);

      // Rounding up (ceil) check: 1000 across 3 months = 334.
      const ceilGoal = Goal(
        id: 'g2',
        name: 'Trip',
        targetMinor: 1000,
        targetDate: '2026-09-01',
        iconKey: 'flight',
        colorArgb: 0xFF2E7D32,
        savedMinor: 0,
        isCompleted: false,
        isArchived: false,
      );
      expect(ceilGoal.perMonthNeededMinor('2026-07-26'), 334);

      // No target date or completed returns null.
      const noDate = Goal(
        id: 'g3',
        name: 'Anytime',
        targetMinor: 1000,
        iconKey: 'savings',
        colorArgb: 0xFF2E7D32,
        savedMinor: 200,
        isCompleted: false,
        isArchived: false,
      );
      expect(noDate.perMonthNeededMinor('2026-07-26'), isNull);

      const done = Goal(
        id: 'g4',
        name: 'Done',
        targetMinor: 1000,
        targetDate: '2026-12-31',
        iconKey: 'savings',
        colorArgb: 0xFF2E7D32,
        savedMinor: 1500,
        isCompleted: true,
        isArchived: false,
      );
      expect(done.progress, 1.0);
      expect(done.percent, 100);
      expect(done.remainingMinor, 0);
      expect(done.perMonthNeededMinor('2026-07-26'), isNull);
    });

    test('GoalDraft validation and GoalsSummary progress', () {
      expect(
        goalDraft('   ').validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'name'),
      );
      expect(
        goalDraft('x' * 41).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'name'),
      );
      expect(
        goalDraft('Bike', targetMinor: 0).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'target'),
      );
      expect(
        goalDraft('Bike', targetDate: '2026-02-30').validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'targetDate'),
      );
      expect(
        goalDraft('Bike', iconKey: '  ').validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'icon'),
      );
      expect(goalDraft('Bike', targetDate: '2026-12-31').validate(), isNull);

      const emptySummary = GoalsSummary(
        savedMinor: 0,
        targetMinor: 0,
        activeCount: 0,
        completedCount: 0,
      );
      expect(emptySummary.progress, 0.0);
      const halfSummary = GoalsSummary(
        savedMinor: 500,
        targetMinor: 1000,
        activeCount: 1,
        completedCount: 0,
      );
      expect(halfSummary.progress, 0.5);
    });
  });

  group('DriftGoalRepository', () {
    late AppDatabase db;
    late DriftGoalRepository repo;

    setUp(() {
      db = newTestDatabase();
      repo = DriftGoalRepository(db);
    });
    tearDown(() => db.close());

    Future<T> atTestNow<T>(Future<T> Function() body) =>
        withClock(testClock, body);

    test(
      'contributions update saved, complete on target, block over-withdrawal and reopen',
      () async {
        await atTestNow(() async {
          final id = (await repo.create(
            goalDraft('Vacation', targetMinor: 50000, targetDate: '2026-12-31'),
          )).valueOrNull!;

          // Cannot withdraw more than saved.
          final overWithdraw = await repo.addContribution(
            id,
            amountMinor: -100,
            localDate: '2026-07-26',
          );
          expect(overWithdraw.failureOrNull, isA<ValidationFailure>());

          // Invalid inputs rejected.
          expect(
            (await repo.addContribution(
              id,
              amountMinor: 0,
              localDate: '2026-07-26',
            )).failureOrNull,
            isA<ValidationFailure>(),
          );
          expect(
            (await repo.addContribution(
              id,
              amountMinor: 100,
              localDate: '2026-99-99',
            )).failureOrNull,
            isA<ValidationFailure>(),
          );
          expect(
            (await repo.addContribution(
              id,
              amountMinor: 100,
              localDate: '2026-07-26',
              note: 'a' * 201,
            )).failureOrNull,
            isA<ValidationFailure>(),
          );

          // Deposit below target -> returns false.
          final r1 = await repo.addContribution(
            id,
            amountMinor: 30000,
            localDate: '2026-07-20',
            note: 'Bonus',
          );
          expect(r1.valueOrNull, isFalse);

          // Deposit reaching target -> returns true and marks completed.
          final r2 = await repo.addContribution(
            id,
            amountMinor: 20000,
            localDate: '2026-07-26',
          );
          expect(r2.valueOrNull, isTrue);
          var goal = (await repo.watchGoal(id).first)!;
          expect(goal.savedMinor, 50000);
          expect(goal.isCompleted, isTrue);

          // Additional deposit on already-completed goal returns false.
          final r3 = await repo.addContribution(
            id,
            amountMinor: 5000,
            localDate: '2026-07-26',
          );
          expect(r3.valueOrNull, isFalse);

          // Withdrawal drops saved below target -> reopens goal.
          final w1 = await repo.addContribution(
            id,
            amountMinor: -10000,
            localDate: '2026-07-26',
            note: 'Car repair',
          );
          expect(w1.valueOrNull, isFalse);
          goal = (await repo.watchGoal(id).first)!;
          expect(goal.savedMinor, 45000);
          expect(goal.isCompleted, isFalse);

          final contributions = await repo.watchContributions(id).first;
          expect(contributions, hasLength(4));
          expect(contributions.any((c) => c.isWithdrawal), isTrue);

          // Deleting the withdrawal brings saved back to 55000 and re-completes.
          final withdrawal = contributions.firstWhere((c) => c.isWithdrawal);
          expect((await repo.deleteContribution(withdrawal.id)).isOk, isTrue);
          goal = (await repo.watchGoal(id).first)!;
          expect(goal.savedMinor, 55000);
          expect(goal.isCompleted, isTrue);

          // Deleting the 30000 deposit drops saved to 25000 and reopens.
          final deposit30k = contributions.firstWhere(
            (c) => c.amountMinor == 30000,
          );
          expect((await repo.deleteContribution(deposit30k.id)).isOk, isTrue);
          goal = (await repo.watchGoal(id).first)!;
          expect(goal.savedMinor, 25000);
          expect(goal.isCompleted, isFalse);
        });
      },
    );

    test(
      'update adjusts completion, archive filters, delete cascades',
      () async {
        await atTestNow(() async {
          final id = (await repo.create(
            goalDraft('Laptop', targetMinor: 100000),
          )).valueOrNull!;
          await repo.addContribution(
            id,
            amountMinor: 60000,
            localDate: '2026-07-26',
          );

          // Lowering target to 50000 completes the goal.
          expect(
            (await repo.update(
              id,
              goalDraft('Laptop', targetMinor: 50000),
            )).isOk,
            isTrue,
          );
          expect((await repo.watchGoal(id).first)!.isCompleted, isTrue);

          // Raising target back to 100000 clears completed.
          expect(
            (await repo.update(
              id,
              goalDraft('Laptop Pro', targetMinor: 100000),
            )).isOk,
            isTrue,
          );
          expect((await repo.watchGoal(id).first)!.isCompleted, isFalse);

          // Archive hides from default watchGoals.
          expect((await repo.setArchived(id, archived: true)).isOk, isTrue);
          expect(await repo.watchGoals().first, isEmpty);
          expect(
            await repo.watchGoals(includeArchived: true).first,
            hasLength(1),
          );

          // Delete removes goal and cascades contributions.
          expect((await repo.delete(id)).isOk, isTrue);
          expect(await repo.watchGoal(id).first, isNull);
          expect(await db.select(db.goalContributions).get(), isEmpty);

          // NotFound checks.
          expect(
            (await repo.update('missing', goalDraft('X'))).failureOrNull,
            isA<NotFoundFailure>(),
          );
          expect(
            (await repo.setArchived('missing', archived: true)).failureOrNull,
            isA<NotFoundFailure>(),
          );
          expect(
            (await repo.delete('missing')).failureOrNull,
            isA<NotFoundFailure>(),
          );
          expect(
            (await repo.deleteContribution('missing')).failureOrNull,
            isA<NotFoundFailure>(),
          );
        });
      },
    );

    test('providers compute goalsSummaryProvider accurately', () async {
      await atTestNow(() async {
        final g1 = (await repo.create(
          goalDraft('Active', targetMinor: 10000),
        )).valueOrNull!;
        final g2 = (await repo.create(
          goalDraft('Completed', targetMinor: 5000),
        )).valueOrNull!;
        final g3 = (await repo.create(
          goalDraft('Archived', targetMinor: 99999),
        )).valueOrNull!;
        await repo.addContribution(
          g1,
          amountMinor: 4000,
          localDate: '2026-07-26',
        );
        await repo.addContribution(
          g2,
          amountMinor: 5000,
          localDate: '2026-07-26',
        );
        await repo.setArchived(g3, archived: true);

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        await firstAsyncData(container, goalsProvider);
        final summary = container.read(goalsSummaryProvider).requireValue;
        expect(summary.savedMinor, 9000);
        expect(summary.targetMinor, 15000);
        expect(summary.activeCount, 1);
        expect(summary.completedCount, 1);

        expect(await firstAsyncData(container, allGoalsProvider), hasLength(3));
        expect(
          (await firstAsyncData(container, goalProvider(g1)))!.name,
          'Active',
        );
        expect(
          await firstAsyncData(container, goalContributionsProvider(g1)),
          hasLength(1),
        );
      });
    });
  });
}
