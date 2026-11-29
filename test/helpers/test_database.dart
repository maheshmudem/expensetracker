import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/security/password_hasher.dart';
import 'package:expensetracker/core/security/secure_store.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';

/// "Now" used by most tests: Sunday 26 July 2026, 14:30 local time.
final DateTime testNow = DateTime(2026, 7, 26, 14, 30);

/// A clock frozen at [testNow].
final Clock testClock = Clock.fixed(testNow);

/// A fresh in-memory database with the real schema and seed data.
AppDatabase newTestDatabase() {
  return AppDatabase(
    NativeDatabase.memory(
      setup: (db) => db.execute('PRAGMA foreign_keys = ON;'),
    ),
  );
}

/// Argon2id with tiny parameters so tests stay fast.
const PasswordHasher fastHasher = PasswordHasher(memoryKb: 64, iterations: 1);

/// [SecureStore] that keeps values in a map.
class InMemorySecureStore implements SecureStore {
  /// Stored values, exposed for assertions.
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Builds an expense draft with sensible defaults.
TransactionDraft expense(
  int amountMinor, {
  String categoryId = 'cat_food',
  String accountId = 'acc_cash',
  DateTime? at,
  String? merchant,
  String? note,
}) {
  return TransactionDraft(
    type: TransactionType.expense,
    amountMinor: amountMinor,
    accountId: accountId,
    categoryId: categoryId,
    occurredAt: at ?? testNow,
    merchant: merchant,
    note: note,
  );
}

/// Builds an income draft with sensible defaults.
TransactionDraft income(
  int amountMinor, {
  String categoryId = 'cat_salary',
  String accountId = 'acc_cash',
  DateTime? at,
  String? merchant,
}) {
  return TransactionDraft(
    type: TransactionType.income,
    amountMinor: amountMinor,
    accountId: accountId,
    categoryId: categoryId,
    occurredAt: at ?? testNow,
    merchant: merchant,
  );
}

/// Builds a transfer draft between two accounts.
TransactionDraft transfer(
  int amountMinor, {
  String from = 'acc_cash',
  String to = 'acc_savings',
  DateTime? at,
}) {
  return TransactionDraft(
    type: TransactionType.transfer,
    amountMinor: amountMinor,
    accountId: from,
    transferAccountId: to,
    occurredAt: at ?? testNow,
  );
}
