import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:hashlib/hashlib.dart';

/// Hashes and verifies passwords with Argon2id.
///
/// Stored form: `argon2id$m=19456,t=2,p=1$<salt b64>$<hash b64>`.
/// Work runs in a background isolate so the UI never freezes.
class PasswordHasher {
  /// Creates a hasher. Defaults follow the OWASP minimum for Argon2id;
  /// tests pass small values to stay fast.
  const PasswordHasher({
    this.memoryKb = 19456,
    this.iterations = 2,
    this.parallelism = 1,
    this.useIsolate = true,
  });

  /// Memory cost in KiB.
  final int memoryKb;

  /// Time cost.
  final int iterations;

  /// Degree of parallelism.
  final int parallelism;

  /// Whether hashing runs in a background isolate. Widget tests turn this
  /// off because isolates do not complete inside the fake-async test zone.
  final bool useIsolate;

  Future<T> _run<T>(T Function() work) =>
      useIsolate ? Isolate.run(work) : Future<T>.sync(work);

  static const int _saltLength = 16;
  static const int _hashLength = 32;

  /// Hashes [password] with a fresh random salt.
  Future<String> hash(String password) {
    final salt = randomBytes(_saltLength);
    final (m, t, p) = (memoryKb, iterations, parallelism);
    return _run(() {
      final digest = _derive(password, salt, m, t, p, _hashLength);
      return 'argon2id\$m=$m,t=$t,p=$p'
          '\$${base64.encode(salt)}\$${base64.encode(digest)}';
    });
  }

  /// Whether [password] matches [encoded]. Malformed input yields `false`.
  Future<bool> verify(String password, String encoded) async {
    final parsed = _Encoded.tryParse(encoded);
    if (parsed == null) return false;
    final actual = await _run(
      () => _derive(
        password,
        parsed.salt,
        parsed.memoryKb,
        parsed.iterations,
        parsed.parallelism,
        parsed.hash.length,
      ),
    );
    return constantTimeEquals(actual, parsed.hash);
  }

  /// Whether [encoded] was made with weaker parameters than the current ones.
  bool needsRehash(String encoded) {
    final parsed = _Encoded.tryParse(encoded);
    if (parsed == null) return true;
    return parsed.memoryKb < memoryKb ||
        parsed.iterations < iterations ||
        parsed.parallelism != parallelism;
  }

  /// Derives a 32-byte key (64 hex characters) from a backup [passphrase].
  Future<String> deriveHexKey(
    String passphrase,
    Uint8List salt, {
    int? memoryKb,
    int? iterations,
    int? parallelism,
  }) {
    final m = memoryKb ?? this.memoryKb;
    final t = iterations ?? this.iterations;
    final p = parallelism ?? this.parallelism;
    return _run(() {
      final bytes = _derive(passphrase, salt, m, t, p, 32);
      return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    });
  }

  /// [length] cryptographically secure random bytes.
  static Uint8List randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  /// Compares without leaking where the first difference is.
  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static Uint8List _derive(
    String secret,
    List<int> salt,
    int memoryKb,
    int iterations,
    int parallelism,
    int length,
  ) {
    return Argon2(
      parallelism: parallelism,
      memorySizeKB: memoryKb,
      iterations: iterations,
      hashLength: length,
      salt: salt,
    ).convert(utf8.encode(secret)).bytes;
  }
}

class _Encoded {
  _Encoded(
    this.memoryKb,
    this.iterations,
    this.parallelism,
    this.salt,
    this.hash,
  );

  final int memoryKb;
  final int iterations;
  final int parallelism;
  final Uint8List salt;
  final Uint8List hash;

  static final RegExp _params = RegExp(r'^m=(\d+),t=(\d+),p=(\d+)$');

  static _Encoded? tryParse(String encoded) {
    final parts = encoded.split(r'$');
    if (parts.length != 4 || parts[0] != 'argon2id') return null;
    final match = _params.firstMatch(parts[1]);
    if (match == null) return null;
    try {
      return _Encoded(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
        base64.decode(parts[2]),
        base64.decode(parts[3]),
      );
    } on FormatException {
      return null;
    }
  }
}
