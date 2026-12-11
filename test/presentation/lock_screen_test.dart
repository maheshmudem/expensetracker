import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/lock_screen/lock_screen.dart';
import 'package:expensetracker/widget/pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

Future<void> enterPin(WidgetTester tester, String digits) async {
  for (var i = 0; i < digits.length; i++) {
    await tester.tap(find.byKey(Key('pin_key_${digits[i]}')));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await act(tester, () => tester.tap(find.byKey(const Key('pin_submit'))));
}

void main() {
  testWidgets('unlocks with PIN and triggers selection and success haptics', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftAuthRepository(
      db,
      widgetTestHasher,
    ).setPin(currentPassword: testPassword, pin: '4829');
    await DriftSettingsRepository(db).setAppLockEnabled(enabled: true);
    final biometric = FakeBiometricAuth();
    final haptics = FakeHaptics();

    await pumpApp(tester, db, biometric: biometric, haptics: haptics);
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.byType(PinPad), findsOneWidget);
    expect(find.text('Welcome back, Alex'), findsOneWidget);
    expect(biometric.prompts, 0, reason: 'biometrics are not enabled');
    expect(find.byKey(const Key('pin_biometric')), findsNothing);

    await enterPin(tester, '4829');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(haptics.calls, contains('selection'));
    expect(haptics.calls, contains('success'));

    await disposeApp(tester, db);
  });

  testWidgets('wrong PIN shows error and records warning haptic', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftAuthRepository(
      db,
      widgetTestHasher,
    ).setPin(currentPassword: testPassword, pin: '482916');
    await DriftSettingsRepository(db).setAppLockEnabled(enabled: true);
    final haptics = FakeHaptics();

    await pumpApp(tester, db, haptics: haptics);
    expect(find.byType(LockScreen), findsOneWidget);

    await enterPin(tester, '9182');
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.text('Incorrect PIN.'), findsOneWidget);
    expect(haptics.calls, contains('warning'));

    // Typing a fresh 6-digit PIN (with a backspace correction) unlocks.
    await tester.tap(find.byKey(const Key('pin_key_4')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('pin_key_8')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('pin_key_9')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('pin_backspace')));
    await tester.pump(const Duration(milliseconds: 50));
    await enterPin(tester, '2916');
    expect(find.byType(HomeScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('Use password instead fallback unlocks even when PIN is set', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftAuthRepository(
      db,
      widgetTestHasher,
    ).setPin(currentPassword: testPassword, pin: '2580');
    await DriftSettingsRepository(db).setAppLockEnabled(enabled: true);

    await pumpApp(tester, db);
    expect(find.byType(PinPad), findsOneWidget);

    await act(tester, () => tester.tap(find.text('Use password instead')));
    expect(find.byKey(const Key('lock_password_field')), findsOneWidget);
    expect(find.text('Use PIN instead'), findsOneWidget);

    // Can toggle back to PIN and back to password again.
    await act(tester, () => tester.tap(find.text('Use PIN instead')));
    expect(find.byType(PinPad), findsOneWidget);
    await act(tester, () => tester.tap(find.text('Use password instead')));

    await tester.enterText(
      find.byKey(const Key('lock_password_field')),
      testPassword,
    );
    await act(tester, () => tester.tap(find.text('Unlock with password')));
    expect(find.byType(HomeScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('biometric prompt runs on entry and via PinPad button', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftAuthRepository(
      db,
      widgetTestHasher,
    ).setPin(currentPassword: testPassword, pin: '2580');
    await DriftSettingsRepository(db).setBiometricEnabled(enabled: true);
    final biometric = FakeBiometricAuth()..passes = false;

    await pumpApp(tester, db, biometric: biometric);
    expect(find.byType(LockScreen), findsOneWidget);
    expect(biometric.prompts, 1, reason: 'auto-prompted on entry');
    expect(find.byType(PinPad), findsOneWidget);
    expect(find.byKey(const Key('pin_biometric')), findsOneWidget);

    biometric.passes = true;
    await act(tester, () => tester.tap(find.byKey(const Key('pin_biometric'))));
    expect(biometric.prompts, 2);
    expect(find.byType(HomeScreen), findsOneWidget);

    await disposeApp(tester, db);
  });
}
