import 'dart:io';

import 'package:clock/clock.dart';
import 'package:expensetracker/app.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/platform/file_gateway.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/platform/image_gateway.dart';
import 'package:expensetracker/core/platform/notification_gateway.dart';
import 'package:expensetracker/core/platform/planned_reminder.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/security/biometric_auth.dart';
import 'package:expensetracker/core/security/device_integrity.dart';
import 'package:expensetracker/core/security/password_hasher.dart';
import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/routes/app_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'test_database.dart';

/// Argon2id with tiny parameters and no isolate, for widget tests.
const PasswordHasher widgetTestHasher = PasswordHasher(
  memoryKb: 64,
  iterations: 1,
  useIsolate: false,
);

/// Email of the account created by [signedInDatabase].
const String testEmail = 'alex@example.com';

/// Password of the account created by [signedInDatabase].
const String testPassword = 'correct horse battery';

/// [BiometricAuth] with scripted answers.
class FakeBiometricAuth implements BiometricAuth {
  /// Result of [isAvailable].
  bool available = true;

  /// Result of [authenticate].
  bool passes = true;

  /// Number of prompts shown.
  int prompts = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async {
    prompts++;
    return passes;
  }
}

/// [FileGateway] that records shares and returns a scripted pick.
class FakeFileGateway implements FileGateway {
  /// Files passed to [shareFile], in order.
  final List<File> shared = [];

  /// Contents of each shared file at the moment it was shared.
  final List<String> sharedContents = [];

  /// File returned by [pickFile]; `null` simulates cancelling.
  File? toPick;

  @override
  Future<void> shareFile(File file, {String? subject}) async {
    shared.add(file);
    sharedContents.add(
      file.path.endsWith('.csv') ? file.readAsStringSync() : '',
    );
  }

  @override
  Future<File?> pickFile() async => toPick;
}

/// [NotificationGateway] that records what would have been shown.
class FakeNotificationGateway implements NotificationGateway {
  /// Answer of [requestPermission].
  bool grant = true;

  /// The last list passed to [scheduleAll].
  List<PlannedReminder> scheduled = const [];

  /// Reminders passed to [showNow], in order.
  final List<PlannedReminder> shown = [];

  /// Number of [scheduleAll] calls.
  int scheduleCalls = 0;

  @override
  Future<bool> requestPermission() async => grant;

  @override
  Future<void> scheduleAll(List<PlannedReminder> reminders) async {
    scheduleCalls++;
    scheduled = List.of(reminders);
  }

  @override
  Future<void> showNow(PlannedReminder reminder) async => shown.add(reminder);

  @override
  Future<void> cancelAll() async {
    scheduled = const [];
  }
}

/// [ImageGateway] that returns a scripted image.
class FakeImageGateway implements ImageGateway {
  /// Image returned by [pick]; `null` simulates cancelling.
  PickedImage? toPick;

  /// Origins requested, in order.
  final List<ImageOrigin> requests = [];

  @override
  Future<PickedImage?> pick(ImageOrigin origin) async {
    requests.add(origin);
    return toPick;
  }
}

/// [DeviceIntegrity] with a scripted answer.
class FakeDeviceIntegrity implements DeviceIntegrity {
  /// Creates the fake.
  FakeDeviceIntegrity({this.compromised = false});

  /// Answer of [isCompromised].
  bool compromised;

  @override
  Future<bool> isCompromised() async => compromised;
}

/// [Haptics] that counts calls.
class FakeHaptics implements Haptics {
  /// Names of the calls, in order.
  final List<String> calls = [];

  @override
  void selection() => calls.add('selection');

  @override
  void light() => calls.add('light');

  @override
  void success() => calls.add('success');

  @override
  void warning() => calls.add('warning');
}

/// An in-memory database where onboarding is done and "Alex Morgan" is
/// registered and signed in, so the app starts on Home.
Future<AppDatabase> signedInDatabase() async {
  final db = newTestDatabase();
  await DriftSettingsRepository(db).setOnboardingSeen();
  final result = await DriftAuthRepository(
    db,
    widgetTestHasher,
  ).register(name: 'Alex Morgan', email: testEmail, password: testPassword);
  expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
  return db;
}

/// Pumps the whole app on a phone-sized surface against [db].
///
/// Time is frozen at [testNow]. Call [disposeApp] at the end of the test.
Future<void> pumpApp(
  WidgetTester tester,
  AppDatabase db, {
  List<Override> overrides = const [],
  BiometricAuth? biometric,
  FileGateway? files,
  NotificationGateway? notifications,
  ImageGateway? images,
  DeviceIntegrity? integrity,
  Haptics? haptics,
  Object? openError,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);

  await withClock(testClock, () async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (count, error) => null,
        overrides: [
          // [openError] simulates a database that cannot be opened.
          databaseProvider.overrideWith((ref) async {
            if (openError != null) throw openError;
            return db;
          }),
          secureStoreProvider.overrideWithValue(InMemorySecureStore()),
          passwordHasherProvider.overrideWithValue(widgetTestHasher),
          biometricAuthProvider.overrideWithValue(
            biometric ?? FakeBiometricAuth(),
          ),
          fileGatewayProvider.overrideWithValue(files ?? FakeFileGateway()),
          notificationGatewayProvider.overrideWithValue(
            notifications ?? FakeNotificationGateway(),
          ),
          imageGatewayProvider.overrideWithValue(images ?? FakeImageGateway()),
          deviceIntegrityProvider.overrideWithValue(
            integrity ?? FakeDeviceIntegrity(),
          ),
          hapticsProvider.overrideWithValue(haptics ?? FakeHaptics()),
          splashAnimationProvider.overrideWithValue(false),
          ...overrides,
        ],
        child: const App(),
      ),
    );
    await settle(tester);
  });
}

/// Lets database streams, redirects and short animations finish.
///
/// `pumpAndSettle` cannot be used on screens with endless animations
/// (progress indicators), so this pumps a fixed number of frames.
Future<void> settle(WidgetTester tester, {int frames = 12}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Runs [body] with the clock frozen at [testNow], then settles.
Future<void> act(WidgetTester tester, Future<void> Function() body) async {
  await withClock(testClock, () async {
    await body();
    await settle(tester);
  });
}

/// Unmounts the app and closes [db] so no stream timers outlive the test.
Future<void> disposeApp(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 100));
  await db.close();
  await tester.pump(const Duration(milliseconds: 100));
}
