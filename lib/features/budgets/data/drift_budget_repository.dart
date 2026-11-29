import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/categories/data/drift_category_repository.dart';
import 'package:uuid/uuid.dart';

/// [BudgetRepository] on the local database.
class DriftBudgetRepository implements BudgetRepository {
  /// Creates the repository.
  DriftBudgetRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<CategoryBudgetStatus>> watchStatus(YearMonth month) {
    return _db
        .categoryBudgetStatus(
          ym: month.key,
          fromDate: month.startDate,
          toDateExclusive: month.endDateExclusive,
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              CategoryBudgetStatus(
                category: categoryFromRow(row.c),
                spentMinor: row.spentMinor,
                limitMinor: row.limitMinor,
              ),
          ],
        );
  }

  @override
  Future<Result<void>> setLimit({
    required String categoryId,
    required YearMonth month,
    required int limitMinor,
  }) {
    return guard(() async {
      if (limitMinor < 0) {
        throw const ValidationFailure(
          'The limit cannot be negative.',
          field: 'limit',
        );
      }
      final ts = nowSeconds();
      await _db
          .into(_db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: const Uuid().v7(),
              categoryId: categoryId,
              effectiveFrom: month.key,
              limitMinor: limitMinor,
              createdAt: ts,
              updatedAt: ts,
            ),
            onConflict: DoUpdate(
              (_) => BudgetsCompanion(
                limitMinor: Value(limitMinor),
                updatedAt: Value(ts),
              ),
              target: [_db.budgets.categoryId, _db.budgets.effectiveFrom],
            ),
          );
    });
  }
}
