import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/presentation/home_screen/widgets/home_chart_widget.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Home hero balance card: gradient surface, animated total balance, privacy
/// eye toggle, recent change badge and 14-day sparkline.
class BalanceDisplayWidget extends ConsumerWidget {
  /// Creates the hero card for [trend].
  const BalanceDisplayWidget({super.key, required this.trend});

  /// Balance today and over the last 14 days.
  final BalanceTrend trend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final hidden = ref.watch(
      settingsProvider.select(
        (value) => (value.value ?? AppSettings.defaults).hideAmounts,
      ),
    );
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

    final decimals = money.currency.decimalDigits;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: colors.heroGradient,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top row: account pill + privacy eye toggle
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.onBrand.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(
                        color: colors.onBrand.withValues(alpha: 0.22),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: isPositive
                                ? colors.brandContainer
                                : colors.dangerContainer,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          'All accounts',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.onBrand,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('home_privacy_toggle'),
                    tooltip: hidden ? 'Show amounts' : 'Hide amounts',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      ref.read(hapticsProvider).selection();
                      ref
                          .read(settingsRepositoryProvider)
                          .setHideAmounts(hide: !hidden);
                    },
                    icon: Icon(
                      hidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 20,
                      color: colors.onBrand,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Large animated balance
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedMoney(
                  minor: trend.currentMinor,
                  formatter: money,
                  builder: (context, balance) {
                    final split = balance.length - decimals - 1;
                    final hasFraction =
                        !money.obscured &&
                        decimals > 0 &&
                        split > 0 &&
                        balance[split] == '.';
                    final whole = hasFraction
                        ? balance.substring(0, split)
                        : balance;
                    final fraction = hasFraction
                        ? balance.substring(split)
                        : '';
                    return RichText(
                      key: const Key('home_balance'),
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: whole,
                            style: AppFonts.ibmPlexSans(
                              fontSize: 40,
                              fontWeight: FontWeight.w700,
                              color: colors.onBrand,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              letterSpacing: -1,
                            ),
                          ),
                          if (hasFraction)
                            TextSpan(
                              text: fraction,
                              style: AppFonts.ibmPlexSans(
                                fontSize: 25,
                                fontWeight: FontWeight.w400,
                                color: colors.onBrand.withValues(alpha: 0.78),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              // 14-day change chip
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.onBrand.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPositive
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 13,
                      color: colors.onBrand,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      changeText.toString(),
                      key: const Key('home_balance_change'),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.onBrand,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // 14-day sparkline on the hero gradient
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: HomeChartWidget(points: trend.points),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
