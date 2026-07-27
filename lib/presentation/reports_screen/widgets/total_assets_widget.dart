import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../theme/app_theme.dart';

class TotalAssetsWidget extends StatefulWidget {
  const TotalAssetsWidget({super.key});

  @override
  State<TotalAssetsWidget> createState() => _TotalAssetsWidgetState();
}

class _TotalAssetsWidgetState extends State<TotalAssetsWidget>
    with SingleTickerProviderStateMixin {
  // TODO: Replace with [Riverpod/Bloc] for production
  late AnimationController _barCtrl;
  late Animation<double> _barAnim;

  // Asset allocation data
  static const double _cash = 2450.0;
  static const double _savings = 8920.0;
  static const double _investments = 3840.0;
  static const double _total = _cash + _savings + _investments;

  @override
  void initState() {
    super.initState();
    _barCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _barAnim = CurvedAnimation(parent: _barCtrl, curve: Curves.easeOutCubic);
    Future.microtask(() => _barCtrl.forward());
  }

  @override
  void dispose() {
    _barCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Skeleton extracted: label+amount row + segmented progress bar + legend chips
    return Container(
      padding: const EdgeInsets.all(20),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total Assets',
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(
                '\$${_total.toStringAsFixed(2)}',
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Segmented progress bar — skeleton extracted
          AnimatedBuilder(
            animation: _barAnim,
            builder: (_, __) => ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    Expanded(
                      flex: ((_cash / _total) * 100 * _barAnim.value).round(),
                      child: Container(color: AppTheme.secondary),
                    ),
                    Expanded(
                      flex: ((_savings / _total) * 100 * _barAnim.value)
                          .round(),
                      child: Container(color: const Color(0xFFEC407A)),
                    ),
                    Expanded(
                      flex: ((_investments / _total) * 100 * _barAnim.value)
                          .round(),
                      child: Container(color: const Color(0xFFA5D6A7)),
                    ),
                    if (_barAnim.value < 1.0)
                      Expanded(
                        flex: (100 * (1 - _barAnim.value)).round().clamp(
                          0,
                          100,
                        ),
                        child: Container(color: AppTheme.outlineVariantLight),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Legend row — skeleton extracted
          Row(
            children: [
              _AssetLegendChip(
                color: AppTheme.secondary,
                label: 'Cash',
                amount: '\$${_cash.toStringAsFixed(0)}',
              ),
              const SizedBox(width: 8),
              _AssetLegendChip(
                color: const Color(0xFFEC407A),
                label: 'Savings',
                amount: '\$${_savings.toStringAsFixed(0)}',
              ),
              const SizedBox(width: 8),
              _AssetLegendChip(
                color: const Color(0xFFA5D6A7),
                label: 'Invest',
                amount: '\$${_investments.toStringAsFixed(0)}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AssetLegendChip extends StatelessWidget {
  final Color color;
  final String label;
  final String amount;

  const _AssetLegendChip({
    required this.color,
    required this.label,
    required this.amount,
  });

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
          style: GoogleFonts.ibmPlexSans(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF888888),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          amount,
          style: GoogleFonts.ibmPlexSans(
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
