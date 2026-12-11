import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:uuid/uuid.dart';

/// Converts a database row to the domain [Tag].
Tag tagFromRow(TagRow row) =>
    Tag(id: row.id, name: row.name, colorArgb: row.colorArgb);

/// [TagRepository] on the local database.
class DriftTagRepository implements TagRepository {
  /// Creates the repository.
  DriftTagRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<Tag>> watchTags() {
    final query = _db.select(_db.tags)
      ..orderBy([(t) => OrderingTerm.asc(t.name)]);
    return query.watch().map((rows) => rows.map(tagFromRow).toList());
  }

  @override
  Future<Result<String>> create({
    required String name,
    required int colorArgb,
  }) {
    return guard(() async {
      final trimmed = _validName(name);
      final id = const Uuid().v7();
      await _db
          .into(_db.tags)
          .insert(
            TagsCompanion.insert(
              id: id,
              name: trimmed,
              colorArgb: colorArgb,
              createdAt: nowSeconds(),
            ),
          );
      return id;
    });
  }

  @override
  Future<Result<void>> update(
    String id, {
    required String name,
    required int colorArgb,
  }) {
    return guard(() async {
      final trimmed = _validName(name);
      final changed =
          await (_db.update(_db.tags)..where((t) => t.id.equals(id))).write(
            TagsCompanion(name: Value(trimmed), colorArgb: Value(colorArgb)),
          );
      if (changed == 0) throw const NotFoundFailure('Tag not found.');
    });
  }

  @override
  Future<Result<void>> delete(String id) {
    return guard(() async {
      final removed = await (_db.delete(
        _db.tags,
      )..where((t) => t.id.equals(id))).go();
      if (removed == 0) throw const NotFoundFailure('Tag not found.');
    });
  }

  @override
  Future<Result<void>> setTagsFor(String transactionId, List<String> tagIds) {
    return guard(() async {
      final uniqueIds = tagIds.toSet();
      await _db.transaction(() async {
        await (_db.delete(
          _db.transactionTags,
        )..where((tt) => tt.transactionId.equals(transactionId))).go();
        if (uniqueIds.isEmpty) return;
        await _db.batch((batch) {
          batch.insertAll(_db.transactionTags, [
            for (final tagId in uniqueIds)
              TransactionTagsCompanion.insert(
                transactionId: transactionId,
                tagId: tagId,
              ),
          ]);
        });
      });
    });
  }

  @override
  Future<List<Tag>> tagsFor(String transactionId) async {
    final rows = await _db.tagsForTransactions(ids: [transactionId]).get();
    return [for (final row in rows) tagFromRow(row.t)];
  }

  String _validName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 24) {
      throw const ValidationFailure(
        'Enter a tag name of 1 to 24 characters.',
        field: 'name',
      );
    }
    return trimmed;
  }
}
