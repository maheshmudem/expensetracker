import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:uuid/uuid.dart';

/// Converts a database row to the domain [Category].
Category categoryFromRow(CategoryRow row) => Category(
  id: row.id,
  kind: CategoryKind.parse(row.kind),
  name: row.name,
  shortName: row.shortName,
  iconKey: row.iconKey,
  colorArgb: row.colorArgb,
  isSystem: row.isSystem,
  isArchived: row.archivedAt != null,
);

/// [CategoryRepository] on the local database.
class DriftCategoryRepository implements CategoryRepository {
  /// Creates the repository.
  DriftCategoryRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<Category>> watchCategories(
    CategoryKind kind, {
    bool includeArchived = false,
  }) {
    final query = _db.select(_db.categories)
      ..where((c) {
        final byKind = c.kind.equals(kind.name);
        return includeArchived ? byKind : byKind & c.archivedAt.isNull();
      })
      ..orderBy([
        (c) => OrderingTerm(expression: c.sortOrder),
        (c) => OrderingTerm(expression: c.name),
      ]);
    return query.watch().map((rows) => rows.map(categoryFromRow).toList());
  }

  @override
  Stream<List<Category>> watchTopCategories(
    CategoryKind kind, {
    required String since,
    int limit = 8,
  }) {
    return _db
        .topCategories(since: since, kind: kind.name, maxRows: limit)
        .watch()
        .map((rows) => [for (final row in rows) categoryFromRow(row.c)]);
  }

  @override
  Future<Result<void>> create({
    required CategoryKind kind,
    required String name,
    required String iconKey,
    required int colorArgb,
  }) {
    return guard(() async {
      final trimmed = _validName(name);
      final ts = nowSeconds();
      final maxOrder = await _db
          .customSelect(
            'SELECT COALESCE(MAX(sort_order), -1) AS m FROM categories',
          )
          .map((row) => row.read<int>('m'))
          .getSingle();
      await _db
          .into(_db.categories)
          .insert(
            CategoriesCompanion.insert(
              id: const Uuid().v7(),
              kind: kind.name,
              name: trimmed,
              iconKey: iconKey,
              colorArgb: colorArgb,
              sortOrder: Value(maxOrder + 1),
              createdAt: ts,
              updatedAt: ts,
            ),
          );
    });
  }

  @override
  Future<Result<void>> update(
    String id, {
    required String name,
    required String iconKey,
    required int colorArgb,
  }) {
    return guard(() async {
      final trimmed = _validName(name);
      final changed =
          await (_db.update(
            _db.categories,
          )..where((c) => c.id.equals(id))).write(
            CategoriesCompanion(
              name: Value(trimmed),
              // A custom name replaces the seeded short label.
              shortName: const Value(null),
              iconKey: Value(iconKey),
              colorArgb: Value(colorArgb),
              updatedAt: Value(nowSeconds()),
            ),
          );
      if (changed == 0) throw const NotFoundFailure('Category not found.');
    });
  }

  @override
  Future<Result<void>> setArchived(String id, {required bool archived}) {
    return guard(() async {
      final row = await (_db.select(
        _db.categories,
      )..where((c) => c.id.equals(id))).getSingleOrNull();
      if (row == null) throw const NotFoundFailure('Category not found.');
      if (archived && row.isSystem) {
        throw const ConflictFailure('This category cannot be archived.');
      }
      final ts = nowSeconds();
      await (_db.update(_db.categories)..where((c) => c.id.equals(id))).write(
        CategoriesCompanion(
          archivedAt: Value(archived ? ts : null),
          updatedAt: Value(ts),
        ),
      );
    });
  }

  String _validName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 40) {
      throw const ValidationFailure(
        'Enter a name of 1 to 40 characters.',
        field: 'name',
      );
    }
    return trimmed;
  }
}
