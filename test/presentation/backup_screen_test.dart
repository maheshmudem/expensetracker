import 'dart:io';

import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/database/database_opener.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/security/db_key_store.dart';
import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/backup/application/backup_providers.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/presentation/backup_screen/backup_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

const _passphrase = 'a long backup passphrase';

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await reveal(tester, finder);
  await act(tester, () => tester.tap(finder));
}

Future<void> openBackup(WidgetTester tester) async {
  await act(tester, () => tester.tap(find.text('Profile')));
  await reveal(tester, find.text('Backup & Export'));
  await act(tester, () => tester.tap(find.text('Backup & Export')));
  expect(find.byType(BackupScreen), findsOneWidget);
}

/// Lets real file I/O and isolates finish, which the fake clock of a widget
/// test never does on its own, until [done] holds.
Future<void> pumpReal(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 300 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(done(), isTrue, reason: 'timed out waiting for real async work');
  await settle(tester);
}

void deleteQuietly(Directory dir) {
  try {
    dir.deleteSync(recursive: true);
  } on FileSystemException {
    // Windows may still hold a handle; the OS cleans temp.
  }
}

/// Keeps a copy of every shared file (the screen deletes the original after
/// sharing) and offers the latest copy to the file picker.
class KeepingFileGateway extends FakeFileGateway {
  KeepingFileGateway(this.keep);

  final Directory keep;

  @override
  Future<void> shareFile(File file, {String? subject}) async {
    await super.shareFile(file, subject: subject);
    final name = file.uri.pathSegments.last;
    toPick = file.copySync('${keep.path}${Platform.pathSeparator}$name');
  }
}

/// A signed-in app on a real encrypted database file, which backup and
/// restore need (`VACUUM INTO`, re-keying, reopening).
class RealApp {
  RealApp._(this.root, this.db, this.overrides);

  final Directory root;
  final AppDatabase db;
  final List<Override> overrides;

  Directory get kept => Directory('${root.path}/kept');

  static Future<RealApp> create() async {
    final root = Directory.systemTemp.createTempSync('et_backup_ui_');
    final out = Directory('${root.path}/out')..createSync();
    Directory('${root.path}/kept').createSync();
    final keyStore = DbKeyStore(InMemorySecureStore());
    final opener = DatabaseOpener(
      keyStore: keyStore,
      directory: () async => Directory('${root.path}/data'),
    );
    final key = await keyStore.create();
    final file = await opener.databaseFile();
    // Same encryption as production, but on the test isolate so queries
    // complete under the fake clock.
    final db = AppDatabase(
      NativeDatabase(file, setup: (raw) => applyKey(raw, key)),
    );
    await DriftSettingsRepository(db).setOnboardingSeen();
    final registered = await DriftAuthRepository(
      db,
      widgetTestHasher,
    ).register(name: 'Alex Morgan', email: testEmail, password: testPassword);
    expect(registered.isOk, isTrue, reason: '${registered.failureOrNull}');
    return RealApp._(root, db, [
      databaseOpenerProvider.overrideWithValue(opener),
      exportDirectoryProvider.overrideWithValue(() async => out),
    ]);
  }

  Future<void> dispose(WidgetTester tester) async {
    await disposeApp(tester, db);
    deleteQuietly(root);
  }
}

Future<void> createBackupThroughUi(WidgetTester tester) async {
  await tapKey(tester, 'backup_action_backup');
  await tester.enterText(
    find.byKey(const Key('passphrase_field')),
    _passphrase,
  );
  await tester.enterText(
    find.byKey(const Key('passphrase_confirm_field')),
    _passphrase,
  );
  await withClock(testClock, () => tester.tap(find.text('Create')));
}

void main() {
  testWidgets('CSV export warns, then shares the transactions', (tester) async {
    final out = Directory.systemTemp.createTempSync('et_export_ui_');
    final gateway = FakeFileGateway();
    final db = await signedInDatabase();
    await withClock(
      testClock,
      () => DriftTransactionRepository(
        db,
      ).create(expense(7342, merchant: 'Whole Foods')),
    );
    await pumpApp(
      tester,
      db,
      files: gateway,
      overrides: [exportDirectoryProvider.overrideWithValue(() async => out)],
    );
    await openBackup(tester);

    await tapKey(tester, 'backup_action_csv');
    expect(find.textContaining('NOT encrypted'), findsOneWidget);
    await act(tester, () => tester.tap(find.text('Cancel')));
    expect(gateway.shared, isEmpty);

    await tapKey(tester, 'backup_action_csv');
    await withClock(
      testClock,
      () => tester.tap(find.byKey(const Key('backup_confirm_button'))),
    );
    await pumpReal(tester, () => gateway.shared.isNotEmpty);

    expect(gateway.shared.single.path, endsWith('.csv'));
    final csv = gateway.sharedContents.single;
    expect(csv, startsWith('Date,Time,Type,Amount,Currency,Category,Account'));
    expect(
      csv,
      contains(
        '2026-07-26,14:30,Expense,-73.42,USD,Food & Dining,Cash,,'
        'Whole Foods,',
      ),
    );
    expect(out.listSync(), isEmpty, reason: 'plaintext export is cleaned up');
    expect(find.byKey(const Key('backup_action_csv')), findsOneWidget);

    await disposeApp(tester, db);
    deleteQuietly(out);
  });

  testWidgets('create backup validates the passphrase', (tester) async {
    final gateway = FakeFileGateway();
    final db = await signedInDatabase();
    await pumpApp(tester, db, files: gateway);
    await openBackup(tester);

    await tapKey(tester, 'backup_action_backup');
    expect(find.textContaining('cannot be recovered'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('passphrase_field')), 'short');
    await tester.enterText(
      find.byKey(const Key('passphrase_confirm_field')),
      'different',
    );
    await act(tester, () => tester.tap(find.text('Create')));
    expect(find.text('Use at least 10 characters'), findsOneWidget);
    expect(find.text('Passphrases do not match'), findsOneWidget);

    await act(tester, () => tester.tap(find.text('Cancel')));
    expect(gateway.shared, isEmpty);
    expect(find.byKey(const Key('backup_action_backup')), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('create backup shares an encrypted .etbak file', (tester) async {
    final app = await RealApp.create();
    final gateway = KeepingFileGateway(app.kept);
    await withClock(
      testClock,
      () => DriftTransactionRepository(
        app.db,
      ).create(expense(7342, merchant: 'Whole Foods')),
    );
    await pumpApp(tester, app.db, files: gateway, overrides: app.overrides);
    await openBackup(tester);

    await createBackupThroughUi(tester);
    await pumpReal(tester, () => gateway.shared.isNotEmpty);

    expect(gateway.shared.single.path, endsWith('.etbak'));
    final bytes = gateway.toPick!.readAsBytesSync();
    expect(String.fromCharCodes(bytes.take(5)), 'ETBK1');
    final text = String.fromCharCodes(bytes);
    expect(text, isNot(contains('Whole Foods')));
    expect(text, isNot(contains('SQLite format 3')));
    expect(
      Directory('${app.root.path}/out').listSync(),
      isEmpty,
      reason: 'shared file is cleaned up',
    );
    expect(find.byKey(const Key('backup_action_backup')), findsOneWidget);

    await app.dispose(tester);
  });

  testWidgets('restore with a wrong passphrase shows the error', (
    tester,
  ) async {
    final app = await RealApp.create();
    final gateway = KeepingFileGateway(app.kept);
    final transactions = DriftTransactionRepository(app.db);
    await withClock(testClock, () => transactions.create(expense(100)));
    await pumpApp(tester, app.db, files: gateway, overrides: app.overrides);
    await openBackup(tester);

    await createBackupThroughUi(tester);
    await pumpReal(tester, () => gateway.shared.isNotEmpty);
    await withClock(testClock, () => transactions.create(expense(200)));

    await tapKey(tester, 'backup_action_restore');
    expect(
      find.textContaining('All current data on this device is replaced'),
      findsOneWidget,
    );
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('backup_confirm_button'))),
    );
    await tester.enterText(
      find.byKey(const Key('passphrase_field')),
      'not the passphrase',
    );
    await withClock(testClock, () => tester.tap(find.text('Restore')));
    const message = 'The passphrase is not correct for this backup.';
    await pumpReal(tester, () => find.text(message).evaluate().isNotEmpty);

    expect(find.text(message), findsOneWidget);
    expect(
      await app.db.transactionCount().getSingle(),
      2,
      reason: 'existing data is untouched',
    );

    await app.dispose(tester);
  });

  testWidgets('restore stops when no file is picked', (tester) async {
    final gateway = FakeFileGateway();
    final db = await signedInDatabase();
    await pumpApp(tester, db, files: gateway);
    await openBackup(tester);

    await tapKey(tester, 'backup_action_restore');
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('backup_confirm_button'))),
    );
    expect(find.byKey(const Key('passphrase_field')), findsNothing);
    expect(find.byType(BackupScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('erase all data requires the account password', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openBackup(tester);

    await tapKey(tester, 'backup_action_erase');
    expect(find.text('Confirm your password'), findsOneWidget);
    await act(tester, () => tester.tap(find.text('Continue')));
    expect(find.text('Enter your password'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('erase_password_field')),
      'wrong password',
    );
    await act(tester, () => tester.tap(find.text('Continue')));
    expect(find.text('Incorrect password.'), findsOneWidget);
    expect(find.text('Erase all data?'), findsNothing);

    // The right password leads to the final confirmation; cancel there.
    await tapKey(tester, 'backup_action_erase');
    await tester.enterText(
      find.byKey(const Key('erase_password_field')),
      testPassword,
    );
    await act(tester, () => tester.tap(find.text('Continue')));
    expect(find.text('Erase all data?'), findsOneWidget);
    await act(tester, () => tester.tap(find.text('Cancel')));

    expect(find.byType(BackupScreen), findsOneWidget);
    expect(await db.select(db.userAccount).getSingleOrNull(), isNotNull);

    await disposeApp(tester, db);
  });
}
