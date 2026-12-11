import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/presentation/goals_screen/goals_screen.dart';
import 'package:expensetracker/presentation/recurring_screen/recurring_screen.dart';
import 'package:expensetracker/presentation/tags_screen/tags_screen.dart';
import 'package:expensetracker/presentation/templates_screen/templates_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await _reveal(tester, finder);
  await act(tester, () => tester.tap(finder));
}

Future<void> _openProfile(WidgetTester tester) async {
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(AppNavigation),
        matching: find.text('Profile'),
      ),
    ),
  );
}

Future<void> _openProfileItem(WidgetTester tester, String label) async {
  await _openProfile(tester);
  final row = find.text(label);
  await _reveal(tester, row);
  await act(tester, () => tester.tap(row));
}

void main() {
  testWidgets('Tags: create, reject duplicate, rename, and delete', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final haptics = FakeHaptics();

    await pumpApp(tester, db, haptics: haptics);
    await _openProfileItem(tester, 'Tags');
    expect(find.byType(TagsScreen), findsOneWidget);
    expect(find.text('No tags yet'), findsOneWidget);

    // Create a tag.
    await act(tester, () => tester.tap(find.byKey(const Key('tags_add_fab'))));
    await tester.enterText(find.byKey(const Key('tag_name_field')), 'Work');
    await _tapKey(tester, 'tag_save_button');

    expect(find.text('Work'), findsOneWidget);
    expect(haptics.calls, contains('success'));

    final tags = await db.select(db.tags).get();
    expect(tags, hasLength(1));
    final tagId = tags.single.id;

    // Duplicate (case-insensitive) is rejected with an error message.
    await act(tester, () => tester.tap(find.byKey(const Key('tags_add_fab'))));
    await tester.enterText(find.byKey(const Key('tag_name_field')), 'work');
    await _tapKey(tester, 'tag_save_button');
    expect(find.text('An item with this name already exists.'), findsOneWidget);
    expect(await db.select(db.tags).get(), hasLength(1));

    // Dismiss the sheet.
    await act(tester, () => tester.tapAt(const Offset(5, 5)));

    // Rename the tag.
    await _tapKey(tester, 'tag_edit_$tagId');
    await tester.enterText(find.byKey(const Key('tag_name_field')), 'Business');
    await _tapKey(tester, 'tag_save_button');

    expect(find.text('Business'), findsOneWidget);
    expect(find.text('Work'), findsNothing);
    expect((await db.select(db.tags).get()).single.name, 'Business');

    // Delete the tag.
    await _tapKey(tester, 'tag_delete_$tagId');
    expect(find.text('Delete tag?'), findsOneWidget);
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('confirm_delete_tag'))),
    );

    expect(find.text('Business'), findsNothing);
    expect(find.text('No tags yet'), findsOneWidget);
    expect(await db.select(db.tags).get(), isEmpty);
    expect(haptics.calls, contains('warning'));

    await disposeApp(tester, db);
  });

  testWidgets(
    'Templates: create fixed & ask-amount, tap Use creates transactions, delete',
    (tester) async {
      final db = await signedInDatabase();
      final haptics = FakeHaptics();

      await pumpApp(tester, db, haptics: haptics);
      await _openProfileItem(tester, 'Favourites');
      expect(find.byType(TemplatesScreen), findsOneWidget);
      expect(find.text('No favourites yet'), findsOneWidget);

      // 1. Create a fixed-amount template.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('templates_add_fab'))),
      );
      await tester.enterText(
        find.byKey(const Key('template_name_field')),
        'Morning Coffee',
      );
      await tester.enterText(
        find.byKey(const Key('template_amount_field')),
        '4.50',
      );
      await _tapKey(tester, 'template_save_button');

      expect(find.text('Morning Coffee'), findsOneWidget);
      expect(find.text(r'$4.50'), findsOneWidget);

      final fixedId = (await db.select(db.templates).get()).single.id;
      expect(
        tester.widget<Text>(find.byKey(Key('template_uses_$fixedId'))).data,
        '0 uses',
      );

      // Tap Use -> creates transaction and increments useCount.
      await _tapKey(tester, 'template_use_$fixedId');
      expect(find.text('Added Morning Coffee'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(Key('template_uses_$fixedId'))).data,
        '1 use',
      );

      final txsAfterFirst = await db.select(db.transactions).get();
      expect(txsAfterFirst, hasLength(1));
      expect(txsAfterFirst.single.amountMinor, 450);

      // 2. Create an ask-amount template (amount left blank).
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('templates_add_fab'))),
      );
      await tester.enterText(
        find.byKey(const Key('template_name_field')),
        'Groceries',
      );
      await _tapKey(tester, 'template_save_button');

      expect(find.text('Groceries'), findsOneWidget);
      expect(find.text('Ask amount'), findsOneWidget);

      final askId = (await db.select(db.templates).get())
          .firstWhere((t) => t.name == 'Groceries')
          .id;

      // Tap Use on ask-amount template -> enter amount in dialog.
      await _tapKey(tester, 'template_use_$askId');
      expect(
        find.byKey(const Key('template_prompt_amount_field')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const Key('template_prompt_amount_field')),
        '42.75',
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('template_prompt_confirm'))),
      );

      expect(find.text('Added Groceries'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(Key('template_uses_$askId'))).data,
        '1 use',
      );
      final txsAfterSecond = await db.select(db.transactions).get();
      expect(txsAfterSecond, hasLength(2));
      expect(
        txsAfterSecond.map((t) => t.amountMinor),
        unorderedEquals([450, 4275]),
      );

      // 3. Delete the fixed-amount template.
      await _tapKey(tester, 'template_menu_$fixedId');
      await act(tester, () => tester.tap(find.text('Delete')));
      expect(find.text('Delete favourite?'), findsOneWidget);
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('confirm_delete_template'))),
      );

      expect(find.text('Morning Coffee'), findsNothing);
      expect((await db.select(db.templates).get()).map((t) => t.name), [
        'Groceries',
      ]);
      expect(haptics.calls, contains('warning'));

      await disposeApp(tester, db);
    },
  );

  testWidgets('all four new screens render cleanly in dark mode', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftSettingsRepository(db).setThemeMode(AppThemeMode.dark);

    await pumpApp(tester, db);
    await _openProfile(tester);

    for (final (label, screenType) in [
      ('Tags', TagsScreen),
      ('Favourites', TemplatesScreen),
      ('Recurring & Subscriptions', RecurringScreen),
      ('Savings Goals', GoalsScreen),
    ]) {
      final row = find.text(label);
      await _reveal(tester, row);
      await act(tester, () => tester.tap(row));
      expect(find.byType(screenType), findsOneWidget);
      expect(
        Theme.of(tester.element(find.byType(screenType))).brightness,
        Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      await act(tester, () => tester.pageBack());
    }

    await disposeApp(tester, db);
  });
}
