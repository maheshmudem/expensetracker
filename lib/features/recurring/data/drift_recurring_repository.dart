import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:uuid/uuid.dart';

/// [RecurringRepository] on the local database.
class DriftRecurringRepository implements RecurringRepository {
  /// Creates the repository.
  DriftRecurringRepository(this._db);

  /// Maximum transactions generated for one rule in a single [materializeDue]
  /// pass so a rule with a very old start date cannot lock up startup.
  static const int maxOccurrencesPerRun = 400;

  static const int _maxRescheduleSteps = 10000;

  final AppDatabase _db;

  late final _toAccount = _db.alias(_db.accounts, 'rta');

  JoinedSelectStatement<HasResultSet, dynamic> _joined() {
    final r = _db.recurringRules;
    return _db.select(r).join([
      innerJoin(_db.accounts, _db.accounts.id.equalsExp(r.accountId)),
      leftOuterJoin(_toAccount, _toAccount.id.equalsExp(r.transferAccountId)),
      leftOuterJoin(_db.categories, _db.categories.id.equalsExp(r.categoryId)),
    ]);
  }

  RecurringRule _map(TypedResult row) {
    final r = row.readTable(_db.recurringRules);
    final account = row.readTable(_db.accounts);
    final target = row.readTableOrNull(_toAccount);
    final category = row.readTableOrNull(_db.categories);
    return RecurringRule(
      id: r.id,
      type: TransactionType.parse(r.type),
      amountMinor: r.amountMinor,
      accountId: r.accountId,
      accountName: account.name,
      transferAccountId: r.transferAccountId,
      transferAccountName: target?.name,
      categoryId: r.categoryId,
      categoryName: category?.name,
      iconKey: category?.iconKey,
      colorArgb: category?.colorArgb,
      merchant: r.merchant,
      note: r.note,
      frequency: Frequency.parse(r.frequency),
      interval: r.intervalCount,
      anchorDay: r.anchorDay,
      startDate: r.startDate,
      nextDate: r.nextDate,
      endDate: r.endDate,
      remindDaysBefore: r.remindDaysBefore,
      isPaused: r.pausedAt != null,
    );
  }

  JoinedSelectStatement<HasResultSet, dynamic> _allOrdered() {
    final r = _db.recurringRules;
    return _joined()..orderBy([
      OrderingTerm.asc(r.pausedAt.isNotNull()),
      OrderingTerm.asc(r.nextDate),
      OrderingTerm.asc(r.createdAt),
    ]);
  }

  @override
  Stream<List<RecurringRule>> watchAll() =>
      _allOrdered().watch().map((rows) => rows.map(_map).toList());

  @override
  Future<List<RecurringRule>> getAll() async =>
      (await _allOrdered().get()).map(_map).toList();

  @override
  Future<RecurringRule?> getById(String id) async {
    final r = _db.recurringRules;
    final query = _joined()..where(r.id.equals(id));
    final row = await query.getSingleOrNull();
    return row == null ? null : _map(row);
  }

  @override
  Future<Result<String>> create(RecurringDraft draft) {
    return guard(() async {
      _validate(draft);
      await _checkCategoryKind(draft);
      final id = const Uuid().v7();
      final ts = nowSeconds();
      final anchorDay = LocalDate.parse(draft.startDate).day;
      await _db
          .into(_db.recurringRules)
          .insert(
            RecurringRulesCompanion.insert(
              id: id,
              type: draft.type.name,
              amountMinor: draft.amountMinor,
              accountId: draft.accountId,
              transferAccountId: Value(_transferTarget(draft)),
              categoryId: Value(_category(draft)),
              merchant: Value(_clean(draft.merchant)),
              note: Value(_clean(draft.note)),
              frequency: draft.frequency.name,
              intervalCount: Value(draft.interval),
              anchorDay: anchorDay,
              startDate: draft.startDate,
              nextDate: draft.startDate,
              endDate: Value(draft.endDate),
              remindDaysBefore: Value(draft.remindDaysBefore),
              createdAt: ts,
              updatedAt: ts,
            ),
          );
      return id;
    });
  }

  @override
  Future<Result<void>> update(String id, RecurringDraft draft) {
    return guard(() async {
      _validate(draft);
      await _checkCategoryKind(draft);
      await _db.transaction(() async {
        final existing = await (_db.select(
          _db.recurringRules,
        )..where((r) => r.id.equals(id))).getSingleOrNull();
        if (existing == null) {
          throw const NotFoundFailure('Recurring rule not found.');
        }

        final scheduleChanged =
            existing.startDate != draft.startDate ||
            existing.frequency != draft.frequency.name ||
            existing.intervalCount != draft.interval;

        var nextDate = existing.nextDate;
        var anchorDay = existing.anchorDay;
        if (scheduleChanged) {
          anchorDay = LocalDate.parse(draft.startDate).day;
          final latest = await _latestMaterializedDate(id);
          nextDate = draft.startDate;
          if (latest != null) {
            var steps = 0;
            while (steps < _maxRescheduleSteps &&
                nextDate.compareTo(latest) <= 0) {
              nextDate = Recurrence.nextDate(
                nextDate,
                draft.frequency,
                draft.interval,
                anchorDay,
              );
              steps++;
            }
          }
        }

        await (_db.update(
          _db.recurringRules,
        )..where((r) => r.id.equals(id))).write(
          RecurringRulesCompanion(
            type: Value(draft.type.name),
            amountMinor: Value(draft.amountMinor),
            accountId: Value(draft.accountId),
            transferAccountId: Value(_transferTarget(draft)),
            categoryId: Value(_category(draft)),
            merchant: Value(_clean(draft.merchant)),
            note: Value(_clean(draft.note)),
            frequency: Value(draft.frequency.name),
            intervalCount: Value(draft.interval),
            anchorDay: Value(anchorDay),
            startDate: Value(draft.startDate),
            nextDate: Value(nextDate),
            endDate: Value(draft.endDate),
            remindDaysBefore: Value(draft.remindDaysBefore),
            updatedAt: Value(nowSeconds()),
          ),
        );
      });
    });
  }

  @override
  Future<Result<void>> setPaused(String id, {required bool paused}) {
    return guard(() async {
      final ts = nowSeconds();
      final changed =
          await (_db.update(
            _db.recurringRules,
          )..where((r) => r.id.equals(id))).write(
            RecurringRulesCompanion(
              pausedAt: Value(paused ? ts : null),
              updatedAt: Value(ts),
            ),
          );
      if (changed == 0) {
        throw const NotFoundFailure('Recurring rule not found.');
      }
    });
  }

  @override
  Future<Result<void>> delete(String id) {
    return guard(() async {
      final removed = await (_db.delete(
        _db.recurringRules,
      )..where((r) => r.id.equals(id))).go();
      if (removed == 0) {
        throw const NotFoundFailure('Recurring rule not found.');
      }
    });
  }

  @override
  Future<int> materializeDue(String today) {
    return _db.transaction(() async {
      final rules =
          await (_db.select(_db.recurringRules)..where(
                (r) =>
                    r.pausedAt.isNull() &
                    r.nextDate.isSmallerOrEqualValue(today),
              ))
              .get();
      if (rules.isEmpty) return 0;

      final before = await _recurringTransactionCount();
      final ts = nowSeconds();
      const uuid = Uuid();

      for (final rule in rules) {
        final frequency = Frequency.parse(rule.frequency);
        var due = rule.nextDate;
        var count = 0;

        while (count < maxOccurrencesPerRun &&
            due.compareTo(today) <= 0 &&
            (rule.endDate == null || due.compareTo(rule.endDate!) <= 0)) {
          final parsed = LocalDate.parse(due);
          final noon = DateTime(parsed.year, parsed.month, parsed.day, 12);
          final occurredAt = noon.toUtc().millisecondsSinceEpoch ~/ 1000;

          await _db
              .into(_db.transactions)
              .insert(
                TransactionsCompanion.insert(
                  id: uuid.v7(),
                  type: rule.type,
                  amountMinor: rule.amountMinor,
                  accountId: rule.accountId,
                  transferAccountId: Value(rule.transferAccountId),
                  categoryId: Value(rule.categoryId),
                  merchant: Value(rule.merchant),
                  note: Value(rule.note),
                  localDate: due,
                  occurredAt: occurredAt,
                  createdAt: ts,
                  updatedAt: ts,
                  recurringId: Value(rule.id),
                ),
                mode: InsertMode.insertOrIgnore,
              );

          due = Recurrence.nextDate(
            due,
            frequency,
            rule.intervalCount,
            rule.anchorDay,
          );
          count++;
        }

        if (due != rule.nextDate) {
          await (_db.update(
            _db.recurringRules,
          )..where((r) => r.id.equals(rule.id))).write(
            RecurringRulesCompanion(nextDate: Value(due), updatedAt: Value(ts)),
          );
        }
      }

      final after = await _recurringTransactionCount();
      return after - before;
    });
  }

  Future<String?> _latestMaterializedDate(String ruleId) async {
    final row = await _db
        .customSelect(
          'SELECT MAX(local_date) AS latest FROM transactions '
          'WHERE recurring_id = ?1',
          variables: [Variable<String>(ruleId)],
          readsFrom: {_db.transactions},
        )
        .getSingle();
    return row.readNullable<String>('latest');
  }

  Future<int> _recurringTransactionCount() async {
    final row = await _db
        .customSelect(
          'SELECT COUNT(*) AS total FROM transactions '
          'WHERE recurring_id IS NOT NULL',
          readsFrom: {_db.transactions},
        )
        .getSingle();
    return row.read<int>('total');
  }

  Future<void> _checkCategoryKind(RecurringDraft draft) async {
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

  void _validate(RecurringDraft draft) {
    final failure = draft.validate();
    if (failure != null) throw failure;
  }

  String? _transferTarget(RecurringDraft draft) =>
      draft.type == TransactionType.transfer ? draft.transferAccountId : null;

  String? _category(RecurringDraft draft) =>
      draft.type == TransactionType.transfer ? null : draft.categoryId;

  String? _clean(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}
