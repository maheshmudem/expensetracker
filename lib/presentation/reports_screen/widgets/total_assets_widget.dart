import 'dart:math' as math;

import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/report_card.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Net worth with a bar split into cash, savings and investments.
class TotalAssetsWidget extends ConsumerStatefulWidget {
  /// Creates the section.
  const TotalAssetsWidget({super.key});

  @override
  ConsumerState<TotalAssetsWidget> createState() => _TotalAssetsWidgetState();
}

class _TotalAssetsWidgetState extends ConsumerState<TotalAssetsWidget>
    with SingleTickerProviderStateMixin {
  /// Segment colour and legend label per account type, in bar order.
  static const List<(AccountType, Color, String)> _segments = [
    (AccountType.cash, AppTheme.secondary, 'Cash'),
    (AccountType.savings, Color(0xFFEC407A), 'Savings'),
    (AccountType.investment, Color(0xFFA5D6A7), 'Invest'),
  ];

  /// Resolution of the bar: flex units shared between the segments.
  static const int _barUnits = 1000;

  late AnimationController _barCtrl;
  late Animation<double> _barAnim;

  @override
  void initState() {
    super.initState();
    _barCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _barAnim = CurvedAnimation(parent: _barCtrl, curve: Curves.easeOutCubic);
    _barCtrl.forward();
  }

  @override
  void dispose() {
    _barCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ref
        .watch(assetsProvider)
        .when(
          loading: () => const ReportLoadingCard(height: 70),
          error: (_, _) =>
              const ReportErrorCard(message: 'Could not load assets.'),
          data: _buildCard,
        );
  }

  /// Coloured segments sized by each positive balance, grown by [progress].
  ///
  /// The rest of the bar is neutral. With nothing positive to split (total
  /// zero or negative) the whole bar stays neutral.
  List<Widget> _buildSegments(AssetTotals assets, double progress) {
    final positives = [
      for (final (type, _, _) in _segments) math.max(assets.of(type), 0),
    ];
    final positiveSum = positives.fold(0, (a, b) => a + b);
    final children = <Widget>[];
    var used = 0;
    if (assets.totalMinor > 0 && positiveSum > 0) {
      for (var i = 0; i < _segments.length; i++) {
        final flex = (positives[i] / positiveSum * _barUnits * progress)
            .round();
        if (flex <= 0) continue;
        used += flex;
        children.add(
          Expanded(
            flex: flex,
            child: Container(color: _segments[i].$2),
          ),
        );
      }
    }
    if (used < _barUnits) {
      children.add(
        Expanded(
          flex: _barUnits - used,
          child: Container(color: AppTheme.outlineVariantLight),
        ),
      );
    }
    return children;
  }

  Widget _buildCard(AssetTotals assets) {
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);

    // Label+amount row + segmented progress bar + legend chips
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
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    money.format(assets.totalMinor),
                    key: const Key('report_assets_total'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Segmented progress bar
          AnimatedBuilder(
            animation: _barAnim,
            builder: (_, _) => ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: SizedBox(
                height: 10,
                child: Row(children: _buildSegments(assets, _barAnim.value)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Legend row
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (type, color, label) in _segments)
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
            color: const Color(0xFF888888),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          amount,
          key: Key('report_assets_$label'),
          style: AppFonts.ibmPlexSans(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF555555),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
