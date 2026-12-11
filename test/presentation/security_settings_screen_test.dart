import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/security_settings_screen/security_settings_screen.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/pump_app.dart';

Future<void> openSecuritySettings(WidgetTester tester) async {
  final context = tester.element(find.byType(HomeScreen));
  GoRouter.of(context).push(AppRoutes.securitySettingsScreen);
  await settle(tester);
  expect(find.byType(SecuritySettingsScreen), findsOneWidget);
}

Future<void> enterPinOnPad(WidgetTester tester, String digits) async {
  for (var i = 0; i < digits.length; i++) {
    await tester.tap(find.byKey(Key('pin_key_${digits[i]}')));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await act(tester, () => tester.tap(find.byKey(const Key('pin_submit'))));
}

void main() {
  testWidgets(
    'toggles persist appLockEnabled, hideAmounts and autoLockSeconds',
    (tester) async {
      final db = await signedInDatabase();
      final settingsRepo = DriftSettingsRepository(db);
      await pumpApp(tester, db);
      await openSecuritySettings(tester);

      expect((await settingsRepo.get()).appLockEnabled, isFalse);
      expect((await settingsRepo.get()).hideAmounts, isFalse);
      expect((await settingsRepo.get()).autoLockSeconds, 60);

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('security_app_lock_switch'))),
      );
      expect((await settingsRepo.get()).appLockEnabled, isTrue);

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('security_hide_amounts_switch'))),
      );
      expect((await settingsRepo.get()).hideAmounts, isTrue);

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('security_auto_lock_tile'))),
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('auto_lock_option_300'))),
      );
      expect((await settingsRepo.get()).autoLockSeconds, 300);
      expect(find.text('5 minutes'), findsOneWidget);

      await disposeApp(tester, db);
    },
  );

  testWidgets('set PIN and remove PIN flow persists to repository', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final authRepo = DriftAuthRepository(db, widgetTestHasher);
    await pumpApp(tester, db);
    await openSecuritySettings(tester);

    expect(find.text('Set PIN'), findsOneWidget);
    await act(tester, () => tester.tap(find.text('Set PIN')));

    // Step 1: wrong password rejected, right password advances.
    await tester.enterText(
      find.byKey(const Key('pin_setup_password_field')),
      'wrong password',
    );
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('pin_setup_continue_button'))),
    );
    expect(find.text('Incorrect password.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('pin_setup_password_field')),
      testPassword,
    );
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('pin_setup_continue_button'))),
    );
    expect(find.text('STEP 2 OF 3'), findsOneWidget);

    // Step 2: weak sequential PIN rejected; valid PIN advances.
    await enterPinOnPad(tester, '1234');
    expect(find.text('Avoid simple sequences like 1234'), findsOneWidget);
    expect(find.text('STEP 2 OF 3'), findsOneWidget);

    await enterPinOnPad(tester, '4829');
    expect(find.text('STEP 3 OF 3'), findsOneWidget);

    // Step 3: mismatch shows error; matching PIN saves and closes sheet.
    await enterPinOnPad(tester, '4820');
    expect(find.text('PINs do not match. Try again.'), findsOneWidget);

    await enterPinOnPad(tester, '4829');
    expect(await authRepo.hasPin(), isTrue);
    expect((await authRepo.verifyPin('4829')).isOk, isTrue);
    expect(find.text('Change PIN'), findsOneWidget);
    expect(find.text('Remove PIN'), findsOneWidget);

    // Remove PIN flow.
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('security_remove_pin_button'))),
    );
    expect(find.text('Remove PIN?'), findsOneWidget);
    await act(tester, () => tester.tap(find.text('Remove')));

    expect(await authRepo.hasPin(), isFalse);
    expect(find.text('Set PIN'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('compromised device shows warning banner and dismiss hides it', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(
      tester,
      db,
      integrity: FakeDeviceIntegrity(compromised: true),
    );
    await openSecuritySettings(tester);

    expect(
      find.byKey(const Key('security_compromised_banner')),
      findsOneWidget,
    );
    expect(find.text('Device security notice'), findsOneWidget);

    await act(tester, () => tester.tap(find.byTooltip('Dismiss')));
    expect(find.byKey(const Key('security_compromised_banner')), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('uncompromised device hides warning banner', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(
      tester,
      db,
      integrity: FakeDeviceIntegrity(compromised: false),
    );
    await openSecuritySettings(tester);

    expect(find.byKey(const Key('security_compromised_banner')), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets(
    'biometric switch enables app lock and shows error when unavailable',
    (tester) async {
      final db = await signedInDatabase();
      final settingsRepo = DriftSettingsRepository(db);
      final biometric = FakeBiometricAuth()..available = false;

      await pumpApp(tester, db, biometric: biometric);
      await openSecuritySettings(tester);

      // Unavailable biometric hardware shows SnackBar and leaves setting off.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('security_biometric_switch'))),
      );
      expect(
        find.text(
          'Set up fingerprint or face unlock in your device settings first.',
        ),
        findsOneWidget,
      );
      expect((await settingsRepo.get()).biometricEnabled, isFalse);

      // Once available and passing, enabling biometrics also enables app lock.
      biometric.available = true;
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('security_biometric_switch'))),
      );
      final saved = await settingsRepo.get();
      expect(saved.biometricEnabled, isTrue);
      expect(saved.appLockEnabled, isTrue);

      await disposeApp(tester, db);
    },
  );
}
