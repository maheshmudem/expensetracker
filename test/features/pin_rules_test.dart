import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthRules.validatePin', () {
    test('accepts valid 4, 5 and 6 digit PINs', () {
      for (final pin in [
        '2580',
        '4829',
        '1123',
        '1235',
        '1357',
        '9012',
        '48291',
        '50294',
        '482916',
        '839204',
      ]) {
        expect(AuthRules.validatePin(pin), isNull, reason: pin);
      }
    });

    test('rejects null and empty PINs', () {
      expect(AuthRules.validatePin(null), isNotNull);
      expect(AuthRules.validatePin(''), isNotNull);
    });

    test('rejects non-digit characters', () {
      for (final pin in ['12a4', '12 4', '12-4', 'abcd', '1234!', ' 2580']) {
        expect(AuthRules.validatePin(pin), isNotNull, reason: pin);
      }
    });

    test('rejects PINs shorter than minPinLength', () {
      for (final pin in ['1', '42', '482']) {
        expect(AuthRules.validatePin(pin), isNotNull, reason: pin);
      }
    });

    test('rejects PINs longer than maxPinLength', () {
      for (final pin in ['4829163', '73918245']) {
        expect(AuthRules.validatePin(pin), isNotNull, reason: pin);
      }
    });

    test('rejects repeated single-digit PINs', () {
      for (final pin in ['0000', '1111', '77777', '555555', '999999']) {
        expect(AuthRules.validatePin(pin), isNotNull, reason: pin);
      }
    });

    test('rejects ascending sequential PINs', () {
      for (final pin in ['0123', '1234', '23456', '456789', '123456']) {
        expect(AuthRules.validatePin(pin), isNotNull, reason: pin);
      }
    });

    test('rejects descending sequential PINs', () {
      for (final pin in ['3210', '4321', '65432', '987654', '654321']) {
        expect(AuthRules.validatePin(pin), isNotNull, reason: pin);
      }
    });
  });
}
