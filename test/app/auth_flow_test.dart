import 'package:clock/clock.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/lock_screen/lock_screen.dart';
import 'package:expensetracker/presentation/login_screen/login_screen.dart';
import 'package:expensetracker/presentation/onboarding_screen/onboarding_screen.dart';
import 'package:expensetracker/presentation/startup_error_screen/startup_error_screen.dart';
import 'package:expensetracker/routes/app_gate.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

void main() {
  group('redirectFor', () {
    const all = [
      AppRoutes.splashScreen,
      AppRoutes.startupErrorScreen,
      AppRoutes.onboardingScreen,
      AppRoutes.loginScreen,
      AppRoutes.lockScreen,
      AppRoutes.homeScreen,
      AppRoutes.budgetScreen,
      AppRoutes.transactionsScreen,
    ];

    test('every gate except ready forces exactly one route', () {
      const targets = {
        AppGate.loading: AppRoutes.splashScreen,
        AppGate.startupError: AppRoutes.startupErrorScreen,
        AppGate.onboarding: AppRoutes.onboardingScreen,
        AppGate.signedOut: AppRoutes.loginScreen,
        AppGate.locked: AppRoutes.lockScreen,
      };
      targets.forEach((gate, target) {
        for (final location in all) {
          expect(
            redirectFor(gate, location),
            location == target ? isNull : target,
            reason: '$gate at $location',
          );
        }
      });
    });

    test('ready leaves app routes alone and exits gate routes', () {
      expect(redirectFor(AppGate.ready, AppRoutes.homeScreen), isNull);
      expect(redirectFor(AppGate.ready, AppRoutes.budgetScreen), isNull);
      expect(redirectFor(AppGate.ready, AppRoutes.transactionsScreen), isNull);
      for (final gateRoute in all.take(5)) {
        expect(redirectFor(AppGate.ready, gateRoute), AppRoutes.homeScreen);
      }
    });
  });

  testWidgets('first launch: onboarding, register, then Home', (tester) async {
    final db = newTestDatabase();
    await pumpApp(tester, db);
    expect(find.byType(OnboardingScreen), findsOneWidget);

    await act(tester, () => tester.tap(find.text('Skip')));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(
      find.widgetWithText(ElevatedButton, 'Create Account'),
      findsOneWidget,
    );

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Alex Morgan');
    await tester.enterText(fields.at(1), testEmail);
    await tester.enterText(fields.at(2), 'short');
    await tester.enterText(fields.at(3), 'short');
    await act(
      tester,
      () => tester.tap(find.widgetWithText(ElevatedButton, 'Create Account')),
    );
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.enterText(fields.at(2), testPassword);
    await tester.enterText(fields.at(3), testPassword);
    await act(
      tester,
      () => tester.tap(find.widgetWithText(ElevatedButton, 'Create Account')),
    );
    expect(find.byType(HomeScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('remembered session starts on Home', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    expect(find.byType(HomeScreen), findsOneWidget);
    await disposeApp(tester, db);
  });

  testWidgets('wrong password shows an error, right one signs in', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await db.customStatement('UPDATE auth_session SET is_signed_in = 0');
    await pumpApp(tester, db);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Create Account'), findsNothing);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), testEmail);
    await tester.enterText(fields.at(1), 'wrong password');
    await act(
      tester,
      () => tester.tap(find.widgetWithText(ElevatedButton, 'Sign In')),
    );
    expect(find.text('Incorrect email or password.'), findsOneWidget);

    await tester.enterText(fields.at(1), testPassword);
    await act(
      tester,
      () => tester.tap(find.widgetWithText(ElevatedButton, 'Sign In')),
    );
    expect(find.byType(HomeScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('biometric lock: failed prompt, then password unlocks', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftSettingsRepository(db).setBiometricEnabled(enabled: true);
    final biometric = FakeBiometricAuth()..passes = false;

    await pumpApp(tester, db, biometric: biometric);
    expect(find.byType(LockScreen), findsOneWidget);
    expect(biometric.prompts, 1, reason: 'prompted on entry');
    expect(find.byType(HomeScreen), findsNothing);

    await tester.enterText(
      find.byKey(const Key('lock_password_field')),
      testPassword,
    );
    await act(tester, () => tester.tap(find.text('Unlock with password')));
    expect(find.byType(HomeScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('biometric lock: successful prompt unlocks directly', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftSettingsRepository(db).setBiometricEnabled(enabled: true);
    await pumpApp(tester, db, biometric: FakeBiometricAuth());
    expect(find.byType(HomeScreen), findsOneWidget);
    await disposeApp(tester, db);
  });

  testWidgets('database that cannot open shows the recovery screen', (
    tester,
  ) async {
    final db = newTestDatabase();
    await pumpApp(
      tester,
      db,
      openError: const StorageFailure(
        StorageFailureReason.keyMissing,
        'Key is missing.',
      ),
    );
    expect(find.byType(StartupErrorScreen), findsOneWidget);
    expect(find.text('Key is missing.'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('Erase data and start over'), findsOneWidget);
    expect(find.text('Try again'), findsNothing, reason: 'retry cannot help');
    await disposeApp(tester, db);
  });

  testWidgets('app lock auto-locks on resume without biometrics after delay', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final settings = DriftSettingsRepository(db);
    await settings.setAppLockEnabled(enabled: true);
    await settings.setAutoLockSeconds(60);
    final biometric = FakeBiometricAuth();

    // Cold start locks when appLockEnabled is on; unlock with password first.
    await pumpApp(tester, db, biometric: biometric);
    expect(find.byType(LockScreen), findsOneWidget);
    expect(biometric.prompts, 0, reason: 'biometrics are disabled');

    await tester.enterText(
      find.byKey(const Key('lock_password_field')),
      testPassword,
    );
    await act(tester, () => tester.tap(find.text('Unlock with password')));
    expect(find.byType(HomeScreen), findsOneWidget);

    // Away for less than autoLockSeconds: stays unlocked.
    await withClock(testClock, () async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
    });
    await withClock(
      Clock.fixed(testNow.add(const Duration(seconds: 30))),
      () async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await settle(tester);
      },
    );
    expect(find.byType(HomeScreen), findsOneWidget);

    // Away for at least autoLockSeconds: locks on resume.
    await withClock(testClock, () async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
    });
    await withClock(
      Clock.fixed(testNow.add(const Duration(seconds: 61))),
      () async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await settle(tester);
      },
    );
    expect(find.byType(LockScreen), findsOneWidget);
    expect(biometric.prompts, 0);

    // Unlock again, set delay to 0 (immediately), pause and resume at once.
    await tester.enterText(
      find.byKey(const Key('lock_password_field')),
      testPassword,
    );
    await act(tester, () => tester.tap(find.text('Unlock with password')));
    expect(find.byType(HomeScreen), findsOneWidget);

    await settings.setAutoLockSeconds(0);
    await settle(tester);

    await withClock(testClock, () async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
    });
    expect(find.byType(LockScreen), findsOneWidget);

    await disposeApp(tester, db);
  });
}
