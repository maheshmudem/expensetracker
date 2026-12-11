import 'dart:math' as math;

import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/report_card.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Total spent in [month] with a week-by-week comparison to the month before.
class SpentSummaryWidget extends ConsumerWidget {
  /// Creates the section for [month].
  const SpentSummaryWidget({required this.month, super.key});

  /// The month shown.
  final YearMonth month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(weeklySpendProvider(month))
        .when(
          loading: () => const ReportLoadingCard(height: 260),
          error: (_, _) =>
              const ReportErrorCard(message: 'Could not load spending.'),
          data: (spend) => _SpentSummaryCard(
            spend: spend,
            money: ref.watch(moneyFormatterProvider),
            // Bucket containing today, only when this is the current month.
            todayBucket: month == ref.watch(currentMonthProvider)
                ? math.min(
                    (LocalDate.parse(ref.watch(todayProvider)).day - 1) ~/ 7,
                    3,
                  )
                : null,
          ),
        );
  }
}

class _SpentSummaryCard extends StatelessWidget {
  const _SpentSummaryCard({
    required this.spend,
    required this.money,
    required this.todayBucket,
  });

  final WeeklySpend spend;
  final MoneyFormatter money;
  final int? todayBucket;

  static const List<String> _weekLabels = ['W1', 'W2', 'W3', 'W4'];

  /// "$20.00 this week" for the current month, otherwise the weekly average.
  String get _secondaryFigure {
    final bucket = todayBucket;
    if (bucket != null) {
      return '${money.format(spend.current[bucket])} this week';
    }
    final weeks = spend.current.length;
    final average = (spend.currentTotal + weeks ~/ 2) ~/ weeks;
    return '${money.format(average)} avg / week';
  }

  List<BarChartGroupData> _buildBarGroups(Color primary, Color secondary) {
    return List.generate(spend.current.length, (i) {
      return BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: money.toMajor(spend.current[i]),
            color: primary,
            width: 16,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
          BarChartRodData(
            toY: money.toMajor(spend.previous[i]),
            color: secondary,
            width: 16,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
          ),
        ],
        barsSpace: 4,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final primary = colors.brand;
    final secondary = colors.brandContainer;

    final highestMinor = [
      ...spend.current,
      ...spend.previous,
    ].fold(0, math.max);
    // Headroom above the tallest bar; a fixed scale when there is no data.
    final maxY = highestMinor > 0 ? money.toMajor(highestMinor) * 1.2 : 100.0;

    return ReportCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: "Spent" label left + weekly amount right
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Spent',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
              Text(
                _secondaryFigure,
                key: const Key('report_spent_secondary'),
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Large animated total
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              minor: spend.currentTotal,
              formatter: money,
              textKey: const Key('report_spent_total'),
              style: AppFonts.ibmPlexSans(
                fontSize: 32,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 20),
          // Grouped bar chart: this month and last month per week
          SizedBox(
            height: 140,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                barGroups: _buildBarGroups(primary, secondary),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 5,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: colors.chartGrid,
                    strokeWidth: 1,
                    dashArray: const [4, 4],
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  topTitles: const AxisTitles(),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, _) {
                        final index = value.toInt();
                        if (index < 0 || index >= _weekLabels.length) {
                          return const SizedBox.shrink();
                        }
                        return Text(
                          _weekLabels[index],
                          style: AppFonts.ibmPlexSans(
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    tooltipBgColor: colors.textPrimary,
                    tooltipRoundedRadius: 8,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final weeks = rodIndex == 0
                          ? spend.current
                          : spend.previous;
                      return BarTooltipItem(
                        money.formatWhole(weeks[groupIndex]),
                        TextStyle(
                          color: colors.surface,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFamily: AppFonts.ibmPlexSans().fontFamily,
                        ),
                      );
                    },
                  ),
                ),
              ),
              swapAnimationDuration: motion.long,
              swapAnimationCurve: AppMotion.standard,
            ),
          ),
          const SizedBox(height: 12),
          // Change versus the month before
          _ChangeChip(percent: spend.changePercent),
          const SizedBox(height: 12),
          // Legend
          Row(
            children: [
              _LegendDot(color: primary, label: 'This month'),
              const SizedBox(width: 16),
              _LegendDot(color: secondary, label: 'Last month'),
            ],
          ),
        ],
      ),
    );
  }
}

/// Spending change versus last month. Going down is good (success colour).
class _ChangeChip extends StatelessWidget {
  const _ChangeChip({required this.percent});

  /// Change in percent; `null` when last month had no spending.
  final double? percent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final value = percent;
    final style = AppFonts.ibmPlexSans(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: colors.textSecondary,
    );
    if (value == null) {
      return Text(
        '— vs last month',
        key: const Key('report_spent_change'),
        style: style,
      );
    }

    final (icon, color) = value > 0
        ? (Icons.arrow_upward_rounded, colors.warning)
        : value < 0
        ? (Icons.arrow_downward_rounded, colors.success)
        : (Icons.remove_rounded, colors.textSecondary);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 2),
        Text(
          '${value.abs().toStringAsFixed(1)}% vs last month',
          key: const Key('report_spent_change'),
          style: style,
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: AppFonts.ibmPlexSans(
            fontSize: 11,
            color: colors.textSecondary,
          ),
        ),
      ],
    );
  }
}
