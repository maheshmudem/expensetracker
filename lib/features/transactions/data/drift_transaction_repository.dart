import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/tags/data/drift_tag_repository.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:uuid/uuid.dart';

/// [TransactionRepository] on the local database.
class DriftTransactionRepository implements TransactionRepository {
  /// Creates the repository.
  DriftTransactionRepository(this._db);

  final AppDatabase _db;

  late final _toAccount = _db.alias(_db.accounts, 'ta');

  JoinedSelectStatement<HasResultSet, dynamic> _joined() {
    final t = _db.transactions;
    return _db.select(t).join([
      innerJoin(_db.accounts, _db.accounts.id.equalsExp(t.accountId)),
      leftOuterJoin(_toAccount, _toAccount.id.equalsExp(t.transferAccountId)),
      leftOuterJoin(_db.categories, _db.categories.id.equalsExp(t.categoryId)),
    ]);
  }

  static const int _idBatchSize = 500;

  TransactionEntry _map(
    TypedResult row, {
    List<Tag> tags = const [],
    int attachmentCount = 0,
  }) {
    final t = row.readTable(_db.transactions);
    final account = row.readTable(_db.accounts);
    final target = row.readTableOrNull(_toAccount);
    final category = row.readTableOrNull(_db.categories);
    return TransactionEntry(
      id: t.id,
      type: TransactionType.parse(t.type),
      amountMinor: t.amountMinor,
      accountId: t.accountId,
      accountName: account.name,
      transferAccountId: t.transferAccountId,
      transferAccountName: target?.name,
      categoryId: t.categoryId,
      categoryName: category?.name,
      iconKey: category?.iconKey,
      colorArgb: category?.colorArgb,
      merchant: t.merchant,
      note: t.note,
      localDate: t.localDate,
      occurredAt: fromSeconds(t.occurredAt),
      tags: tags,
      attachmentCount: attachmentCount,
      recurringId: t.recurringId,
    );
  }

  Future<List<TransactionEntry>> _hydrate(List<TypedResult> rows) async {
    if (rows.isEmpty) return const [];
    final ids = [for (final row in rows) row.readTable(_db.transactions).id];
    final tagsByTx = <String, List<Tag>>{};
    final countsByTx = <String, int>{};

    // One query per page in normal use; chunked so huge CSV exports never hit
    // SQLite's bound-variable limit.
    for (var start = 0; start < ids.length; start += _idBatchSize) {
      final end = start + _idBatchSize > ids.length
          ? ids.length
          : start + _idBatchSize;
      final chunk = ids.sublist(start, end);
      final tagRows = await _db.tagsForTransactions(ids: chunk).get();
      for (final r in tagRows) {
        (tagsByTx[r.transactionId] ??= []).add(tagFromRow(r.t));
      }
      final countRows = await _db.attachmentCounts(ids: chunk).get();
      for (final r in countRows) {
        countsByTx[r.transactionId] = r.total;
      }
    }

    return [
      for (final row in rows)
        () {
          final id = row.readTable(_db.transactions).id;
          return _map(
            row,
            tags: List.unmodifiable(tagsByTx[id] ?? const []),
            attachmentCount: countsByTx[id] ?? 0,
          );
        }(),
    ];
  }

  Stream<List<TransactionEntry>> _watchHydrated(
    JoinedSelectStatement<HasResultSet, dynamic> query,
  ) {
    late StreamController<List<TransactionEntry>> controller;
    StreamSubscription<Set<TableUpdate>>? sub;
    var cancelled = false;
    var running = false;
    var pending = false;

    Future<void> emit() async {
      if (cancelled || controller.isClosed) return;
      if (running) {
        pending = true;
        return;
      }
      running = true;
      try {
        do {
          pending = false;
          if (cancelled || controller.isClosed) return;
          final rows = await query.get();
          if (cancelled || controller.isClosed) return;
          final entries = await _hydrate(rows);
          if (cancelled || controller.isClosed) return;
          controller.add(entries);
        } while (pending && !cancelled && !controller.isClosed);
      } on Object catch (error, stackTrace) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(error, stackTrace);
        }
      } finally {
        running = false;
      }
    }

    controller = StreamController<List<TransactionEntry>>(
      onListen: () {
        sub = _db
            .tableUpdates(
              TableUpdateQuery.onAllTables([
                _db.transactions,
                _db.accounts,
                _db.categories,
                _db.transactionTags,
                _db.tags,
                _db.attachments,
              ]),
            )
            .listen(
              (_) => emit(),
              onError: (Object error, StackTrace stackTrace) {
                if (!cancelled && !controller.isClosed) {
                  controller.addError(error, stackTrace);
                }
              },
              onDone: () {
                if (!controller.isClosed) controller.close();
              },
            );
        emit();
      },
      onCancel: () async {
        cancelled = true;
        final current = sub;
        sub = null;
        await current?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Stream<List<TransactionEntry>> watch({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 50,
  }) {
    final t = _db.transactions;
    Expression<bool> where = t.deletedAt.isNull();

    final type = filter.type;
    if (type != null) where = where & t.type.equals(type.name);
    final categoryId = filter.categoryId;
    if (categoryId != null) where = where & t.categoryId.equals(categoryId);
    final accountId = filter.accountId;
    if (accountId != null) {
      where =
          where &
          (t.accountId.equals(accountId) |
              t.transferAccountId.equals(accountId));
    }
    final tagId = filter.tagId;
    if (tagId != null) {
      final tagSubquery = _db.select(_db.transactionTags)
        ..where(
          (tt) => tt.transactionId.equalsExp(t.id) & tt.tagId.equals(tagId),
        );
      where = where & existsQuery(tagSubquery);
    }
    final from = filter.fromDate;
    if (from != null) where = where & t.localDate.isBiggerOrEqualValue(from);
    final to = filter.toDate;
    if (to != null) where = where & t.localDate.isSmallerOrEqualValue(to);

    final text = filter.query.trim();
    if (text.isNotEmpty) {
      // Escape LIKE wildcards so "50%" searches for the literal text.
      final escaped = text
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final pattern = '%$escaped%';
      where =
          where &
          (t.merchant.like(pattern, escapeChar: r'\') |
              t.note.like(pattern, escapeChar: r'\') |
              _db.categories.name.like(pattern, escapeChar: r'\'));
    }

    final query = _joined()
      ..where(where)
      ..orderBy([
        OrderingTerm.desc(t.localDate),
        OrderingTerm.desc(t.occurredAt),
        OrderingTerm.desc(t.id),
      ])
      ..limit(limit);
    return _watchHydrated(query);
  }

  @override
  Future<TransactionEntry?> getById(String id) async {
    final t = _db.transactions;
    final query = _joined()..where(t.id.equals(id) & t.deletedAt.isNull());
    final row = await query.getSingleOrNull();
    if (row == null) return null;
    return (await _hydrate([row])).single;
  }

  @override
  Future<Result<String>> create(TransactionDraft draft) {
    return guard(() async {
      _validate(draft);
      final id = const Uuid().v7();
      final ts = nowSeconds();
      await _db
          .into(_db.transactions)
          .insert(
            TransactionsCompanion.insert(
              id: id,
              type: draft.type.name,
              amountMinor: draft.amountMinor,
              accountId: draft.accountId,
              transferAccountId: Value(_transferTarget(draft)),
              categoryId: Value(_category(draft)),
              merchant: Value(_clean(draft.merchant)),
              note: Value(_clean(draft.note)),
              localDate: LocalDate.of(draft.occurredAt),
              occurredAt: _seconds(draft.occurredAt),
              createdAt: ts,
              updatedAt: ts,
            ),
          );
      return id;
    });
  }

  @override
  Future<Result<void>> update(String id, TransactionDraft draft) {
    return guard(() async {
      _validate(draft);
      final changed =
          await (_db.update(
            _db.transactions,
          )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).write(
            TransactionsCompanion(
              type: Value(draft.type.name),
              amountMinor: Value(draft.amountMinor),
              accountId: Value(draft.accountId),
              transferAccountId: Value(_transferTarget(draft)),
              categoryId: Value(_category(draft)),
              merchant: Value(_clean(draft.merchant)),
              note: Value(_clean(draft.note)),
              localDate: Value(LocalDate.of(draft.occurredAt)),
              occurredAt: Value(_seconds(draft.occurredAt)),
              updatedAt: Value(nowSeconds()),
            ),
          );
      if (changed == 0) throw const NotFoundFailure('Transaction not found.');
    });
  }

  @override
  Future<Result<void>> delete(String id) => _setDeleted(id, nowSeconds());

  @override
  Future<Result<void>> restore(String id) => _setDeleted(id, null);

  Future<Result<void>> _setDeleted(String id, int? deletedAt) {
    return guard(() async {
      final changed =
          await (_db.update(
            _db.transactions,
          )..where((t) => t.id.equals(id))).write(
            TransactionsCompanion(
              deletedAt: Value(deletedAt),
              updatedAt: Value(nowSeconds()),
            ),
          );
      if (changed == 0) throw const NotFoundFailure('Transaction not found.');
    });
  }

  @override
  Future<int> purgeDeleted(Duration olderThan) {
    final cutoff = nowSeconds() - olderThan.inSeconds;
    return (_db.delete(
      _db.transactions,
    )..where((t) => t.deletedAt.isSmallerOrEqualValue(cutoff))).go();
  }

  void _validate(TransactionDraft draft) {
    final failure = draft.validate(clock.now());
    if (failure != null) throw failure;
  }

  String? _transferTarget(TransactionDraft draft) =>
      draft.type == TransactionType.transfer ? draft.transferAccountId : null;

  String? _category(TransactionDraft draft) =>
      draft.type == TransactionType.transfer ? null : draft.categoryId;

  String? _clean(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  int _seconds(DateTime dateTime) =>
      dateTime.toUtc().millisecondsSinceEpoch ~/ 1000;
}
