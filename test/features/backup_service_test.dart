import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/database/database_opener.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/security/db_key_store.dart';
import 'package:expensetracker/features/backup/data/backup_service.dart';
import 'package:expensetracker/features/backup/domain/csv_encoder.dart';
import 'package:expensetracker/features/tags/data/drift_tag_repository.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_database.dart';

const _passphrase = 'a long backup passphrase';

void main() {
  late Directory dir;
  late Directory out;
  late InMemorySecureStore store;
  late DatabaseOpener opener;
  late BackupService service;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('et_backup_');
    out = Directory('${dir.path}/out')..createSync();
    store = InMemorySecureStore();
    opener = DatabaseOpener(
      keyStore: DbKeyStore(store),
      directory: () async => Directory('${dir.path}/data'),
    );
    service = BackupService(opener: opener, hasher: fastHasher);
  });

  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows may still hold a handle; the OS cleans temp.
    }
  });

  Future<AppDatabase> openWithExpenses(List<int> amounts) async {
    final db = await opener.open();
    final repo = DriftTransactionRepository(db);
    for (final amount in amounts) {
      await withClock(testClock, () => repo.create(expense(amount)));
    }
    return db;
  }

  Future<File> backupOf(AppDatabase db) async {
    final result = await withClock(
      testClock,
      () =>
          service.createBackup(db: db, passphrase: _passphrase, directory: out),
    );
    expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
    return result.valueOrNull!;
  }

  Future<int> transactionCount() async {
    final db = await opener.open();
    final count = await db.transactionCount().getSingle();
    await db.close();
    return count;
  }

  Matcher backupFailure(BackupFailureReason reason) =>
      isA<BackupFailure>().having((f) => f.reason, 'reason', reason);

  test('schema version constant matches the database', () async {
    final db = newTestDatabase();
    expect(backupSchemaVersion, db.schemaVersion);
    await db.close();
  });

  test('backup has a readable header and an unreadable payload', () async {
    final db = await openWithExpenses([7342]);
    final file = await backupOf(db);
    await db.close();

    expect(file.path, endsWith('.etbak'));
    final bytes = file.readAsBytesSync();
    expect(ascii.decode(bytes.sublist(0, 5)), 'ETBK1');
    final length = ByteData.sublistView(bytes, 5, 9).getUint32(0);
    final header = jsonDecode(utf8.decode(bytes.sublist(9, 9 + length))) as Map;
    expect(header['schemaVersion'], 2);
    expect((header['kdf'] as Map)['name'], 'argon2id');

    final text = latin1.decode(bytes);
    expect(text, isNot(contains('SQLite format 3')));
    expect(text, isNot(contains('Food & Dining')));
    expect(text, isNot(contains(_passphrase)));
    expect(
      out.listSync().whereType<File>(),
      hasLength(1),
      reason: 'no temp left',
    );
  });

  test('restore brings back the data from the time of the backup', () async {
    final db = await openWithExpenses([100, 200]);
    final file = await backupOf(db);
    final repo = DriftTransactionRepository(db);
    await withClock(testClock, () => repo.create(expense(300)));
    expect(await db.transactionCount().getSingle(), 3);

    final result = await service.restore(
      backup: file,
      passphrase: _passphrase,
      closeLive: db.close,
    );
    expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
    expect(await transactionCount(), 2);

    final reopened = await opener.open();
    final meta = await reopened.select(reopened.appMeta).getSingle();
    expect(meta.lastRestoreAt, isNotNull);
    await reopened.close();
  });

  test(
    'restore works on a new device with no key (key-lost recovery)',
    () async {
      final db = await openWithExpenses([100, 200, 300]);
      final file = await backupOf(db);
      await db.close();
      final oldKey = store.values[DbKeyStore.keyName];

      await opener.erase();
      expect(store.values, isEmpty);

      final result = await service.restore(
        backup: file,
        passphrase: _passphrase,
        closeLive: () async {},
      );
      expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
      expect(store.values[DbKeyStore.keyName], isNot(oldKey));
      expect(await transactionCount(), 3);
    },
  );

  test('failed restore on a device without a key stores no key', () async {
    final db = await openWithExpenses([100]);
    final file = await backupOf(db);
    await db.close();
    await opener.erase();

    final result = await service.restore(
      backup: file,
      passphrase: 'not the passphrase',
      closeLive: () async {},
    );
    expect(result.isOk, isFalse);
    expect(store.values, isEmpty);
  });

  test('wrong passphrase fails and leaves existing data untouched', () async {
    final db = await openWithExpenses([100]);
    final file = await backupOf(db);
    final repo = DriftTransactionRepository(db);
    await withClock(testClock, () => repo.create(expense(200)));
    var closed = false;

    final result = await service.restore(
      backup: file,
      passphrase: 'not the passphrase',
      closeLive: () async => closed = true,
    );
    expect(
      result.failureOrNull,
      backupFailure(BackupFailureReason.wrongPassphrase),
    );
    expect(closed, isFalse, reason: 'live database must not be closed');
    expect(await db.transactionCount().getSingle(), 2);
    await db.close();
  });

  test('rejects files that are not backups', () async {
    final junk = File('${out.path}/junk.etbak')
      ..writeAsStringSync('hello world!');
    final empty = File('${out.path}/empty.etbak')..writeAsBytesSync([]);
    for (final file in [junk, empty]) {
      final result = await service.restore(
        backup: file,
        passphrase: _passphrase,
        closeLive: () async {},
      );
      expect(
        result.failureOrNull,
        backupFailure(BackupFailureReason.corruptFile),
      );
    }
  });

  test('rejects a damaged payload', () async {
    final db = await openWithExpenses([100]);
    final file = await backupOf(db);
    await db.close();
    final bytes = file.readAsBytesSync();
    for (var i = bytes.length - 3000; i < bytes.length - 2000; i++) {
      bytes[i] ^= 0xFF;
    }
    file.writeAsBytesSync(bytes);

    final result = await service.restore(
      backup: file,
      passphrase: _passphrase,
      closeLive: () async {},
    );
    expect(result.isOk, isFalse);
    expect(await transactionCount(), 1, reason: 'existing data survives');
  });

  test(
    'rejects a backup from a newer schema before touching anything',
    () async {
      final db = await openWithExpenses([100]);
      final file = await backupOf(db);
      await db.close();

      final bytes = file.readAsBytesSync();
      final length = ByteData.sublistView(bytes, 5, 9).getUint32(0);
      final header =
          jsonDecode(utf8.decode(bytes.sublist(9, 9 + length))) as Map
            ..['schemaVersion'] = 99;
      final newHeader = utf8.encode(jsonEncode(header));
      final rebuilt = BytesBuilder()
        ..add(bytes.sublist(0, 5))
        ..add(
          (ByteData(4)..setUint32(0, newHeader.length)).buffer.asUint8List(),
        )
        ..add(newHeader)
        ..add(bytes.sublist(9 + length));
      file.writeAsBytesSync(rebuilt.toBytes());

      final result = await service.restore(
        backup: file,
        passphrase: _passphrase,
        closeLive: () async {},
      );
      expect(
        result.failureOrNull,
        backupFailure(BackupFailureReason.newerSchema),
      );
    },
  );

  test('short passphrases are refused', () async {
    final db = await openWithExpenses([]);
    final result = await service.createBackup(
      db: db,
      passphrase: 'short',
      directory: out,
    );
    expect(result.failureOrNull, isA<ValidationFailure>());
    await db.close();
  });

  group('CSV', () {
    test('quotes commas, quotes and newlines', () {
      expect(CsvEncoder.cell('plain'), 'plain');
      expect(CsvEncoder.cell('a,b'), '"a,b"');
      expect(CsvEncoder.cell('say "hi"'), '"say ""hi"""');
      expect(CsvEncoder.cell('line1\nline2'), '"line1\nline2"');
      expect(
        CsvEncoder.encode([
          ['a', 'b'],
          ['1', '2'],
        ]),
        'a,b\r\n1,2\r\n',
      );
    });

    test('neutralises spreadsheet formulas but keeps numbers', () {
      expect(
        CsvEncoder.cell('=HYPERLINK("http://x")'),
        '"\'=HYPERLINK(""http://x"")"',
      );
      expect(CsvEncoder.cell('+SUM(A1)'), "'+SUM(A1)");
      expect(CsvEncoder.cell('@cmd'), "'@cmd");
      expect(CsvEncoder.cell('-12.50'), '-12.50');
      expect(CsvEncoder.cell('-cmd'), "'-cmd");
    });

    test('exports transactions with signed amounts and tags column', () async {
      final db = newTestDatabase();
      final repo = DriftTransactionRepository(db);
      final tagRepo = DriftTagRepository(db);
      await withClock(testClock, () async {
        final expId = (await repo.create(
          expense(7342, merchant: 'Whole Foods, Inc.', note: '=1+1'),
        )).valueOrNull!;
        final workId = (await tagRepo.create(
          name: 'Work',
          colorArgb: 0xFF1565C0,
        )).valueOrNull!;
        final taxId = (await tagRepo.create(
          name: 'Tax',
          colorArgb: 0xFF2E7D32,
        )).valueOrNull!;
        await tagRepo.setTagsFor(expId, [workId, taxId]);
        await repo.create(income(320000, merchant: 'Salary'));
      });
      final entries = await repo.watch().first;
      final csv = service.buildCsv(entries, MoneyFormatter(Currency.usd));
      final lines = const LineSplitter().convert(csv);

      expect(
        lines.first,
        'Date,Time,Type,Amount,Currency,Category,Account,To account,Merchant,Note,Tags',
      );
      expect(lines, hasLength(3));
      expect(
        csv,
        contains(
          '2026-07-26,14:30,Expense,-73.42,USD,Food & Dining,Cash,,"Whole Foods, Inc.",\'=1+1,"Tax, Work"',
        ),
      );
      expect(csv, contains('Income,3200.00,USD,Salary,Cash,,Salary,,'));
      await db.close();
    });
  });
}
