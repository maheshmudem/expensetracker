import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Home header: total balance over all accounts and its recent change.
class BalanceDisplayWidget extends ConsumerWidget {
  /// Creates the header for [trend].
  const BalanceDisplayWidget({super.key, required this.trend});

  /// Balance today and over the last days.
  final BalanceTrend trend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final changeMinor = trend.changeMinor;
    final changePercent = trend.changePercent;
    final isPositive = changeMinor >= 0;

    final changeText = StringBuffer(money.formatSigned(changeMinor));
    if (changePercent != null) {
      changeText.write(
        '  ${isPositive ? '▲' : '▼'}'
        '${changePercent.abs().toStringAsFixed(2)}%',
      );
    }

    // Split "$6,631.34" into "$6,631" and ".34" for the two-size typography.
    final balance = money.format(trend.currentMinor);
    final decimals = money.currency.decimalDigits;
    final split = balance.length - decimals - 1;
    final hasFraction = decimals > 0 && split > 0 && balance[split] == '.';
    final whole = hasFraction ? balance.substring(0, split) : balance;
    final fraction = hasFraction ? balance.substring(split) : '';

    return Column(
      children: [
        // Account chip selector — pill shape, skeleton extracted
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(100),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(20),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'All accounts',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: isPositive ? AppTheme.success : AppTheme.error,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Change indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isPositive
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 14,
              color: isPositive ? AppTheme.success : AppTheme.error,
            ),
            const SizedBox(width: 3),
            Text(
              changeText.toString(),
              key: const Key('home_balance_change'),
              style: AppFonts.ibmPlexSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF777777),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Large balance — skeleton extracted: centered, dominant
        RichText(
          key: const Key('home_balance'),
          text: TextSpan(
            children: [
              TextSpan(
                text: whole,
                style: AppFonts.ibmPlexSans(
                  fontSize: 44,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: -1,
                ),
              ),
              if (hasFraction)
                TextSpan(
                  text: fraction,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 28,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF888888),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
