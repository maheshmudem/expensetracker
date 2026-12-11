import 'package:expensetracker/presentation/goals_screen/goal_detail_screen.dart';
import 'package:expensetracker/presentation/goals_screen/goals_screen.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/confetti_overlay.dart';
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

Future<void> _openGoals(WidgetTester tester) async {
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(AppNavigation),
        matching: find.text('Profile'),
      ),
    ),
  );
  final row = find.text('Savings Goals');
  await _reveal(tester, row);
  await act(tester, () => tester.tap(row));
  expect(find.byType(GoalsScreen), findsOneWidget);
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets(
    'create goal, deposit, withdraw validation, and reach 100% with confetti',
    (tester) async {
      final db = await signedInDatabase();
      final haptics = FakeHaptics();

      await pumpApp(tester, db, haptics: haptics);
      await _openGoals(tester);

      // Empty state initially.
      expect(find.text('No savings goals yet'), findsOneWidget);
      expect(_textOf(tester, 'goals_total_saved'), r'$0.00');

      // Create a new goal via FAB.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('goals_add_fab'))),
      );
      expect(find.text('New Goal'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('goal_name_field')),
        'Emergency Fund',
      );
      await tester.enterText(find.byKey(const Key('goal_target_field')), '500');
      await _tapKey(tester, 'goal_icon_shield');
      await _tapKey(tester, 'goal_save_button');

      // Goal card renders in the grid.
      expect(find.text('Emergency Fund'), findsOneWidget);
      expect(find.text('1 active'), findsOneWidget);
      final goals = await db.select(db.goals).get();
      expect(goals, hasLength(1));
      final goalId = goals.single.id;

      // Open GoalDetailScreen.
      await _tapKey(tester, 'goal_card_$goalId');
      expect(find.byType(GoalDetailScreen), findsOneWidget);
      expect(_textOf(tester, 'goal_detail_percent'), '0%');
      expect(_textOf(tester, 'goal_detail_saved'), r'$0.00');

      // Add a partial contribution ($200).
      await _tapKey(tester, 'goal_add_money');
      await tester.enterText(
        find.byKey(const Key('contribution_amount_field')),
        '200',
      );
      await tester.enterText(
        find.byKey(const Key('contribution_note_field')),
        'First deposit',
      );
      await _tapKey(tester, 'contribution_save_button');

      expect(_textOf(tester, 'goal_detail_saved'), r'$200.00');
      expect(_textOf(tester, 'goal_detail_remaining'), r'$300.00');
      expect(_textOf(tester, 'goal_detail_percent'), '40%');
      expect(find.text('First deposit'), findsOneWidget);

      // Attempting to withdraw more than saved shows validation error.
      await _tapKey(tester, 'goal_withdraw');
      await tester.enterText(
        find.byKey(const Key('contribution_amount_field')),
        '250',
      );
      await _tapKey(tester, 'contribution_save_button');
      expect(
        find.text('You cannot withdraw more than you have saved.'),
        findsOneWidget,
      );

      // Valid withdrawal ($50) succeeds and updates saved total.
      await tester.enterText(
        find.byKey(const Key('contribution_amount_field')),
        '50',
      );
      await tester.enterText(
        find.byKey(const Key('contribution_note_field')),
        'Flat tyre',
      );
      await _tapKey(tester, 'contribution_save_button');

      expect(_textOf(tester, 'goal_detail_saved'), r'$150.00');
      expect(_textOf(tester, 'goal_detail_percent'), '30%');
      expect(find.text('Flat tyre'), findsOneWidget);

      // Clear haptics history before completing the goal.
      haptics.calls.clear();

      // Add remaining $350 to reach 100% and trigger confetti + success haptic.
      await _tapKey(tester, 'goal_add_money');
      await tester.enterText(
        find.byKey(const Key('contribution_amount_field')),
        '350',
      );
      await _tapKey(tester, 'contribution_save_button');

      expect(_textOf(tester, 'goal_detail_saved'), r'$500.00');
      expect(_textOf(tester, 'goal_detail_remaining'), r'$0.00');
      expect(_textOf(tester, 'goal_detail_percent'), '100%');
      expect(find.text('Reached!'), findsOneWidget);
      expect(find.text('Goal reached!'), findsOneWidget);
      expect(haptics.calls, contains('success'));

      // Let the 1.4 s finite confetti animation finish cleanly.
      await settle(tester, frames: 16);
      expect(tester.takeException(), isNull);

      // Edit, archive/unarchive, and delete from the AppBar menu.
      await _tapKey(tester, 'goal_detail_menu');
      await act(tester, () => tester.tap(find.text('Archive')));
      expect(find.text('Archived'), findsOneWidget);

      await _tapKey(tester, 'goal_detail_menu');
      await act(tester, () => tester.tap(find.text('Unarchive')));
      expect(find.text('Archived'), findsNothing);

      await _tapKey(tester, 'goal_detail_menu');
      await act(tester, () => tester.tap(find.text('Delete')));
      expect(find.text('Delete goal?'), findsOneWidget);
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('confirm_delete_goal'))),
      );
      expect(find.byType(GoalsScreen), findsOneWidget);
      expect(find.text('No savings goals yet'), findsOneWidget);
      expect(await db.select(db.goals).get(), isEmpty);

      await disposeApp(tester, db);
    },
  );

  testWidgets('ConfettiOverlay is a no-op under reduced motion', (
    tester,
  ) async {
    final controller = ConfettiController();
    addTearDown(controller.dispose);
    var tapped = false;

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Stack(
            children: [
              Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => tapped = true,
                    child: const Text('Tap me'),
                  ),
                ),
              ),
              Positioned.fill(child: ConfettiOverlay(controller: controller)),
            ],
          ),
        ),
      ),
    );

    controller.burst();
    await tester.pump();
    // No CustomPaint is spawned under reduced motion.
    expect(
      find.descendant(
        of: find.byType(ConfettiOverlay),
        matching: find.byType(CustomPaint),
      ),
      findsNothing,
    );
    // Overlay never blocks pointer events.
    await tester.tap(find.text('Tap me'));
    expect(tapped, isTrue);
  });
}
