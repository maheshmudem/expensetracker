import 'dart:math' as math;

import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 14-day sparkline of the total balance, one point per day.
class HomeChartWidget extends ConsumerWidget {
  /// Creates the chart for [points] (oldest first).
  ///
  /// When [onGradient] is true (the default, inside the Hero balance card),
  /// the sparkline is drawn in `colors.onBrand` with a translucent glow below.
  const HomeChartWidget({
    super.key,
    required this.points,
    this.onGradient = true,
    this.height = 92,
  });

  /// Daily balances to plot.
  final List<BalancePoint> points;

  /// Whether the chart sits on the green hero gradient.
  final bool onGradient;

  /// Vertical height of the sparkline.
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final money = ref.watch(moneyFormatterProvider);
    if (points.isEmpty) return SizedBox(height: height);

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
        ? range * 0.2
        : math.max(highest.abs() * 0.1, 1.0);
    final lastX = spots.last.x;

    final lineColor = onGradient ? colors.onBrand : colors.brand;
    final dotStroke = onGradient ? colors.heroStart : colors.surface;
    final tooltipBg = onGradient ? colors.surfaceRaised : colors.textPrimary;
    final tooltipFg = onGradient ? colors.textPrimary : colors.surface;

    return SizedBox(
      height: height,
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
              tooltipBgColor: tooltipBg,
              tooltipRoundedRadius: 10,
              getTooltipItems: (touchedSpots) => touchedSpots
                  .map(
                    (s) => LineTooltipItem(
                      money.format(
                        points[s.spotIndex.clamp(0, points.length - 1)]
                            .balanceMinor,
                      ),
                      TextStyle(
                        color: tooltipFg,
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
              color: lineColor,
              barWidth: 2.5,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                checkToShowDot: (spot, _) => spot.x == lastX,
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 4.5,
                  color: lineColor,
                  strokeColor: dotStroke,
                  strokeWidth: 2,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [
                    lineColor.withValues(alpha: onGradient ? 0.26 : 0.18),
                    lineColor.withValues(alpha: 0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ],
        ),
        duration: motion.long,
        curve: AppMotion.standard,
      ),
    );
  }
}
