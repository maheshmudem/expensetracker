import 'dart:math' as math;

import 'package:expensetracker/core/money/money_formatter.dart';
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

/// Income and net cashflow of [month], each with a six-month mini chart.
class MoneyOverviewWidget extends ConsumerWidget {
  /// Creates the section for [month].
  const MoneyOverviewWidget({required this.month, super.key});

  /// The month shown; the charts end with it.
  final YearMonth month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(cashflowProvider(month))
        .when(
          loading: () => const ReportLoadingCard(height: 120),
          error: (_, _) =>
              const ReportErrorCard(message: 'Could not load cashflow.'),
          data: (months) {
            if (months.isEmpty) {
              return const ReportErrorCard(message: 'No cashflow data.');
            }
            final money = ref.watch(moneyFormatterProvider);
            final selected = months.lastWhere(
              (m) => m.month == month,
              orElse: () => months.last,
            );
            // 2-col uniform grid: label + large amount + mini chart
            return Row(
              children: [
                Expanded(
                  child: _OverviewCard(
                    label: 'Income',
                    minor: selected.incomeMinor,
                    money: money,
                    amountKey: const Key('report_income'),
                    isPositive: true,
                    chart: _IncomeChart(months: months, money: money),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _OverviewCard(
                    label: 'Net Cashflow',
                    minor: selected.netMinor,
                    money: money,
                    format: (f, m) => f.formatSigned(m),
                    amountKey: const Key('report_net_cashflow'),
                    isPositive: selected.netMinor >= 0,
                    chart: _CashflowChart(months: months, money: money),
                  ),
                ),
              ],
            );
          },
        );
  }
}

/// One bar per month; the selected (last) month is drawn in full colour.
class _IncomeChart extends StatelessWidget {
  const _IncomeChart({required this.months, required this.money});

  final List<CashflowMonth> months;
  final MoneyFormatter money;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final color = colors.brand;
    final highestMinor = months.map((m) => m.incomeMinor).fold(0, math.max);
    final maxY = highestMinor > 0 ? money.toMajor(highestMinor) * 1.15 : 1.0;

    return SizedBox(
      height: 80,
      child: BarChart(
        BarChartData(
          minY: 0,
          maxY: maxY,
          barGroups: [
            for (var i = 0; i < months.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: money.toMajor(math.max(months[i].incomeMinor, 0)),
                    color: i == months.length - 1
                        ? color
                        : color.withValues(alpha: 0.4),
                    width: 12,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(4),
                    ),
                  ),
                ],
              ),
          ],
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            topTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 16,
                getTitlesWidget: (value, _) {
                  final index = value.toInt();
                  if (index < 0 || index >= months.length) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      months[index].month.shortLabel,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 9,
                        color: colors.textSecondary,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barTouchData: BarTouchData(enabled: false),
        ),
        swapAnimationDuration: motion.long,
        swapAnimationCurve: AppMotion.standard,
      ),
    );
  }
}

/// Net cashflow line over the months; values below zero are drawn in danger.
class _CashflowChart extends StatelessWidget {
  const _CashflowChart({required this.months, required this.money});

  final List<CashflowMonth> months;
  final MoneyFormatter money;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final spots = [
      for (var i = 0; i < months.length; i++)
        FlSpot(i.toDouble(), money.toMajor(months[i].netMinor)),
    ];
    // The axis always includes zero; a flat scale when there is no data.
    final lowest = spots.map((s) => s.y).fold(0.0, math.min);
    final highest = spots.map((s) => s.y).fold(0.0, math.max);
    final range = highest - lowest;
    final padding = range > 0 ? range * 0.15 : 1.0;
    final hasNegative = lowest < 0;

    return SizedBox(
      height: 80,
      child: LineChart(
        LineChartData(
          minY: lowest - padding,
          maxY: highest + padding,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.3,
              preventCurveOverShooting: true,
              color: colors.success,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [
                    colors.success.withValues(alpha: 0.16),
                    colors.success.withValues(alpha: 0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            // Negative region line
            if (hasNegative)
              LineChartBarData(
                spots: [for (final s in spots) FlSpot(s.x, math.min(s.y, 0))],
                isCurved: true,
                preventCurveOverShooting: true,
                color: colors.danger,
                barWidth: 2,
                dotData: const FlDotData(show: false),
              ),
          ],
        ),
        duration: motion.long,
        curve: AppMotion.standard,
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.label,
    required this.minor,
    required this.money,
    required this.amountKey,
    required this.isPositive,
    required this.chart,
    this.format,
  });

  final String label;
  final int minor;
  final MoneyFormatter money;
  final MoneyFormat? format;
  final Key amountKey;
  final bool isPositive;
  final Widget chart;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ReportCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppFonts.ibmPlexSans(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              minor: minor,
              formatter: money,
              format: format,
              textKey: amountKey,
              style: AppFonts.ibmPlexSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: isPositive ? colors.textPrimary : colors.danger,
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(height: 12),
          chart,
        ],
      ),
    );
  }
}
