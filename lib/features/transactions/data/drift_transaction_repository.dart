import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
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

  TransactionEntry _map(TypedResult row) {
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
    );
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
    return query.watch().map((rows) => rows.map(_map).toList());
  }

  @override
  Future<TransactionEntry?> getById(String id) async {
    final t = _db.transactions;
    final query = _joined()..where(t.id.equals(id) & t.deletedAt.isNull());
    final row = await query.getSingleOrNull();
    return row == null ? null : _map(row);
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
