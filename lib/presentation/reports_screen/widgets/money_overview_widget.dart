import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../theme/app_theme.dart';

class MoneyOverviewWidget extends StatelessWidget {
  const MoneyOverviewWidget({super.key});

  // Income bar chart data — realistic monthly bars
  List<BarChartGroupData> _buildIncomeGroups(Color color) {
    final values = [980.0, 1120.0, 760.0, 1340.0, 890.0, 1120.0];
    return List.generate(
      values.length,
      (i) => BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: values[i],
            color: i == 1 || i == 5 ? color : color.withAlpha(102),
            width: 12,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ],
      ),
    );
  }

  // Net cashflow line data
  List<FlSpot> _buildCashflowSpots() {
    return const [
      FlSpot(0, 120),
      FlSpot(1, -45),
      FlSpot(2, 210),
      FlSpot(3, -80),
      FlSpot(4, 95),
      FlSpot(5, -45),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Skeleton extracted: 2-col uniform grid — each card: label + large amount + mini chart
    return Row(
      children: [
        Expanded(
          child: _OverviewCard(
            label: 'Income',
            amount: '\$1,120.00',
            isPositive: true,
            chart: _buildIncomeChart(context, theme),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _OverviewCard(
            label: 'Net Cashflow',
            amount: '-\$45.34',
            isPositive: false,
            chart: _buildCashflowChart(context, theme),
          ),
        ),
      ],
    );
  }

  Widget _buildIncomeChart(BuildContext context, ThemeData theme) {
    return SizedBox(
      height: 80,
      child: BarChart(
        BarChartData(
          maxY: 1500,
          barGroups: _buildIncomeGroups(AppTheme.primary),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          barTouchData: BarTouchData(enabled: false),
        ),
      ),
    );
  }

  Widget _buildCashflowChart(BuildContext context, ThemeData theme) {
    final spots = _buildCashflowSpots();
    return SizedBox(
      height: 80,
      child: LineChart(
        LineChartData(
          minY: -150,
          maxY: 300,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: const FlTitlesData(show: false),
          lineTouchData: LineTouchData(enabled: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.3,
              color: AppTheme.success,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  colors: [
                    AppTheme.success.withAlpha(38),
                    AppTheme.success.withAlpha(0),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
            // Negative region line
            LineChartBarData(
              spots: spots.map((s) => FlSpot(s.x, s.y < 0 ? s.y : 0)).toList(),
              isCurved: true,
              color: AppTheme.error,
              barWidth: 2,
              dotData: const FlDotData(show: false),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final String label;
  final String amount;
  final bool isPositive;
  final Widget chart;

  const _OverviewCard({
    required this.label,
    required this.amount,
    required this.isPositive,
    required this.chart,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(13),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.ibmPlexSans(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            amount,
            style: GoogleFonts.ibmPlexSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isPositive ? theme.colorScheme.onSurface : AppTheme.error,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 12),
          chart,
        ],
      ),
    );
  }
}
