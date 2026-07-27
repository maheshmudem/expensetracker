import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../home_screen.dart';
import '../../../theme/app_theme.dart';

class HomeChartWidget extends StatelessWidget {
  final List<TransactionModel> transactions;

  const HomeChartWidget({super.key, required this.transactions});

  List<FlSpot> _buildSpots() {
    // Realistic balance trend over last 14 days
    return const [
      FlSpot(0, 4820),
      FlSpot(1, 4650),
      FlSpot(2, 4890),
      FlSpot(3, 4720),
      FlSpot(4, 5100),
      FlSpot(5, 4980),
      FlSpot(6, 5340),
      FlSpot(7, 5180),
      FlSpot(8, 5620),
      FlSpot(9, 5450),
      FlSpot(10, 5890),
      FlSpot(11, 6120),
      FlSpot(12, 5980),
      FlSpot(13, 6631),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spots = _buildSpots();

    return SizedBox(
      height: 160,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 0),
        child: LineChart(
          LineChartData(
            minY: 4000,
            maxY: 7200,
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
                        '\$${s.y.toStringAsFixed(0)}',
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
                color: AppTheme.primary,
                barWidth: 2.5,
                isStrokeCapRound: true,
                dotData: FlDotData(
                  show: true,
                  checkToShowDot: (spot, _) => spot.x == 13,
                  getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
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