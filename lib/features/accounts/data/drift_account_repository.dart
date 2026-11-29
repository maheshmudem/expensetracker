import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:clock/clock.dart';
import 'package:uuid/uuid.dart';

/// [AccountRepository] on the local database.
class DriftAccountRepository implements AccountRepository {
  /// Creates the repository.
  DriftAccountRepository(this._db);

  final AppDatabase _db;

  @override
  Stream<List<Account>> watchAccounts({bool includeArchived = false}) {
    return _db.accountBalances().watch().map(
      (rows) => [
        for (final row in rows)
          if (includeArchived || row.a.archivedAt == null)
            Account(
              id: row.a.id,
              name: row.a.name,
              type: AccountType.parse(row.a.type),
              openingBalanceMinor: row.a.openingBalanceMinor,
              balanceMinor: row.balanceMinor,
              isDefault: row.a.isDefault,
              isArchived: row.a.archivedAt != null,
            ),
      ],
    );
  }

  @override
  Future<Result<void>> create({
    required String name,
    required AccountType type,
    required int openingBalanceMinor,
  }) {
    return guard(() async {
      final trimmed = _validName(name);
      final ts = nowSeconds();
      final maxOrder = await _db
          .customSelect(
            'SELECT COALESCE(MAX(sort_order), -1) AS m FROM accounts',
          )
          .map((row) => row.read<int>('m'))
          .getSingle();
      await _db
          .into(_db.accounts)
          .insert(
            AccountsCompanion.insert(
              id: const Uuid().v7(),
              name: trimmed,
              type: type.name,
              openingBalanceMinor: Value(openingBalanceMinor),
              openingDate: LocalDate.of(clock.now()),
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
    required AccountType type,
    required int openingBalanceMinor,
  }) {
    return guard(() async {
      final trimmed = _validName(name);
      final changed =
          await (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(
            AccountsCompanion(
              name: Value(trimmed),
              type: Value(type.name),
              openingBalanceMinor: Value(openingBalanceMinor),
              updatedAt: Value(nowSeconds()),
            ),
          );
      if (changed == 0) throw const NotFoundFailure('Account not found.');
    });
  }

  @override
  Future<Result<void>> setDefault(String id) {
    return guard(() async {
      await _db.transaction(() async {
        final ts = nowSeconds();
        await _db
            .update(_db.accounts)
            .write(const AccountsCompanion(isDefault: Value(false)));
        final changed =
            await (_db.update(
              _db.accounts,
            )..where((a) => a.id.equals(id) & a.archivedAt.isNull())).write(
              AccountsCompanion(
                isDefault: const Value(true),
                updatedAt: Value(ts),
              ),
            );
        if (changed == 0) throw const NotFoundFailure('Account not found.');
      });
    });
  }

  @override
  Future<Result<void>> setArchived(String id, {required bool archived}) {
    return guard(() async {
      final row = await (_db.select(
        _db.accounts,
      )..where((a) => a.id.equals(id))).getSingleOrNull();
      if (row == null) throw const NotFoundFailure('Account not found.');
      if (archived && row.isDefault) {
        throw const ConflictFailure(
          'Choose another default account before archiving this one.',
        );
      }
      final ts = nowSeconds();
      await (_db.update(_db.accounts)..where((a) => a.id.equals(id))).write(
        AccountsCompanion(
          archivedAt: Value(archived ? ts : null),
          updatedAt: Value(ts),
        ),
      );
    });
  }

  @override
  Future<Result<void>> delete(String id) {
    return guard(() async {
      final row = await (_db.select(
        _db.accounts,
      )..where((a) => a.id.equals(id))).getSingleOrNull();
      if (row == null) throw const NotFoundFailure('Account not found.');
      if (row.isDefault) {
        throw const ConflictFailure('The default account cannot be deleted.');
      }
      final usage = await _db.accountUsage(accountId: id).getSingle();
      if (usage > 0) {
        throw const ConflictFailure(
          'This account has transactions. Archive it instead.',
        );
      }
      await (_db.delete(_db.accounts)..where((a) => a.id.equals(id))).go();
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
