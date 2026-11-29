// Proves the encrypted SQLite build (SQLite3MultipleCiphers) is linked and
// behaves the way the database opener and the backup feature rely on.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

const _keyA =
    '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';
const _keyB =
    'ffeeddccbbaa99887766554433221100ffeeddccbbaa99887766554433221100';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('et_spike_'));
  tearDown(() => dir.deleteSync(recursive: true));

  Database openWithKey(String path, String? hexKey) {
    final db = sqlite3.open(path);
    if (hexKey != null) db.execute("PRAGMA key = 'raw:$hexKey';");
    return db;
  }

  String createEncrypted(String name, {String journal = 'DELETE'}) {
    final path = p.join(dir.path, name);
    final db = openWithKey(path, _keyA)
      ..execute('PRAGMA journal_mode = $journal;')
      ..execute('CREATE TABLE t (id INTEGER PRIMARY KEY, secret TEXT);')
      ..execute("INSERT INTO t (secret) VALUES ('whole foods 73.42');");
    db.close();
    return path;
  }

  test('cipher build is linked', () {
    final db = sqlite3.openInMemory();
    final rows = db.select('PRAGMA cipher;');
    db.close();
    expect(rows, isNotEmpty, reason: 'sqlite3mc is not linked');
  });

  test('file on disk is not plaintext', () {
    final path = createEncrypted('a.sqlite');
    final bytes = File(path).readAsBytesSync();
    expect(
      utf8.decode(bytes.take(15).toList(), allowMalformed: true),
      isNot('SQLite format 3'),
    );
    expect(latin1.decode(bytes).contains('whole foods'), isFalse);
  });

  test('opens with the right key', () {
    final path = createEncrypted('a.sqlite');
    final db = openWithKey(path, _keyA);
    expect(
      db.select('SELECT secret FROM t').single['secret'],
      'whole foods 73.42',
    );
    db.close();
  });

  test('fails without a key and with a wrong key', () {
    final path = createEncrypted('a.sqlite');
    for (final key in [null, _keyB]) {
      final db = openWithKey(path, key);
      expect(
        () => db.select('SELECT count(*) FROM sqlite_master'),
        throwsA(isA<SqliteException>()),
      );
      db.close();
    }
  });

  test('works in WAL mode', () {
    final path = createEncrypted('wal.sqlite', journal: 'WAL');
    final db = openWithKey(path, _keyA);
    expect(db.select('PRAGMA journal_mode').single.values.single, 'wal');
    expect(db.select('SELECT count(*) AS c FROM t').single['c'], 1);
    db.close();
  });

  test('VACUUM INTO copy can be rekeyed independently', () {
    final path = createEncrypted('wal.sqlite', journal: 'WAL');
    final copy = p.join(dir.path, 'copy.sqlite');

    final db = openWithKey(path, _keyA)..execute("VACUUM INTO '$copy';");
    db.close();

    final copyDb = openWithKey(copy, _keyA)
      ..select('SELECT count(*) FROM sqlite_master')
      ..execute('PRAGMA journal_mode = DELETE;')
      ..execute("PRAGMA rekey = 'raw:$_keyB';");
    copyDb.close();

    final reopened = openWithKey(copy, _keyB);
    expect(reopened.select('SELECT count(*) AS c FROM t').single['c'], 1);
    reopened.close();

    final oldKey = openWithKey(copy, _keyA);
    expect(
      () => oldKey.select('SELECT count(*) FROM sqlite_master'),
      throwsA(isA<SqliteException>()),
    );
    oldKey.close();

    // The original is untouched and still opens with its own key.
    final original = openWithKey(path, _keyA);
    expect(original.select('SELECT count(*) AS c FROM t').single['c'], 1);
    original.close();
  });
}
