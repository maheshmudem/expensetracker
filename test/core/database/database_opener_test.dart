import 'dart:io';

import 'package:expensetracker/core/database/database_opener.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/security/db_key_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_database.dart';

void main() {
  late Directory dir;
  late InMemorySecureStore store;
  late DatabaseOpener opener;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('et_opener_');
    store = InMemorySecureStore();
    opener = DatabaseOpener(
      keyStore: DbKeyStore(store),
      directory: () async => dir,
    );
  });

  tearDown(() {
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows can keep the file locked for a moment; the OS cleans temp.
    }
  });

  File dbFile() => File('${dir.path}/${DatabaseOpener.fileName}');

  Matcher storageFailure(StorageFailureReason reason) =>
      throwsA(isA<StorageFailure>().having((f) => f.reason, 'reason', reason));

  test(
    'first launch creates a key and an encrypted, seeded database',
    () async {
      final db = await opener.open();
      expect(await db.select(db.categories).get(), hasLength(13));
      await db.close();

      final key = store.values[DbKeyStore.keyName];
      expect(key, matches(RegExp(r'^[0-9a-f]{64}$')));

      final header = String.fromCharCodes(dbFile().readAsBytesSync().take(15));
      expect(header, isNot('SQLite format 3'));
    },
  );

  test('reopens existing data with the stored key', () async {
    var db = await opener.open();
    await db.customStatement(
      "UPDATE app_settings SET currency_code = 'INR', updated_at = 1",
    );
    await db.close();

    db = await opener.open();
    final settings = await db.select(db.appSettings).getSingle();
    expect(settings.currencyCode, 'INR');
    await db.close();
  });

  test('missing key with existing file fails and keeps the file', () async {
    await (await opener.open()).close();
    store.values.clear();

    await expectLater(
      opener.open(),
      storageFailure(StorageFailureReason.keyMissing),
    );
    expect(dbFile().existsSync(), isTrue);
    expect(store.values, isEmpty, reason: 'no new key may be created');
  });

  test('wrong key fails with openFailed and keeps the file', () async {
    await (await opener.open()).close();
    store.values[DbKeyStore.keyName] = 'ab' * 32;

    await expectLater(
      opener.open(),
      storageFailure(StorageFailureReason.openFailed),
    );
    expect(dbFile().existsSync(), isTrue);
  });

  test('stale key without a file is replaced', () async {
    store.values[DbKeyStore.keyName] = 'cd' * 32;
    await (await opener.open()).close();
    expect(store.values[DbKeyStore.keyName], isNot('cd' * 32));
  });

  test('malformed stored key is treated as missing', () async {
    store.values[DbKeyStore.keyName] = 'not-a-key';
    expect(await DbKeyStore(store).read(), isNull);
  });

  test(
    'erase removes the file and the key, then a fresh start works',
    () async {
      await (await opener.open()).close();
      await opener.erase();
      expect(dbFile().existsSync(), isFalse);
      expect(store.values, isEmpty);

      final db = await opener.open();
      expect(await db.select(db.transactions).get(), isEmpty);
      await db.close();
    },
  );
}
