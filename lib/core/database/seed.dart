import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:uuid/uuid.dart';

/// Fixed ids of the rows created on first launch.
abstract final class SeedIds {
  /// Default account.
  static const String cash = 'acc_cash';

  /// Savings account.
  static const String savings = 'acc_savings';

  /// Investment account.
  static const String investments = 'acc_invest';

  /// Fallback expense category; cannot be archived.
  static const String otherExpense = 'cat_other';

  /// Fallback income category; cannot be archived.
  static const String otherIncome = 'cat_other_income';
}

/// One default category: id, kind, name, short name, icon key, colour.
typedef _SeedCategory = (String, String, String, String?, String, int);

const List<_SeedCategory> _categories = [
  ('cat_food', 'expense', 'Food & Dining', 'Food', 'restaurant', 0xFFEF6C00),
  ('cat_transport', 'expense', 'Transport', null, 'directions_car', 0xFF1565C0),
  ('cat_shopping', 'expense', 'Shopping', null, 'shopping_bag', 0xFF6A1B9A),
  ('cat_health', 'expense', 'Health', null, 'local_pharmacy', 0xFFAD1457),
  (
    'cat_entertainment',
    'expense',
    'Entertainment',
    null,
    'play_circle',
    0xFF00838F,
  ),
  (
    'cat_bills',
    'expense',
    'Bills & Utilities',
    'Bills',
    'receipt_long',
    0xFF37474F,
  ),
  ('cat_travel', 'expense', 'Travel', null, 'flight', 0xFF2E7D32),
  (SeedIds.otherExpense, 'expense', 'Other', null, 'more_horiz', 0xFF795548),
  ('cat_salary', 'income', 'Salary', null, 'work', 0xFF2E7D32),
  ('cat_freelance', 'income', 'Freelance', null, 'laptop', 0xFF00897B),
  (
    'cat_invest_income',
    'income',
    'Investment Income',
    'Investing',
    'trending_up',
    0xFF1565C0,
  ),
  ('cat_gift', 'income', 'Gifts', null, 'card_giftcard', 0xFF6A1B9A),
  (
    SeedIds.otherIncome,
    'income',
    'Other Income',
    'Other',
    'payments',
    0xFF795548,
  ),
];

/// Inserts the rows every new database starts with.
///
/// Runs inside the `onCreate` migration, so a database either has all of
/// them or does not exist.
Future<void> seedDatabase(AppDatabase db, DateTime now) async {
  final ts = now.toUtc().millisecondsSinceEpoch ~/ 1000;
  final today = LocalDate.of(now);

  await db.batch((batch) {
    batch
      ..insert(
        db.appMeta,
        AppMetaCompanion.insert(
          id: const Value(1),
          installId: const Uuid().v4(),
          createdAt: ts,
          createdSchemaVersion: db.schemaVersion,
        ),
      )
      ..insert(
        db.appSettings,
        AppSettingsCompanion.insert(id: const Value(1), updatedAt: ts),
      )
      ..insert(db.authSession, AuthSessionCompanion.insert(id: const Value(1)))
      ..insertAll(db.accounts, [
        AccountsCompanion.insert(
          id: SeedIds.cash,
          name: 'Cash',
          type: 'cash',
          openingDate: today,
          isDefault: const Value(true),
          createdAt: ts,
          updatedAt: ts,
        ),
        AccountsCompanion.insert(
          id: SeedIds.savings,
          name: 'Savings',
          type: 'savings',
          openingDate: today,
          sortOrder: const Value(1),
          createdAt: ts,
          updatedAt: ts,
        ),
        AccountsCompanion.insert(
          id: SeedIds.investments,
          name: 'Investments',
          type: 'investment',
          openingDate: today,
          sortOrder: const Value(2),
          createdAt: ts,
          updatedAt: ts,
        ),
      ])
      ..insertAll(db.categories, [
        for (final (index, c) in _categories.indexed)
          CategoriesCompanion.insert(
            id: c.$1,
            kind: c.$2,
            name: c.$3,
            shortName: Value(c.$4),
            iconKey: c.$5,
            colorArgb: c.$6,
            sortOrder: Value(index),
            isSystem: Value(
              c.$1 == SeedIds.otherExpense || c.$1 == SeedIds.otherIncome,
            ),
            createdAt: ts,
            updatedAt: ts,
          ),
      ]);
  });
}
