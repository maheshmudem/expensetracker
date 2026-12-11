import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/attachments/application/attachment_providers.dart';
import 'package:expensetracker/features/attachments/data/drift_attachment_repository.dart';
import 'package:expensetracker/features/attachments/domain/attachment.dart';
import 'package:expensetracker/features/tags/application/tag_providers.dart';
import 'package:expensetracker/features/tags/data/drift_tag_repository.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late DriftTagRepository tags;
  late DriftAttachmentRepository attachments;
  late DriftTransactionRepository transactions;

  setUp(() {
    db = newTestDatabase();
    tags = DriftTagRepository(db);
    attachments = DriftAttachmentRepository(db);
    transactions = DriftTransactionRepository(db);
  });
  tearDown(() => db.close());

  Future<T> atTestNow<T>(Future<T> Function() body) =>
      withClock(testClock, body);

  group('Tags', () {
    test('equality, hashCode and color', () {
      const a = Tag(id: '1', name: 'Work', colorArgb: 0xFF1565C0);
      const b = Tag(id: '1', name: 'Work', colorArgb: 0xFF1565C0);
      const c = Tag(id: '2', name: 'Work', colorArgb: 0xFF1565C0);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(c));
      expect(a.color.toARGB32(), 0xFF1565C0);
    });

    test(
      'CRUD validates length, enforces case-insensitive uniqueness',
      () async {
        await atTestNow(() async {
          expect(
            (await tags.create(name: '   ', colorArgb: 0)).failureOrNull,
            isA<ValidationFailure>(),
          );
          expect(
            (await tags.create(name: 'x' * 25, colorArgb: 0)).failureOrNull,
            isA<ValidationFailure>(),
          );

          final workId = (await tags.create(
            name: '  Work  ',
            colorArgb: 0xFF1565C0,
          )).valueOrNull!;
          final dup = await tags.create(name: 'work', colorArgb: 0xFF000000);
          expect(dup.failureOrNull, isA<ConflictFailure>());

          await tags.create(name: 'Alpha', colorArgb: 0xFF2E7D32);
          final list = await tags.watchTags().first;
          expect(list.map((t) => t.name), ['Alpha', 'Work']);

          expect(
            (await tags.update(
              workId,
              name: 'Business',
              colorArgb: 0xFF6A1B9A,
            )).isOk,
            isTrue,
          );
          expect(
            (await tags.update(
              'missing',
              name: 'Nope',
              colorArgb: 0,
            )).failureOrNull,
            isA<NotFoundFailure>(),
          );

          expect((await tags.delete(workId)).isOk, isTrue);
          expect(
            (await tags.delete('missing')).failureOrNull,
            isA<NotFoundFailure>(),
          );
        });
      },
    );

    test(
      'setTagsFor attaches tags, filters transaction watch, and re-emits on changes',
      () async {
        await atTestNow(() async {
          final t1 = (await tags.create(
            name: 'Work',
            colorArgb: 0xFF1565C0,
          )).valueOrNull!;
          final t2 = (await tags.create(
            name: 'Reimbursable',
            colorArgb: 0xFF2E7D32,
          )).valueOrNull!;

          final tx1 = (await transactions.create(
            expense(1500, merchant: 'Lunch'),
          )).valueOrNull!;
          final tx2 = (await transactions.create(
            expense(800, merchant: 'Snack'),
          )).valueOrNull!;

          // Watch stream re-emits when tags are attached to a transaction.
          final stream = transactions.watch();
          final expectation = expectLater(
            stream.map(
              (list) => list.firstWhere((e) => e.id == tx1).tags.length,
            ),
            emitsInOrder([0, 2, 1]),
          );
          await pumpEventQueue();
          // Duplicate tag ids in input are safely deduplicated.
          expect((await tags.setTagsFor(tx1, [t1, t2, t1])).isOk, isTrue);
          await pumpEventQueue();
          // Deleting a tag removes it from the transaction and re-emits watch.
          expect((await tags.delete(t2)).isOk, isTrue);
          await expectation;

          final fetched = (await transactions.getById(tx1))!;
          expect(fetched.tags.map((t) => t.name), ['Work']);
          expect(await tags.tagsFor(tx1), hasLength(1));
          expect(await tags.tagsFor(tx2), isEmpty);

          // Filtering by tagId returns only matching transactions.
          const filter = TransactionFilter();
          final taggedFilter = filter.copyWith(tagId: t1);
          expect(taggedFilter.hasFilters, isTrue);
          expect(taggedFilter.copyWith(clearTag: true).hasFilters, isFalse);
          expect(taggedFilter, TransactionFilter(tagId: t1));
          expect(taggedFilter.hashCode, TransactionFilter(tagId: t1).hashCode);

          final filtered = await transactions.watch(filter: taggedFilter).first;
          expect(filtered.map((e) => e.id), [tx1]);

          // Hard-deleting (purging) the transaction cascades transaction_tags.
          await transactions.delete(tx1);
          await withClock(
            Clock.fixed(testNow.add(const Duration(days: 31))),
            () => transactions.purgeDeleted(const Duration(days: 30)),
          );
          expect(await db.select(db.transactionTags).get(), isEmpty);
        });
      },
    );
  });

  group('Attachments', () {
    test('AttachmentRules validates size and MIME types', () {
      expect(
        AttachmentRules.validate(Uint8List(0), 'image/jpeg'),
        isA<ValidationFailure>(),
      );
      expect(
        AttachmentRules.validate(
          Uint8List(AttachmentRules.maxBytes + 1),
          'image/png',
        ),
        isA<ValidationFailure>(),
      );
      expect(
        AttachmentRules.validate(Uint8List.fromList([1, 2, 3]), 'image/gif'),
        isA<ValidationFailure>(),
      );
      expect(
        AttachmentRules.validate(
          Uint8List(AttachmentRules.maxBytes),
          'image/jpeg',
        ),
        isNull,
      );
      expect(
        AttachmentRules.validate(Uint8List.fromList([1, 2, 3]), 'image/png'),
        isNull,
      );
    });

    test(
      'add, watchFor, delete, attachmentCount reactivity and cascade on tx purge',
      () async {
        await atTestNow(() async {
          final txId = (await transactions.create(
            expense(4200, merchant: 'Hardware Store'),
          )).valueOrNull!;

          final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);

          final txStream = transactions.watch();
          final expectation = expectLater(
            txStream.map((list) => list.single.attachmentCount),
            emitsInOrder([0, 1, 0]),
          );
          await pumpEventQueue();
          final attId = (await attachments.add(
            txId,
            bytes,
            'image/jpeg',
          )).valueOrNull!;
          await pumpEventQueue();

          final stored = await attachments.watchFor(txId).first;
          expect(stored, hasLength(1));
          expect(stored.single.bytes, bytes);
          expect(stored.single.mimeType, 'image/jpeg');
          expect((await transactions.getById(txId))!.attachmentCount, 1);

          expect((await attachments.delete(attId)).isOk, isTrue);
          await expectation;

          expect(
            (await attachments.delete('missing')).failureOrNull,
            isA<NotFoundFailure>(),
          );

          // Add another attachment and verify cascade when transaction is purged.
          expect(
            (await attachments.add(txId, bytes, 'image/png')).isOk,
            isTrue,
          );
          await transactions.delete(txId);
          await withClock(
            Clock.fixed(testNow.add(const Duration(days: 31))),
            () => transactions.purgeDeleted(const Duration(days: 30)),
          );
          expect(await db.select(db.attachments).get(), isEmpty);
        });
      },
    );

    test('tag and attachment providers read from the database', () async {
      await atTestNow(() async {
        final txId = (await transactions.create(expense(100))).valueOrNull!;
        final tagId = (await tags.create(
          name: 'Trip',
          colorArgb: 0xFF00838F,
        )).valueOrNull!;
        await tags.setTagsFor(txId, [tagId]);
        await attachments.add(txId, Uint8List.fromList([1, 2, 3]), 'image/png');

        final container = ProviderContainer(
          overrides: [appDatabaseProvider.overrideWithValue(db)],
        );
        addTearDown(container.dispose);

        expect(await firstAsyncData(container, tagsProvider), hasLength(1));
        expect(
          await container.read(transactionTagsProvider(txId).future),
          hasLength(1),
        );
        expect(
          await firstAsyncData(container, attachmentsProvider(txId)),
          hasLength(1),
        );
      });
    });
  });
}
