import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:expensetracker/widget/banner_card.dart';
import 'package:expensetracker/widget/progress_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {ThemeData? theme}) {
  return ProviderScope(
    child: MaterialApp(
      theme: theme ?? AppTheme.lightTheme,
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  group('AnimatedMoney', () {
    testWidgets('formats minor units and animates when value changes', (
      tester,
    ) async {
      final formatter = MoneyFormatter(Currency.usd);
      await tester.pumpWidget(
        _wrap(
          AnimatedMoney(
            minor: 12345,
            formatter: formatter,
            textKey: const Key('amount'),
          ),
        ),
      );
      expect(find.text(r'$123.45'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('amount'))).data,
        r'$123.45',
      );
      expect(find.byType(TweenAnimationBuilder<double>), findsOneWidget);

      // Update to a new value and let the animation complete.
      await tester.pumpWidget(
        _wrap(
          AnimatedMoney(
            minor: 50000,
            formatter: formatter,
            textKey: const Key('amount'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.text(r'$500.00'), findsOneWidget);
    });

    testWidgets('masks without animating when obscured (hideAmounts)', (
      tester,
    ) async {
      final hidden = MoneyFormatter(Currency.usd, obscured: true);
      await tester.pumpWidget(
        _wrap(AnimatedMoney(minor: 99999, formatter: hidden)),
      );
      expect(find.text(r'$••••'), findsOneWidget);
      expect(
        find.byType(TweenAnimationBuilder<double>),
        findsNothing,
        reason: 'privacy mode must not animate digits',
      );
    });

    testWidgets('supports custom format and custom builder', (tester) async {
      final formatter = MoneyFormatter(Currency.usd);
      await tester.pumpWidget(
        _wrap(
          AnimatedMoney(
            minor: 4200,
            formatter: formatter,
            format: (f, m) => f.formatWhole(m),
            builder: (_, formatted) =>
                Text('Total: $formatted', key: const Key('custom_money')),
          ),
        ),
      );
      expect(find.text(r'Total: $42'), findsOneWidget);
    });
  });

  group('ProgressRing', () {
    for (final value in [0.0, 0.5, 1.0, 1.5, double.nan]) {
      testWidgets('renders progress=$value without throwing', (tester) async {
        await tester.pumpWidget(
          _wrap(
            ProgressRing(
              progress: value,
              child: Text('${value.isNaN ? 0 : (value * 100).round()}%'),
            ),
            theme: AppTheme.darkTheme,
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        expect(find.byType(ProgressRing), findsOneWidget);
      });
    }
  });

  group('BannerCard', () {
    testWidgets('renders title, message, action and dismiss callbacks', (
      tester,
    ) async {
      var acted = false;
      var dismissed = false;

      await tester.pumpWidget(
        _wrap(
          Padding(
            padding: const EdgeInsets.all(16),
            child: BannerCard(
              icon: Icons.backup_outlined,
              title: 'Backup overdue',
              message: 'Last backup was 34 days ago.',
              tone: BannerTone.warning,
              actionLabel: 'Back up now',
              onAction: () => acted = true,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      );

      expect(find.text('Backup overdue'), findsOneWidget);
      expect(find.text('Last backup was 34 days ago.'), findsOneWidget);
      expect(find.text('Back up now'), findsOneWidget);
      expect(find.byTooltip('Dismiss'), findsOneWidget);

      await tester.tap(find.text('Back up now'));
      expect(acted, isTrue);

      await tester.tap(find.byTooltip('Dismiss'));
      expect(dismissed, isTrue);
    });

    testWidgets('hides action and dismiss when omitted across all tones', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          SingleChildScrollView(
            child: Column(
              children: [
                for (final tone in BannerTone.values)
                  BannerCard(
                    icon: Icons.info_outline_rounded,
                    title: tone.name,
                    message: 'Message for ${tone.name}',
                    tone: tone,
                  ),
              ],
            ),
          ),
          theme: AppTheme.darkTheme,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(TextButton), findsNothing);
      expect(find.byTooltip('Dismiss'), findsNothing);
    });
  });
}
