import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:uuid/uuid.dart';

/// [TemplateRepository] on the local database.
class DriftTemplateRepository implements TemplateRepository {
  /// Creates the repository.
  DriftTemplateRepository(this._db);

  final AppDatabase _db;

  TransactionTemplate _map(TypedResult row) {
    final t = row.readTable(_db.templates);
    final category = row.readTableOrNull(_db.categories);
    return TransactionTemplate(
      id: t.id,
      name: t.name,
      type: TransactionType.parse(t.type),
      amountMinor: t.amountMinor,
      accountId: t.accountId,
      transferAccountId: t.transferAccountId,
      categoryId: t.categoryId,
      merchant: t.merchant,
      note: t.note,
      useCount: t.useCount,
      categoryName: category?.name,
      iconKey: category?.iconKey,
      colorArgb: category?.colorArgb,
    );
  }

  @override
  Stream<List<TransactionTemplate>> watchTemplates() {
    final t = _db.templates;
    final query =
        _db.select(t).join([
          leftOuterJoin(
            _db.categories,
            _db.categories.id.equalsExp(t.categoryId),
          ),
        ])..orderBy([
          OrderingTerm.asc(t.sortOrder),
          OrderingTerm.desc(t.useCount),
          OrderingTerm.asc(t.name),
        ]);
    return query.watch().map((rows) => rows.map(_map).toList());
  }

  @override
  Future<Result<String>> create(TemplateDraft draft) {
    return guard(() async {
      final failure = draft.validate();
      if (failure != null) throw failure;
      await _checkCategoryKind(draft);
      final id = const Uuid().v7();
      final ts = nowSeconds();
      await _db
          .into(_db.templates)
          .insert(
            TemplatesCompanion.insert(
              id: id,
              name: draft.name.trim(),
              type: draft.type.name,
              amountMinor: Value(draft.amountMinor),
              accountId: Value(draft.accountId),
              transferAccountId: Value(_transferTarget(draft)),
              categoryId: Value(_category(draft)),
              merchant: Value(_clean(draft.merchant)),
              note: Value(_clean(draft.note)),
              createdAt: ts,
              updatedAt: ts,
            ),
          );
      return id;
    });
  }

  @override
  Future<Result<void>> update(String id, TemplateDraft draft) {
    return guard(() async {
      final failure = draft.validate();
      if (failure != null) throw failure;
      await _checkCategoryKind(draft);
      final changed =
          await (_db.update(
            _db.templates,
          )..where((t) => t.id.equals(id))).write(
            TemplatesCompanion(
              name: Value(draft.name.trim()),
              type: Value(draft.type.name),
              amountMinor: Value(draft.amountMinor),
              accountId: Value(draft.accountId),
              transferAccountId: Value(_transferTarget(draft)),
              categoryId: Value(_category(draft)),
              merchant: Value(_clean(draft.merchant)),
              note: Value(_clean(draft.note)),
              updatedAt: Value(nowSeconds()),
            ),
          );
      if (changed == 0) throw const NotFoundFailure('Template not found.');
    });
  }

  @override
  Future<Result<void>> delete(String id) {
    return guard(() async {
      final removed = await (_db.delete(
        _db.templates,
      )..where((t) => t.id.equals(id))).go();
      if (removed == 0) throw const NotFoundFailure('Template not found.');
    });
  }

  @override
  Future<Result<void>> reorder(List<String> idsInOrder) {
    return guard(() async {
      final ts = nowSeconds();
      await _db.transaction(() async {
        for (final (index, id) in idsInOrder.indexed) {
          await (_db.update(
            _db.templates,
          )..where((t) => t.id.equals(id))).write(
            TemplatesCompanion(sortOrder: Value(index), updatedAt: Value(ts)),
          );
        }
      });
    });
  }

  @override
  Future<void> markUsed(String id) async {
    await _db.customUpdate(
      'UPDATE templates SET use_count = use_count + 1, updated_at = ?1 '
      'WHERE id = ?2',
      variables: [Variable<int>(nowSeconds()), Variable<String>(id)],
      updates: {_db.templates},
    );
  }

  Future<void> _checkCategoryKind(TemplateDraft draft) async {
    if (draft.type == TransactionType.transfer) return;
    final categoryId = draft.categoryId;
    if (categoryId == null) return;
    final category = await (_db.select(
      _db.categories,
    )..where((c) => c.id.equals(categoryId))).getSingleOrNull();
    if (category != null && category.kind != draft.type.name) {
      throw const ValidationFailure(
        'This category cannot be used for this type of transaction.',
        field: 'category',
      );
    }
  }

  String? _transferTarget(TemplateDraft draft) =>
      draft.type == TransactionType.transfer ? draft.transferAccountId : null;

  String? _category(TemplateDraft draft) =>
      draft.type == TransactionType.transfer ? null : draft.categoryId;

  String? _clean(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
