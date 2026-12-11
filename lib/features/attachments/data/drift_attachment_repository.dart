import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/features/attachments/domain/attachment.dart';
import 'package:uuid/uuid.dart';

/// [AttachmentRepository] on the local encrypted database.
class DriftAttachmentRepository implements AttachmentRepository {
  /// Creates the repository.
  DriftAttachmentRepository(this._db);

  final AppDatabase _db;

  Attachment _map(AttachmentRow row) => Attachment(
    id: row.id,
    transactionId: row.transactionId,
    mimeType: row.mimeType,
    bytes: row.bytes,
    createdAt: fromSeconds(row.createdAt),
  );

  @override
  Stream<List<Attachment>> watchFor(String transactionId) {
    final query = _db.select(_db.attachments)
      ..where((a) => a.transactionId.equals(transactionId))
      ..orderBy([
        (a) => OrderingTerm.asc(a.createdAt),
        (a) => OrderingTerm.asc(a.id),
      ]);
    return query.watch().map((rows) => rows.map(_map).toList());
  }

  @override
  Future<Result<String>> add(
    String transactionId,
    Uint8List bytes,
    String mimeType,
  ) {
    return guard(() async {
      final failure = AttachmentRules.validate(bytes, mimeType);
      if (failure != null) throw failure;
      final id = const Uuid().v7();
      await _db
          .into(_db.attachments)
          .insert(
            AttachmentsCompanion.insert(
              id: id,
              transactionId: transactionId,
              mimeType: mimeType,
              bytes: bytes,
              createdAt: nowSeconds(),
            ),
          );
      return id;
    });
  }

  @override
  Future<Result<void>> delete(String id) {
    return guard(() async {
      final removed = await (_db.delete(
        _db.attachments,
      )..where((a) => a.id.equals(id))).go();
      if (removed == 0) throw const NotFoundFailure('Attachment not found.');
    });
  }
}
