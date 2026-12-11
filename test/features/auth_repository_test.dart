import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/security/password_hasher.dart';
import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_database.dart';

const _email = 'alex@example.com';
const _password = 'correct horse battery';

void main() {
  late AppDatabase db;
  late DriftAuthRepository auth;

  setUp(() {
    db = newTestDatabase();
    auth = DriftAuthRepository(db, fastHasher);
  });
  tearDown(() => db.close());

  Future<void> register() async {
    final result = await auth.register(
      name: 'Alex Morgan',
      email: _email,
      password: _password,
    );
    expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
  }

  Matcher authFailure(AuthFailureReason reason) =>
      isA<AuthFailure>().having((f) => f.reason, 'reason', reason);

  group('PasswordHasher', () {
    test('hashes with a random salt and verifies', () async {
      final a = await fastHasher.hash(_password);
      final b = await fastHasher.hash(_password);
      expect(a, startsWith(r'argon2id$m=64,t=1,p=1$'));
      expect(a, isNot(b), reason: 'salts differ');
      expect(a, isNot(contains(_password)));
      expect(await fastHasher.verify(_password, a), isTrue);
      expect(await fastHasher.verify('wrong', a), isFalse);
    });

    test('malformed hashes never verify', () async {
      for (final bad in [
        '',
        'plain',
        r'argon2id$x$y$z',
        r'bcrypt$m=1,t=1,p=1$AA==$AA==',
      ]) {
        expect(await fastHasher.verify(_password, bad), isFalse, reason: bad);
      }
    });

    test('detects hashes made with weaker parameters', () async {
      final weak = await fastHasher.hash(_password);
      expect(fastHasher.needsRehash(weak), isFalse);
      expect(
        const PasswordHasher(memoryKb: 128, iterations: 1).needsRehash(weak),
        isTrue,
      );
      expect(fastHasher.needsRehash('garbage'), isTrue);
    });

    test('derives a stable 64-hex key from passphrase and salt', () async {
      final salt = PasswordHasher.randomBytes(16);
      final a = await fastHasher.deriveHexKey('passphrase', salt);
      expect(a, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(await fastHasher.deriveHexKey('passphrase', salt), a);
      expect(await fastHasher.deriveHexKey('other', salt), isNot(a));
    });

    test('constant time comparison', () {
      expect(PasswordHasher.constantTimeEquals([1, 2], [1, 2]), isTrue);
      expect(PasswordHasher.constantTimeEquals([1, 2], [1, 3]), isFalse);
      expect(PasswordHasher.constantTimeEquals([1], [1, 2]), isFalse);
    });
  });

  group('AuthRules', () {
    test('validates input', () {
      expect(AuthRules.validateName(' '), isNotNull);
      expect(AuthRules.validateName('Al'), isNull);
      expect(AuthRules.validateEmail('a@b'), isNotNull);
      expect(AuthRules.validateEmail('a b@c.de'), isNotNull);
      expect(AuthRules.validateEmail(' a@b.co '), isNull);
      expect(AuthRules.validateNewPassword('1234567'), isNotNull);
      expect(AuthRules.validateNewPassword('12345678'), isNull);
      expect(AuthRules.validateNewPassword('x' * 129), isNotNull);
    });

    test('lockout starts at the fifth failure, doubles and caps', () {
      expect(AuthRules.lockoutFor(4), Duration.zero);
      expect(AuthRules.lockoutFor(5), const Duration(seconds: 30));
      expect(AuthRules.lockoutFor(6), const Duration(seconds: 60));
      expect(AuthRules.lockoutFor(9), const Duration(seconds: 480));
      expect(AuthRules.lockoutFor(10), const Duration(seconds: 900));
      expect(AuthRules.lockoutFor(99), const Duration(seconds: 900));
    });

    test('initials', () {
      UserProfile user(String name) =>
          UserProfile(displayName: name, email: _email, createdAt: testNow);
      expect(user('Alex Morgan').initials, 'AM');
      expect(user('alex').initials, 'A');
      expect(user('  Alex  van  Morgan ').initials, 'AM');
      expect(user('').initials, '?');
    });
  });

  group('repository', () {
    test('status moves from no account to signed in to signed out', () async {
      expect(await auth.currentStatus(), AuthStatus.noAccount);
      await register();
      expect(await auth.currentStatus(), AuthStatus.unlocked);
      await auth.signOut();
      expect(await auth.currentStatus(), AuthStatus.signedOut);
    });

    test('register stores a hash, never the password', () async {
      await register();
      final row = await db.select(db.userAccount).getSingle();
      expect(row.passwordHash, startsWith('argon2id'));
      expect(row.passwordHash, isNot(contains(_password)));
      expect((await auth.watchUser().first)!.displayName, 'Alex Morgan');
    });

    test('register validates and allows only one account', () async {
      final weak = await auth.register(
        name: 'A',
        email: _email,
        password: 'short',
      );
      expect(weak.failureOrNull, isA<ValidationFailure>());
      expect(await auth.currentStatus(), AuthStatus.noAccount);

      await register();
      final second = await auth.register(
        name: 'B',
        email: 'b@example.com',
        password: _password,
      );
      expect(
        second.failureOrNull,
        authFailure(AuthFailureReason.accountExists),
      );
    });

    test(
      'sign in accepts the right credentials, ignoring email case',
      () async {
        await register();
        await auth.signOut();
        final result = await auth.signIn(
          email: ' ALEX@example.com ',
          password: _password,
        );
        expect(result.isOk, isTrue);
        expect(await auth.currentStatus(), AuthStatus.unlocked);
      },
    );

    test(
      'sign in rejects wrong email or password with the same failure',
      () async {
        await register();
        await auth.signOut();
        final wrongPassword = await auth.signIn(
          email: _email,
          password: 'nope nope',
        );
        final wrongEmail = await auth.signIn(
          email: 'x@example.com',
          password: _password,
        );
        expect(
          wrongPassword.failureOrNull,
          authFailure(AuthFailureReason.invalidCredentials),
        );
        expect(
          wrongEmail.failureOrNull!.message,
          wrongPassword.failureOrNull!.message,
        );
        expect(await auth.currentStatus(), AuthStatus.signedOut);
      },
    );

    test('sign in without an account', () async {
      final result = await auth.signIn(email: _email, password: _password);
      expect(result.failureOrNull, authFailure(AuthFailureReason.noAccount));
    });

    test(
      'locks out after five failures, even for the right password',
      () async {
        await register();
        await auth.signOut();
        await withClock(testClock, () async {
          for (var i = 0; i < 5; i++) {
            await auth.signIn(email: _email, password: 'wrong wrong');
          }
          final locked = await auth.signIn(email: _email, password: _password);
          expect(
            locked.failureOrNull,
            authFailure(AuthFailureReason.lockedOut),
          );
          expect((locked.failureOrNull! as AuthFailure).lockedUntil, isNotNull);
        });
        // 31 seconds later the lockout has expired.
        await withClock(
          Clock.fixed(testNow.add(const Duration(seconds: 31))),
          () async {
            expect(
              (await auth.signIn(email: _email, password: _password)).isOk,
              isTrue,
            );
            final row = await db.select(db.userAccount).getSingle();
            expect(row.failedAttempts, 0);
            expect(row.lockoutUntil, isNull);
          },
        );
      },
    );

    test('verifyPassword checks without changing the session', () async {
      await register();
      await auth.signOut();
      expect((await auth.verifyPassword(_password)).isOk, isTrue);
      expect((await auth.verifyPassword('bad bad bad')).isOk, isFalse);
      expect(await auth.currentStatus(), AuthStatus.signedOut);
    });

    test(
      'change password needs the current one and replaces the hash',
      () async {
        await register();
        final wrong = await auth.changePassword(
          currentPassword: 'not it',
          newPassword: 'brand new password',
        );
        expect(
          wrong.failureOrNull,
          authFailure(AuthFailureReason.invalidCredentials),
        );
        final weak = await auth.changePassword(
          currentPassword: _password,
          newPassword: 'short',
        );
        expect(weak.failureOrNull, isA<ValidationFailure>());

        final ok = await auth.changePassword(
          currentPassword: _password,
          newPassword: 'brand new password',
        );
        expect(ok.isOk, isTrue);
        expect((await auth.verifyPassword(_password)).isOk, isFalse);
        expect((await auth.verifyPassword('brand new password')).isOk, isTrue);
      },
    );

    test('successful sign in upgrades a weak hash', () async {
      await register();
      final before = (await db.select(db.userAccount).getSingle()).passwordHash;
      final stronger = DriftAuthRepository(
        db,
        const PasswordHasher(memoryKb: 128, iterations: 1),
      );
      expect(
        (await stronger.signIn(email: _email, password: _password)).isOk,
        isTrue,
      );
      final after = (await db.select(db.userAccount).getSingle()).passwordHash;
      expect(after, isNot(before));
      expect(after, contains('m=128'));
    });

    test('update profile validates and saves', () async {
      await register();
      expect((await auth.updateProfile(name: '', email: _email)).isOk, isFalse);
      expect(
        (await auth.updateProfile(
          name: 'Sam Lee',
          email: 'sam@example.com',
        )).isOk,
        isTrue,
      );
      final user = (await auth.watchUser().first)!;
      expect(user.displayName, 'Sam Lee');
      expect(user.email, 'sam@example.com');
    });

    test('setPin validates PIN, checks password and stores a hash', () async {
      await register();
      expect(await auth.hasPin(), isFalse);
      expect(await auth.watchHasPin().first, isFalse);

      final weak = await auth.setPin(currentPassword: _password, pin: '1234');
      expect(
        weak.failureOrNull,
        isA<ValidationFailure>().having((f) => f.field, 'field', 'pin'),
      );
      expect(await auth.hasPin(), isFalse);

      final wrongPassword = await auth.setPin(
        currentPassword: 'wrong password',
        pin: '4829',
      );
      expect(
        wrongPassword.failureOrNull,
        authFailure(AuthFailureReason.invalidCredentials),
      );
      expect(await auth.hasPin(), isFalse);

      final ok = await auth.setPin(currentPassword: _password, pin: '4829');
      expect(ok.isOk, isTrue, reason: '${ok.failureOrNull}');
      expect(await auth.hasPin(), isTrue);
      expect(await auth.watchHasPin().first, isTrue);

      final row = await db.select(db.userAccount).getSingle();
      expect(row.pinHash, isNotNull);
      expect(row.pinHash, startsWith('argon2id'));
      expect(row.pinHash, isNot(contains('4829')));
      expect(row.failedAttempts, 0);
    });

    test(
      'verifyPin accepts matching PIN and rejects wrong or unset PIN',
      () async {
        await register();
        final unset = await auth.verifyPin('4829');
        expect(
          unset.failureOrNull,
          authFailure(AuthFailureReason.invalidCredentials),
        );

        await auth.setPin(currentPassword: _password, pin: '482916');
        expect((await auth.verifyPin('482916')).isOk, isTrue);

        final wrong = await auth.verifyPin('482915');
        expect(
          wrong.failureOrNull,
          authFailure(AuthFailureReason.invalidCredentials),
        );
      },
    );

    test('PIN and password failures share one lockout counter', () async {
      await register();
      await auth.setPin(currentPassword: _password, pin: '4829');

      await withClock(testClock, () async {
        for (var i = 0; i < 3; i++) {
          expect((await auth.verifyPassword('wrong password')).isOk, isFalse);
        }
        for (var i = 0; i < 2; i++) {
          expect((await auth.verifyPin('9991')).isOk, isFalse);
        }

        // Fifth failure triggers lockout for both PIN and password.
        final lockedPin = await auth.verifyPin('4829');
        expect(
          lockedPin.failureOrNull,
          authFailure(AuthFailureReason.lockedOut),
        );
        final lockedPassword = await auth.verifyPassword(_password);
        expect(
          lockedPassword.failureOrNull,
          authFailure(AuthFailureReason.lockedOut),
        );
      });

      // 31 seconds later lockout expires and a valid PIN resets attempts.
      await withClock(
        Clock.fixed(testNow.add(const Duration(seconds: 31))),
        () async {
          expect((await auth.verifyPin('4829')).isOk, isTrue);
          final row = await db.select(db.userAccount).getSingle();
          expect(row.failedAttempts, 0);
          expect(row.lockoutUntil, isNull);
        },
      );
    });

    test('removePin clears PIN while password keeps working', () async {
      await register();
      await auth.setPin(currentPassword: _password, pin: '4829');
      expect(await auth.hasPin(), isTrue);

      final removed = await auth.removePin();
      expect(removed.isOk, isTrue);
      expect(await auth.hasPin(), isFalse);
      expect(await auth.watchHasPin().first, isFalse);
      expect((await auth.verifyPin('4829')).isOk, isFalse);
      expect((await auth.verifyPassword(_password)).isOk, isTrue);
    });

    test('changePassword preserves an existing PIN', () async {
      await register();
      await auth.setPin(currentPassword: _password, pin: '2580');

      final changed = await auth.changePassword(
        currentPassword: _password,
        newPassword: 'brand new password',
      );
      expect(changed.isOk, isTrue);
      expect(await auth.hasPin(), isTrue);
      expect((await auth.verifyPin('2580')).isOk, isTrue);
    });

    test('successful verifyPin upgrades a weak PIN hash', () async {
      await register();
      await auth.setPin(currentPassword: _password, pin: '4829');
      final before = (await db.select(db.userAccount).getSingle()).pinHash!;

      final stronger = DriftAuthRepository(
        db,
        const PasswordHasher(memoryKb: 128, iterations: 1),
      );
      expect((await stronger.verifyPin('4829')).isOk, isTrue);
      final after = (await db.select(db.userAccount).getSingle()).pinHash!;
      expect(after, isNot(before));
      expect(after, contains('m=128'));
    });
  });
}
