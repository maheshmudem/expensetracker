import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/features/categories/data/drift_category_repository.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/presentation/categories_screen/categories_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await reveal(tester, finder);
  await act(tester, () => tester.tap(finder));
}

Future<void> openCategories(WidgetTester tester) async {
  await act(tester, () => tester.tap(find.text('Profile')));
  await reveal(tester, find.text('Categories'));
  await act(tester, () => tester.tap(find.text('Categories')));
  expect(find.byType(CategoriesScreen), findsOneWidget);
}

Finder get rows => find.byWidgetPredicate((widget) {
  final key = widget.key;
  return key is ValueKey<String> && key.value.startsWith('category_row_');
});

/// Reads the categories of [kind] with a plain select. `stream.first` on
/// the repository would need timers, which only advance while the test pumps.
Future<List<Category>> categoriesIn(
  AppDatabase db,
  CategoryKind kind, {
  bool includeArchived = true,
}) async => [
  for (final row in await db.select(db.categories).get())
    if (row.kind == kind.name && (includeArchived || row.archivedAt == null))
      categoryFromRow(row),
];

void main() {
  testWidgets('lists 8 expense and 5 income categories', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openCategories(tester);

    expect(rows, findsNWidgets(8));
    for (final name in const [
      'Food & Dining',
      'Transport',
      'Shopping',
      'Health',
      'Entertainment',
      'Bills & Utilities',
      'Travel',
      'Other',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.textContaining('stay on past transactions'), findsOneWidget);
    expect(find.text('Archived'), findsNothing);

    await act(tester, () => tester.tap(find.text('Income')));
    expect(rows, findsNWidgets(5));
    for (final name in const [
      'Salary',
      'Freelance',
      'Investment Income',
      'Gifts',
      'Other Income',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Transport'), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('add a category with icon and colour', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openCategories(tester);

    await act(tester, () => tester.tap(find.byTooltip('Add category')));
    expect(find.text('Add Expense Category'), findsOneWidget);

    await tapKey(tester, 'category_save_button');
    expect(find.text('Enter a name'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('category_name_field')),
      'Coffee',
    );
    await tapKey(tester, 'category_icon_local_cafe');
    await tapKey(tester, 'category_color_${0xFFF9A825}');
    await tapKey(tester, 'category_save_button');

    expect(find.byKey(const Key('category_save_button')), findsNothing);
    expect(find.text('Coffee'), findsOneWidget);
    expect(rows, findsNWidgets(9));
    final coffee = (await categoriesIn(
      db,
      CategoryKind.expense,
    )).firstWhere((c) => c.name == 'Coffee');
    expect(coffee.iconKey, 'local_cafe');
    expect(coffee.colorArgb, 0xFFF9A825);
    expect(coffee.isSystem, isFalse);

    // A duplicate name is refused inside the sheet.
    await act(tester, () => tester.tap(find.byTooltip('Add category')));
    await tester.enterText(
      find.byKey(const Key('category_name_field')),
      'Coffee',
    );
    await tapKey(tester, 'category_save_button');
    expect(find.text('An item with this name already exists.'), findsOneWidget);
    expect(await categoriesIn(db, CategoryKind.expense), hasLength(9));

    await disposeApp(tester, db);
  });

  testWidgets('add on the income tab creates an income category', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openCategories(tester);
    await act(tester, () => tester.tap(find.text('Income')));

    await act(tester, () => tester.tap(find.byTooltip('Add category')));
    expect(find.text('Add Income Category'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('category_name_field')),
      'Rent received',
    );
    await tapKey(tester, 'category_save_button');

    expect(find.text('Rent received'), findsOneWidget);
    expect(await categoriesIn(db, CategoryKind.income), hasLength(6));
    expect(await categoriesIn(db, CategoryKind.expense), hasLength(8));

    await disposeApp(tester, db);
  });

  testWidgets('rename, archive and restore', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openCategories(tester);

    await tapKey(tester, 'category_row_cat_travel');
    expect(find.text('Edit Category'), findsOneWidget);
    final name = find.byKey(const Key('category_name_field'));
    expect(tester.widget<TextFormField>(name).controller!.text, 'Travel');
    await tester.enterText(name, 'Trips');
    await tapKey(tester, 'category_icon_hotel');
    await tapKey(tester, 'category_save_button');

    expect(find.text('Trips'), findsOneWidget);
    expect(find.text('Travel'), findsNothing);
    Future<Category> travel() async => (await categoriesIn(
      db,
      CategoryKind.expense,
    )).firstWhere((c) => c.id == 'cat_travel');
    expect((await travel()).name, 'Trips');
    expect((await travel()).iconKey, 'hotel');
    expect((await travel()).colorArgb, 0xFF2E7D32, reason: 'colour kept');

    await tapKey(tester, 'category_menu_cat_travel');
    await act(tester, () => tester.tap(find.text('Archive')));

    expect(find.text('Archived'), findsOneWidget);
    expect(find.byKey(const Key('category_menu_cat_travel')), findsNothing);
    expect(
      find.byKey(const Key('category_restore_cat_travel')),
      findsOneWidget,
    );
    expect((await travel()).isArchived, isTrue);
    final active = await categoriesIn(
      db,
      CategoryKind.expense,
      includeArchived: false,
    );
    expect(active.map((c) => c.id), isNot(contains('cat_travel')));
    expect(active, hasLength(7));

    await tapKey(tester, 'category_restore_cat_travel');
    expect(find.text('Archived'), findsNothing);
    expect(find.byKey(const Key('category_menu_cat_travel')), findsOneWidget);
    expect((await travel()).isArchived, isFalse);

    await disposeApp(tester, db);
  });

  testWidgets('"Other" has no archive action', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openCategories(tester);

    await tapKey(tester, 'category_menu_cat_other');
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Archive'), findsNothing);
    await act(tester, () => tester.tapAt(const Offset(5, 5)));

    // A normal category offers it.
    await tapKey(tester, 'category_menu_cat_food');
    expect(find.text('Archive'), findsOneWidget);

    await disposeApp(tester, db);
  });
}
