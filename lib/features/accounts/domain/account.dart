import 'package:expensetracker/core/error/result.dart';

/// Kind of place where money is held. Stored as its [name].
enum AccountType {
  /// Wallets and current accounts used for daily spending.
  cash('Cash'),

  /// Savings accounts.
  savings('Savings'),

  /// Investments.
  investment('Investments');

  const AccountType(this.label);

  /// Display name.
  final String label;

  /// Parses the stored text; unknown values fall back to [cash].
  static AccountType parse(String value) => AccountType.values.firstWhere(
    (type) => type.name == value,
    orElse: () => AccountType.cash,
  );
}

/// A place where money is held, with its current balance.
class Account {
  /// Creates an account.
  const Account({
    required this.id,
    required this.name,
    required this.type,
    required this.openingBalanceMinor,
    required this.balanceMinor,
    required this.isDefault,
    required this.isArchived,
  });

  /// Primary key.
  final String id;

  /// Unique display name.
  final String name;

  /// Account type.
  final AccountType type;

  /// Balance the account started with, in minor units.
  final int openingBalanceMinor;

  /// Current balance: opening balance plus all movements, in minor units.
  final int balanceMinor;

  /// Whether new transactions use this account by default.
  final bool isDefault;

  /// Archived accounts are hidden from pickers but still count in totals.
  final bool isArchived;
}

/// Reads and changes accounts.
abstract interface class AccountRepository {
  /// All accounts with balances. Archived ones are included only on request.
  Stream<List<Account>> watchAccounts({bool includeArchived = false});

  /// Creates an account.
  Future<Result<void>> create({
    required String name,
    required AccountType type,
    required int openingBalanceMinor,
  });

  /// Changes name, type and opening balance of an account.
  Future<Result<void>> update(
    String id, {
    required String name,
    required AccountType type,
    required int openingBalanceMinor,
  });

  /// Makes [id] the default account.
  Future<Result<void>> setDefault(String id);

  /// Archives or restores an account. The default account cannot be archived.
  Future<Result<void>> setArchived(String id, {required bool archived});

  /// Deletes an account that has no transactions.
  Future<Result<void>> delete(String id);
}
