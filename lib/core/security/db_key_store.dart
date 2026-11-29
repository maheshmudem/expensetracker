import 'dart:math';

import 'package:expensetracker/core/security/secure_store.dart';

/// Creates and keeps the database encryption key.
///
/// The key is 32 random bytes, hex encoded, stored only in the platform
/// keystore. It never appears in logs, the database or backups.
class DbKeyStore {
  /// Creates a key store on top of [_store].
  DbKeyStore(this._store, {Random? random})
    : _random = random ?? Random.secure();

  /// Storage entry name. Versioned so the format can change later.
  static const String keyName = 'db_key_v1';

  static final RegExp _valid = RegExp(r'^[0-9a-f]{64}$');

  final SecureStore _store;
  final Random _random;

  /// The stored key, or `null` when none exists or it is malformed.
  Future<String?> read() async {
    final value = await _store.read(keyName);
    return value != null && _valid.hasMatch(value) ? value : null;
  }

  /// Generates a new key, stores it and returns it.
  Future<String> create() async {
    final key = generateHexKey(_random);
    await _store.write(keyName, key);
    return key;
  }

  /// Stores an already generated [key] (restore on a device without one).
  Future<void> save(String key) => _store.write(keyName, key);

  /// Removes the key. Only used when the user erases all data.
  Future<void> delete() => _store.delete(keyName);

  /// 32 random bytes as 64 lowercase hex characters.
  static String generateHexKey(Random random) {
    final buffer = StringBuffer();
    for (var i = 0; i < 32; i++) {
      buffer.write(random.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
