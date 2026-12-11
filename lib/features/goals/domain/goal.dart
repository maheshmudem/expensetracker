import 'dart:ui' show Color;

import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';

final RegExp _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

bool _isValidIsoDate(String value) {
  if (!_isoDate.hasMatch(value)) return false;
  return LocalDate.of(LocalDate.parse(value)) == value;
}

/// A savings goal with its current progress derived from contributions.
///
/// Goals keep their own deposits and do not change account balances.
class Goal {
  /// Creates a goal.
  const Goal({
    required this.id,
    required this.name,
    required this.targetMinor,
    required this.iconKey,
    required this.colorArgb,
    required this.savedMinor,
    required this.isCompleted,
    required this.isArchived,
    this.targetDate,
  });

  /// Primary key.
  final String id;

  /// Display name, 1-40 characters.
  final String name;

  /// Target amount in minor units (always positive).
  final int targetMinor;

  /// Optional target completion date, `YYYY-MM-DD`.
  final String? targetDate;

  /// Key into `CategoryIcons`.
  final String iconKey;

  /// Colour as a 32-bit ARGB value.
  final int colorArgb;

  /// Sum of all contributions (deposits minus withdrawals), in minor units.
  final int savedMinor;

  /// Whether the target has been reached.
  final bool isCompleted;

  /// Archived goals are hidden from the active list.
  final bool isArchived;

  /// [colorArgb] as a [Color].
  Color get color => Color(colorArgb);

  /// Fraction saved, clamped to 0..1.
  double get progress =>
      targetMinor <= 0 ? 0.0 : (savedMinor / targetMinor).clamp(0.0, 1.0);

  /// Whole percent saved, clamped to 0..100.
  int get percent =>
      targetMinor <= 0 ? 0 : (savedMinor * 100 ~/ targetMinor).clamp(0, 100);

  /// Minor units still needed to reach [targetMinor], never negative.
  int get remainingMinor =>
      savedMinor >= targetMinor ? 0 : targetMinor - savedMinor;

  /// Minimum minor units to save per month (rounded up) to reach [targetMinor]
  /// by [targetDate], counting the current month.
  ///
  /// Returns `null` when there is no [targetDate] or the goal is already met.
  int? perMonthNeededMinor(String today) {
    final target = targetDate;
    if (target == null || isCompleted || remainingMinor <= 0) return null;
    final currentYm = YearMonth.parse(today);
    final targetYm = YearMonth.parse(target);
    final diffMonths =
        (targetYm.year - currentYm.year) * 12 +
        (targetYm.month - currentYm.month);
    final monthsLeft = diffMonths < 0 ? 1 : diffMonths + 1;
    return (remainingMinor + monthsLeft - 1) ~/ monthsLeft;
  }
}

/// One deposit (positive) or withdrawal (negative) against a [Goal].
class GoalContribution {
  /// Creates a contribution.
  const GoalContribution({
    required this.id,
    required this.goalId,
    required this.amountMinor,
    required this.localDate,
    this.note,
  });

  /// Primary key.
  final String id;

  /// Owning goal.
  final String goalId;

  /// Signed minor units: positive is a deposit, negative is a withdrawal.
  final int amountMinor;

  /// Calendar date `YYYY-MM-DD`.
  final String localDate;

  /// Optional note.
  final String? note;

  /// Whether this entry withdrew money from the goal.
  bool get isWithdrawal => amountMinor < 0;
}

/// Editable fields of a goal, before validation.
class GoalDraft {
  /// Creates a draft.
  const GoalDraft({
    required this.name,
    required this.targetMinor,
    required this.iconKey,
    required this.colorArgb,
    this.targetDate,
  });

  /// Display name.
  final String name;

  /// Target amount in minor units.
  final int targetMinor;

  /// Optional target date, `YYYY-MM-DD`.
  final String? targetDate;

  /// Key into `CategoryIcons`.
  final String iconKey;

  /// Colour as ARGB.
  final int colorArgb;

  /// Checks business rules that do not need the database.
  ValidationFailure? validate() {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 40) {
      return const ValidationFailure(
        'Enter a name of 1 to 40 characters.',
        field: 'name',
      );
    }
    if (targetMinor <= 0) {
      return const ValidationFailure(
        'Enter a target greater than zero.',
        field: 'target',
      );
    }
    if (targetDate != null && !_isValidIsoDate(targetDate!)) {
      return const ValidationFailure(
        'Choose a valid target date.',
        field: 'targetDate',
      );
    }
    if (iconKey.trim().isEmpty) {
      return const ValidationFailure('Choose an icon.', field: 'icon');
    }
    return null;
  }
}

/// Aggregate progress across all active (non-archived) savings goals.
class GoalsSummary {
  /// Creates a summary.
  const GoalsSummary({
    required this.savedMinor,
    required this.targetMinor,
    required this.activeCount,
    required this.completedCount,
  });

  /// Total saved across non-archived goals, in minor units.
  final int savedMinor;

  /// Total target across non-archived goals, in minor units.
  final int targetMinor;

  /// Number of non-archived, incomplete goals.
  final int activeCount;

  /// Number of non-archived, completed goals.
  final int completedCount;

  /// Overall fraction saved, clamped to 0..1.
  double get progress =>
      targetMinor <= 0 ? 0.0 : (savedMinor / targetMinor).clamp(0.0, 1.0);
}

/// Reads and changes savings goals and their contributions.
abstract interface class GoalRepository {
  /// Goals in display order (active, then completed, then archived).
  Stream<List<Goal>> watchGoals({bool includeArchived = false});

  /// One goal by id, or `null` when it does not exist.
  Stream<Goal?> watchGoal(String id);

  /// Contributions for [goalId], newest first.
  Stream<List<GoalContribution>> watchContributions(String goalId);

  /// Validates and creates a goal; returns its id.
  Future<Result<String>> create(GoalDraft draft);

  /// Validates and updates an existing goal.
  Future<Result<void>> update(String id, GoalDraft draft);

  /// Archives or restores a goal.
  Future<Result<void>> setArchived(String id, {required bool archived});

  /// Permanently deletes a goal and all of its contributions.
  Future<Result<void>> delete(String id);

  /// Records a deposit (`amountMinor > 0`) or withdrawal (`amountMinor < 0`).
  ///
  /// Returns `true` when this contribution caused the goal to reach its target.
  Future<Result<bool>> addContribution(
    String goalId, {
    required int amountMinor,
    required String localDate,
    String? note,
  });

  /// Removes one contribution and updates the goal's completion status.
  Future<Result<void>> deleteContribution(String id);
}
