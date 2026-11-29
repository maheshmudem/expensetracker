import 'dart:math' as math;

import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Line chart of the total balance, one point per day.
class HomeChartWidget extends ConsumerWidget {
  /// Creates the chart for [points] (oldest first).
  const HomeChartWidget({super.key, required this.points});

  /// Daily balances to plot.
  final List<BalancePoint> points;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    if (points.isEmpty) return const SizedBox(height: 160);

    final spots = [
      for (final (index, point) in points.indexed)
        FlSpot(index.toDouble(), money.toMajor(point.balanceMinor)),
    ];
    final lowest = spots.map((s) => s.y).reduce(math.min);
    final highest = spots.map((s) => s.y).reduce(math.max);
    final range = highest - lowest;
    // A flat line (all values equal, possibly zero) still needs a non-empty
    // vertical range, otherwise the chart cannot be laid out.
    final padding = range > 0
        ? range * 0.15
        : math.max(highest.abs() * 0.1, 1.0);
    final lastX = spots.last.x;

    return SizedBox(
      height: 160,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 0),
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: math.max(lastX, 1),
            minY: lowest - padding,
            maxY: highest + padding,
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: const FlTitlesData(show: false),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                tooltipBgColor: theme.colorScheme.inverseSurface,
                tooltipRoundedRadius: 8,
                getTooltipItems: (touchedSpots) => touchedSpots
                    .map(
                      (s) => LineTooltipItem(
                        money.format(
                          points[s.spotIndex.clamp(0, points.length - 1)]
                              .balanceMinor,
                        ),
                        TextStyle(
                          color: theme.colorScheme.onInverseSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                curveSmoothness: 0.35,
                preventCurveOverShooting: true,
                color: AppTheme.primary,
                barWidth: 2.5,
                isStrokeCapRound: true,
                dotData: FlDotData(
                  show: true,
                  checkToShowDot: (spot, _) => spot.x == lastX,
                  getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                    radius: 5,
                    color: AppTheme.primary,
                    strokeColor: Colors.white,
                    strokeWidth: 2,
                  ),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    colors: [
                      AppTheme.primary.withAlpha(46),
                      AppTheme.primary.withAlpha(0),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
