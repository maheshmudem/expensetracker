import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/templates/application/template_providers.dart';
import 'package:expensetracker/features/templates/data/drift_template_repository.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

void main() {
  group('Template domain', () {
    test('toDraft applies amount override, fallback account, and guards', () {
      const coffee = TransactionTemplate(
        id: 't1',
        name: 'Morning Coffee',
        type: TransactionType.expense,
        amountMinor: 450,
        categoryId: 'cat_food',
        merchant: 'Blue Bottle',
        note: 'Oat latte',
        useCount: 3,
        colorArgb: 0xFFEF6C00,
      );
      expect(coffee.color.toARGB32(), 0xFFEF6C00);

      final draft = coffee.toDraft(
        occurredAt: testNow,
        fallbackAccountId: 'acc_cash',
      )!;
      expect(draft.amountMinor, 450);
      expect(draft.accountId, 'acc_cash');
      expect(draft.categoryId, 'cat_food');
      expect(draft.merchant, 'Blue Bottle');

      final overridden = coffee.toDraft(
        occurredAt: testNow,
        fallbackAccountId: 'acc_cash',
        amountMinor: 600,
      )!;
      expect(overridden.amountMinor, 600);

      // Missing amount returns null; non-positive override returns null.
      const askAmount = TransactionTemplate(
        id: 't2',
        name: 'Groceries',
        type: TransactionType.expense,
        categoryId: 'cat_food',
        useCount: 0,
      );
      expect(
        askAmount.toDraft(occurredAt: testNow, fallbackAccountId: 'acc_cash'),
        isNull,
      );
      expect(
        askAmount.toDraft(
          occurredAt: testNow,
          fallbackAccountId: 'acc_cash',
          amountMinor: 0,
        ),
        isNull,
      );
      expect(
        askAmount.toDraft(
          occurredAt: testNow,
          fallbackAccountId: 'acc_cash',
          amountMinor: 2500,
        ),
        isNotNull,
      );

      // Missing category on expense returns null.
      const noCat = TransactionTemplate(
        id: 't3',
        name: 'Incomplete',
        type: TransactionType.expense,
        amountMinor: 500,
        useCount: 0,
      );
      expect(
        noCat.toDraft(occurredAt: testNow, fallbackAccountId: 'acc_cash'),
        isNull,
      );

      // Transfer requires two distinct accounts.
      const validTransfer = TransactionTemplate(
        id: 't4',
        name: 'Save',
        type: TransactionType.transfer,
        amountMinor: 10000,
        accountId: 'acc_cash',
        transferAccountId: 'acc_savings',
        useCount: 1,
      );
      final transferDraft = validTransfer.toDraft(
        occurredAt: testNow,
        fallbackAccountId: 'acc_invest',
      )!;
      expect(transferDraft.accountId, 'acc_cash');
      expect(transferDraft.transferAccountId, 'acc_savings');

      const sameAccountTransfer = TransactionTemplate(
        id: 't5',
        name: 'Bad',
        type: TransactionType.transfer,
        amountMinor: 1000,
        transferAccountId: 'acc_cash',
        useCount: 0,
      );
      expect(
        sameAccountTransfer.toDraft(
          occurredAt: testNow,
          fallbackAccountId: 'acc_cash',
        ),
        isNull,
      );
    });

    test('TemplateDraft validation rejects bad inputs', () {
      expect(
        templateDraft('   ').validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'name'),
      );
      expect(
        templateDraft('a' * 31).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'name'),
      );
      expect(
        templateDraft('Coffee', amountMinor: 0).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'amount'),
      );
      expect(
        templateDraft(
          'Same',
          type: TransactionType.transfer,
          accountId: 'acc_cash',
          transferAccountId: 'acc_cash',
        ).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'account'),
      );
      expect(
        templateDraft('Long', merchant: 'm' * 81).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'merchant'),
      );
      expect(
        templateDraft('Long', note: 'n' * 501).validate(),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'note'),
      );
      expect(templateDraft('Valid', amountMinor: null).validate(), isNull);
    });
  });

  group('DriftTemplateRepository', () {
    late AppDatabase db;
    late DriftTemplateRepository repo;

    setUp(() {
      db = newTestDatabase();
      repo = DriftTemplateRepository(db);
    });
    tearDown(() => db.close());

    Future<T> atTestNow<T>(Future<T> Function() body) =>
        withClock(testClock, body);

    test('CRUD, markUsed ordering, reorder and category-kind check', () async {
      await atTestNow(() async {
        // Wrong category kind is rejected.
        final badKind = await repo.create(
          templateDraft('Bad', categoryId: 'cat_salary'),
        );
        expect(badKind.failureOrNull, isA<ValidationFailure>());

        final idA = (await repo.create(
          templateDraft('Lunch', merchant: 'Cafe'),
        )).valueOrNull!;
        final idB = (await repo.create(
          templateDraft('Coffee', amountMinor: 450),
        )).valueOrNull!;
        final idC = (await repo.create(
          templateDraft(
            'Savings Transfer',
            type: TransactionType.transfer,
            amountMinor: 5000,
            accountId: 'acc_cash',
            transferAccountId: 'acc_savings',
          ),
        )).valueOrNull!;

        // Initially sort_order = 0, use_count = 0 -> ordered alphabetically.
        var list = await repo.watchTemplates().first;
        expect(list.map((t) => t.name), [
          'Coffee',
          'Lunch',
          'Savings Transfer',
        ]);
        expect(list.first.categoryName, 'Food & Dining');

        // markUsed promotes Lunch to the top (higher use_count).
        await repo.markUsed(idA);
        await repo.markUsed(idA);
        await repo.markUsed(idB);
        list = await repo.watchTemplates().first;
        expect(list.map((t) => (t.name, t.useCount)), [
          ('Lunch', 2),
          ('Coffee', 1),
          ('Savings Transfer', 0),
        ]);

        // Explicit reorder takes precedence over use_count.
        expect((await repo.reorder([idC, idB, idA])).isOk, isTrue);
        list = await repo.watchTemplates().first;
        expect(list.map((t) => t.name), [
          'Savings Transfer',
          'Coffee',
          'Lunch',
        ]);

        // Update and delete.
        expect(
          (await repo.update(
            idB,
            templateDraft('Espresso', amountMinor: 350),
          )).isOk,
          isTrue,
        );
        expect(
          (await repo.update('missing', templateDraft('X'))).failureOrNull,
          isA<NotFoundFailure>(),
        );
        expect((await repo.delete(idC)).isOk, isTrue);
        expect(
          (await repo.delete('missing')).failureOrNull,
          isA<NotFoundFailure>(),
        );

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);
        final viaProvider = await firstAsyncData(container, templatesProvider);
        expect(viaProvider.map((t) => t.name), ['Espresso', 'Lunch']);
      });
    });
  });
}
