import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart'
    hide AppSettings;
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/accounts/data/drift_account_repository.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/data/drift_category_repository.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late DriftAccountRepository accounts;
  late DriftCategoryRepository categories;
  late DriftSettingsRepository settings;
  late DriftTransactionRepository transactions;

  setUp(() {
    db = newTestDatabase();
    accounts = DriftAccountRepository(db);
    categories = DriftCategoryRepository(db);
    settings = DriftSettingsRepository(db);
    transactions = DriftTransactionRepository(db);
  });
  tearDown(() => db.close());

  Future<T> atTestNow<T>(Future<T> Function() body) =>
      withClock(testClock, body);

  group('accounts', () {
    Future<Account> byName(String name) async =>
        (await accounts.watchAccounts(includeArchived: true).first).firstWhere(
          (a) => a.name == name,
        );

    test(
      'create adds an account whose balance starts at the opening balance',
      () async {
        final result = await atTestNow(
          () => accounts.create(
            name: ' Wallet ',
            type: AccountType.cash,
            openingBalanceMinor: 25000,
          ),
        );
        expect(result.isOk, isTrue);
        final wallet = await byName('Wallet');
        expect(wallet.balanceMinor, 25000);
        expect(wallet.isDefault, isFalse);
      },
    );

    test('duplicate and empty names are rejected', () async {
      final duplicate = await atTestNow(
        () => accounts.create(
          name: 'CASH',
          type: AccountType.cash,
          openingBalanceMinor: 0,
        ),
      );
      expect(duplicate.failureOrNull, isA<ConflictFailure>());
      final empty = await atTestNow(
        () => accounts.create(
          name: '  ',
          type: AccountType.cash,
          openingBalanceMinor: 0,
        ),
      );
      expect(empty.failureOrNull, isA<ValidationFailure>());
    });

    test(
      'update changes the opening balance and therefore the balance',
      () async {
        await atTestNow(() => transactions.create(expense(1000)));
        await accounts.update(
          'acc_cash',
          name: 'Main',
          type: AccountType.cash,
          openingBalanceMinor: 50000,
        );
        final main = await byName('Main');
        expect(main.balanceMinor, 49000);
      },
    );

    test('setDefault moves the flag', () async {
      expect((await accounts.setDefault('acc_savings')).isOk, isTrue);
      final all = await accounts.watchAccounts().first;
      expect(all.where((a) => a.isDefault).single.id, 'acc_savings');
      expect((await accounts.setDefault('missing')).isOk, isFalse);
      expect(
        (await accounts.watchAccounts().first).where((a) => a.isDefault),
        hasLength(1),
        reason: 'a failed change rolls back',
      );
    });

    test(
      'archive hides from the default list; the default cannot be archived',
      () async {
        expect(
          (await accounts.setArchived(
            'acc_cash',
            archived: true,
          )).failureOrNull,
          isA<ConflictFailure>(),
        );
        expect(
          (await accounts.setArchived('acc_invest', archived: true)).isOk,
          isTrue,
        );
        expect(await accounts.watchAccounts().first, hasLength(2));
        expect(
          await accounts.watchAccounts(includeArchived: true).first,
          hasLength(3),
        );
        await accounts.setArchived('acc_invest', archived: false);
        expect(await accounts.watchAccounts().first, hasLength(3));
      },
    );

    test('delete only works for unused, non-default accounts', () async {
      await atTestNow(() => transactions.create(transfer(100)));
      expect(
        (await accounts.delete('acc_cash')).failureOrNull,
        isA<ConflictFailure>(),
      );
      expect(
        (await accounts.delete('acc_savings')).failureOrNull,
        isA<ConflictFailure>(),
      );
      expect((await accounts.delete('acc_invest')).isOk, isTrue);
      expect(
        (await accounts.delete('acc_invest')).failureOrNull,
        isA<NotFoundFailure>(),
      );
    });
  });

  group('categories', () {
    test('lists by kind in display order', () async {
      final expense = await categories
          .watchCategories(CategoryKind.expense)
          .first;
      expect(expense.first.name, 'Food & Dining');
      expect(expense.first.label, 'Food');
      expect(expense.last.name, 'Other');
      final income = await categories
          .watchCategories(CategoryKind.income)
          .first;
      expect(income.map((c) => c.name), contains('Salary'));
    });

    test(
      'create appends; same name is allowed in the other kind only',
      () async {
        final ok = await categories.create(
          kind: CategoryKind.expense,
          name: 'Pets',
          iconKey: 'pets',
          colorArgb: 0xFF112233,
        );
        expect(ok.isOk, isTrue);
        expect(
          (await categories.watchCategories(CategoryKind.expense).first)
              .last
              .name,
          'Pets',
        );

        final duplicate = await categories.create(
          kind: CategoryKind.expense,
          name: 'pets',
          iconKey: 'pets',
          colorArgb: 0,
        );
        expect(duplicate.failureOrNull, isA<ConflictFailure>());
        final otherKind = await categories.create(
          kind: CategoryKind.income,
          name: 'Pets',
          iconKey: 'pets',
          colorArgb: 0,
        );
        expect(otherKind.isOk, isTrue);
      },
    );

    test('update renames and applies to existing transactions', () async {
      final id = (await atTestNow(
        () => transactions.create(expense(100)),
      )).valueOrNull!;
      await categories.update(
        'cat_food',
        name: 'Groceries',
        iconKey: 'shopping_basket',
        colorArgb: 1,
      );
      final entry = (await transactions.getById(id))!;
      expect(entry.categoryName, 'Groceries');
      expect(entry.iconKey, 'shopping_basket');
      final food =
          (await categories.watchCategories(CategoryKind.expense).first).first;
      expect(food.label, 'Groceries', reason: 'short name is cleared');
    });

    test(
      'archive hides from pickers; system categories are protected',
      () async {
        expect(
          (await categories.setArchived('cat_travel', archived: true)).isOk,
          isTrue,
        );
        expect(
          await categories.watchCategories(CategoryKind.expense).first,
          hasLength(7),
        );
        expect(
          await categories
              .watchCategories(CategoryKind.expense, includeArchived: true)
              .first,
          hasLength(8),
        );
        expect(
          (await categories.setArchived(
            'cat_other',
            archived: true,
          )).failureOrNull,
          isA<ConflictFailure>(),
        );
      },
    );

    test('watchTopCategories ranks active categories by recent use', () async {
      await atTestNow(() async {
        // 3 recent uses of Travel, 1 recent use of Transport, 1 old use of Bills.
        for (var i = 0; i < 3; i++) {
          await transactions.create(
            expense(100, categoryId: 'cat_travel', at: DateTime(2026, 7, 20)),
          );
        }
        await transactions.create(
          expense(100, categoryId: 'cat_transport', at: DateTime(2026, 7, 1)),
        );
        await transactions.create(
          expense(100, categoryId: 'cat_bills', at: DateTime(2026, 1, 1)),
        );

        final top = await categories
            .watchTopCategories(
              CategoryKind.expense,
              since: '2026-04-27',
              limit: 3,
            )
            .first;
        expect(top.map((c) => c.id), [
          'cat_travel',
          'cat_transport',
          'cat_food',
        ]);

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        final fromProvider = await firstAsyncData(
          container,
          topCategoriesProvider(CategoryKind.expense),
        );
        expect(fromProvider.first.id, 'cat_travel');
        expect(fromProvider, hasLength(8));
      });
    });
  });

  group('settings', () {
    test('defaults and simple toggles', () async {
      var current = await settings.get();
      expect(current.currency, Currency.usd);
      expect(current.onboardingSeen, isFalse);
      expect(current.biometricEnabled, isFalse);
      expect(current.notificationsEnabled, isTrue);

      await settings.setOnboardingSeen();
      await settings.setBiometricEnabled(enabled: true);
      await settings.setNotificationsEnabled(enabled: false);
      current = await settings.watch().first;
      expect(current.onboardingSeen, isTrue);
      expect(current.biometricEnabled, isTrue);
      expect(current.notificationsEnabled, isFalse);
    });

    test(
      'currency can change freely between equal-decimal currencies',
      () async {
        await atTestNow(() => transactions.create(expense(100)));
        expect(
          (await settings.setCurrency(Currency.byCode('INR'))).isOk,
          isTrue,
        );
        expect((await settings.get()).currency.code, 'INR');
      },
    );

    test(
      'currency with other decimals is blocked once transactions exist',
      () async {
        final yen = Currency.byCode('JPY');
        expect((await settings.setCurrency(yen)).isOk, isTrue);
        await settings.setCurrency(Currency.usd);
        await atTestNow(() => transactions.create(expense(100)));
        expect(
          (await settings.setCurrency(yen)).failureOrNull,
          isA<ConflictFailure>(),
        );
        expect((await settings.get()).currency, Currency.usd);
      },
    );
  });
}
