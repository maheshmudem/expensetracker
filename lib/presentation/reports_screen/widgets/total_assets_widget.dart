import 'dart:math' as math;

import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/report_card.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Net worth with an animated bar split into cash, savings and investments.
class TotalAssetsWidget extends ConsumerWidget {
  /// Creates the section.
  const TotalAssetsWidget({super.key});

  /// Resolution of the bar: flex units shared between the segments.
  static const int _barUnits = 1000;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(assetsProvider)
        .when(
          loading: () => const ReportLoadingCard(height: 70),
          error: (_, _) =>
              const ReportErrorCard(message: 'Could not load assets.'),
          data: (assets) => _buildCard(context, ref, assets),
        );
  }

  List<(AccountType, Color, String)> _segments(AppColors colors) => [
    (AccountType.cash, colors.info, 'Cash'),
    (AccountType.savings, colors.warning, 'Savings'),
    (AccountType.investment, colors.brand, 'Invest'),
  ];

  /// Coloured segments sized by each positive balance, grown by [progress].
  ///
  /// The rest of the bar is neutral. With nothing positive to split (total
  /// zero or negative) the whole bar stays neutral.
  List<Widget> _buildSegments(
    AppColors colors,
    List<(AccountType, Color, String)> segments,
    AssetTotals assets,
    double progress,
  ) {
    final positives = [
      for (final (type, _, _) in segments) math.max(assets.of(type), 0),
    ];
    final positiveSum = positives.fold(0, (a, b) => a + b);
    final children = <Widget>[];
    var used = 0;
    if (assets.totalMinor > 0 && positiveSum > 0) {
      for (var i = 0; i < segments.length; i++) {
        final flex = (positives[i] / positiveSum * _barUnits * progress)
            .round();
        if (flex <= 0) continue;
        used += flex;
        children.add(
          Expanded(
            flex: flex,
            child: Container(color: segments[i].$2),
          ),
        );
      }
    }
    if (used < _barUnits) {
      children.add(
        Expanded(
          flex: _barUnits - used,
          child: Container(color: colors.outlineMuted),
        ),
      );
    }
    return children;
  }

  Widget _buildCard(BuildContext context, WidgetRef ref, AssetTotals assets) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final segments = _segments(colors);

    return ReportCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total Assets',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedMoney(
                    minor: assets.totalMinor,
                    formatter: money,
                    textKey: const Key('report_assets_total'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Animated segmented progress bar
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: motion.long,
            curve: AppMotion.standard,
            builder: (_, progress, _) => ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: _buildSegments(colors, segments, assets, progress),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Legend row
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              for (final (type, color, label) in segments)
                _AssetLegendChip(
                  color: color,
                  label: label,
                  amount: money.formatWhole(assets.of(type)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AssetLegendChip extends StatelessWidget {
  const _AssetLegendChip({
    required this.color,
    required this.label,
    required this.amount,
  });

  final Color color;
  final String label;
  final String amount;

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
            fontWeight: FontWeight.w500,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          amount,
          key: Key('report_assets_$label'),
          style: AppFonts.ibmPlexSans(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
