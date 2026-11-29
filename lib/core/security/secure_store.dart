import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Minimal key/value store backed by the platform keystore.
///
/// An interface so tests can use an in-memory fake.
abstract interface class SecureStore {
  /// Value stored under [key], or `null`.
  Future<String?> read(String key);

  /// Stores [value] under [key], replacing any previous value.
  Future<void> write(String key, String value);

  /// Removes [key]. Does nothing when it is absent.
  Future<void> delete(String key);
}

/// [SecureStore] on Android Keystore / iOS Keychain.
class PlatformSecureStore implements SecureStore {
  /// Creates the platform store.
  const PlatformSecureStore();

  // Keychain items stay on this device and are readable after first unlock,
  // so the database can open when the app is started in the background.
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}
