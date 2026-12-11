import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:uuid/uuid.dart';

final RegExp _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// [GoalRepository] on the local database.
class DriftGoalRepository implements GoalRepository {
  /// Creates the repository.
  DriftGoalRepository(this._db);

  final AppDatabase _db;

  Goal _mapGoal(GoalsWithSavedResult row) => Goal(
    id: row.g.id,
    name: row.g.name,
    targetMinor: row.g.targetMinor,
    targetDate: row.g.targetDate,
    iconKey: row.g.iconKey,
    colorArgb: row.g.colorArgb,
    savedMinor: row.savedMinor,
    isCompleted: row.g.completedAt != null,
    isArchived: row.g.archivedAt != null,
  );

  GoalContribution _mapContribution(GoalContributionRow row) =>
      GoalContribution(
        id: row.id,
        goalId: row.goalId,
        amountMinor: row.amountMinor,
        localDate: row.localDate,
        note: row.note,
      );

  @override
  Stream<List<Goal>> watchGoals({bool includeArchived = false}) {
    return _db.goalsWithSaved().watch().map(
      (rows) => [
        for (final row in rows)
          if (includeArchived || row.g.archivedAt == null) _mapGoal(row),
      ],
    );
  }

  @override
  Stream<Goal?> watchGoal(String id) {
    return _db.goalsWithSaved().watch().map((rows) {
      for (final row in rows) {
        if (row.g.id == id) return _mapGoal(row);
      }
      return null;
    });
  }

  @override
  Stream<List<GoalContribution>> watchContributions(String goalId) {
    final query = _db.select(_db.goalContributions)
      ..where((c) => c.goalId.equals(goalId))
      ..orderBy([
        (c) => OrderingTerm.desc(c.localDate),
        (c) => OrderingTerm.desc(c.createdAt),
        (c) => OrderingTerm.desc(c.id),
      ]);
    return query.watch().map((rows) => rows.map(_mapContribution).toList());
  }

  @override
  Future<Result<String>> create(GoalDraft draft) {
    return guard(() async {
      final failure = draft.validate();
      if (failure != null) throw failure;
      final id = const Uuid().v7();
      final ts = nowSeconds();
      await _db
          .into(_db.goals)
          .insert(
            GoalsCompanion.insert(
              id: id,
              name: draft.name.trim(),
              targetMinor: draft.targetMinor,
              targetDate: Value(draft.targetDate),
              iconKey: draft.iconKey.trim(),
              colorArgb: draft.colorArgb,
              createdAt: ts,
              updatedAt: ts,
            ),
          );
      return id;
    });
  }

  @override
  Future<Result<void>> update(String id, GoalDraft draft) {
    return guard(() async {
      final failure = draft.validate();
      if (failure != null) throw failure;
      await _db.transaction(() async {
        final existing = await (_db.select(
          _db.goals,
        )..where((g) => g.id.equals(id))).getSingleOrNull();
        if (existing == null) throw const NotFoundFailure('Goal not found.');

        final saved = await _savedMinor(id);
        final ts = nowSeconds();
        final completedAt = saved >= draft.targetMinor
            ? (existing.completedAt ?? ts)
            : null;

        await (_db.update(_db.goals)..where((g) => g.id.equals(id))).write(
          GoalsCompanion(
            name: Value(draft.name.trim()),
            targetMinor: Value(draft.targetMinor),
            targetDate: Value(draft.targetDate),
            iconKey: Value(draft.iconKey.trim()),
            colorArgb: Value(draft.colorArgb),
            completedAt: Value(completedAt),
            updatedAt: Value(ts),
          ),
        );
      });
    });
  }

  @override
  Future<Result<void>> setArchived(String id, {required bool archived}) {
    return guard(() async {
      final ts = nowSeconds();
      final changed =
          await (_db.update(_db.goals)..where((g) => g.id.equals(id))).write(
            GoalsCompanion(
              archivedAt: Value(archived ? ts : null),
              updatedAt: Value(ts),
            ),
          );
      if (changed == 0) throw const NotFoundFailure('Goal not found.');
    });
  }

  @override
  Future<Result<void>> delete(String id) {
    return guard(() async {
      final removed = await (_db.delete(
        _db.goals,
      )..where((g) => g.id.equals(id))).go();
      if (removed == 0) throw const NotFoundFailure('Goal not found.');
    });
  }

  @override
  Future<Result<bool>> addContribution(
    String goalId, {
    required int amountMinor,
    required String localDate,
    String? note,
  }) {
    return guard(() async {
      if (amountMinor == 0) {
        throw const ValidationFailure(
          'Enter a non-zero amount.',
          field: 'amount',
        );
      }
      if (!_isoDate.hasMatch(localDate) ||
          LocalDate.of(LocalDate.parse(localDate)) != localDate) {
        throw const ValidationFailure('Choose a valid date.', field: 'date');
      }
      if ((note?.length ?? 0) > 200) {
        throw const ValidationFailure(
          'The note is too long (200 characters maximum).',
          field: 'note',
        );
      }

      return _db.transaction(() async {
        final goal = await (_db.select(
          _db.goals,
        )..where((g) => g.id.equals(goalId))).getSingleOrNull();
        if (goal == null) throw const NotFoundFailure('Goal not found.');

        final saved = await _savedMinor(goalId);
        final nextSaved = saved + amountMinor;
        if (nextSaved < 0) {
          throw const ValidationFailure(
            'You cannot withdraw more than you have saved.',
            field: 'amount',
          );
        }

        final ts = nowSeconds();
        await _db
            .into(_db.goalContributions)
            .insert(
              GoalContributionsCompanion.insert(
                id: const Uuid().v7(),
                goalId: goalId,
                amountMinor: amountMinor,
                localDate: localDate,
                note: Value(_clean(note)),
                createdAt: ts,
              ),
            );

        final wasCompleted = goal.completedAt != null;
        final isNowCompleted = nextSaved >= goal.targetMinor;
        if (isNowCompleted && !wasCompleted) {
          await (_db.update(
            _db.goals,
          )..where((g) => g.id.equals(goalId))).write(
            GoalsCompanion(completedAt: Value(ts), updatedAt: Value(ts)),
          );
          return true;
        }
        if (!isNowCompleted && wasCompleted) {
          await (_db.update(
            _db.goals,
          )..where((g) => g.id.equals(goalId))).write(
            GoalsCompanion(
              completedAt: const Value(null),
              updatedAt: Value(ts),
            ),
          );
        }
        return false;
      });
    });
  }

  @override
  Future<Result<void>> deleteContribution(String id) {
    return guard(() async {
      await _db.transaction(() async {
        final contribution = await (_db.select(
          _db.goalContributions,
        )..where((c) => c.id.equals(id))).getSingleOrNull();
        if (contribution == null) {
          throw const NotFoundFailure('Contribution not found.');
        }

        final goal = await (_db.select(
          _db.goals,
        )..where((g) => g.id.equals(contribution.goalId))).getSingle();
        final currentSaved = await _savedMinor(goal.id);
        final nextSaved = currentSaved - contribution.amountMinor;
        if (nextSaved < 0) {
          throw const ValidationFailure(
            'Removing this deposit would leave a negative balance.',
          );
        }

        await (_db.delete(
          _db.goalContributions,
        )..where((c) => c.id.equals(id))).go();

        final ts = nowSeconds();
        final isNowCompleted = nextSaved >= goal.targetMinor;
        if (!isNowCompleted && goal.completedAt != null) {
          await (_db.update(
            _db.goals,
          )..where((g) => g.id.equals(goal.id))).write(
            GoalsCompanion(
              completedAt: const Value(null),
              updatedAt: Value(ts),
            ),
          );
        } else if (isNowCompleted && goal.completedAt == null) {
          await (_db.update(
            _db.goals,
          )..where((g) => g.id.equals(goal.id))).write(
            GoalsCompanion(completedAt: Value(ts), updatedAt: Value(ts)),
          );
        }
      });
    });
  }

  Future<int> _savedMinor(String goalId) async {
    final row = await _db
        .customSelect(
          'SELECT CAST(COALESCE(SUM(amount_minor), 0) AS INTEGER) AS total '
          'FROM goal_contributions WHERE goal_id = ?1',
          variables: [Variable<String>(goalId)],
          readsFrom: {_db.goalContributions},
        )
        .getSingle();
    return row.read<int>('total');
  }

  String? _clean(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
