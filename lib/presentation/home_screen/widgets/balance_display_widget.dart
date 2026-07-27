import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../theme/app_theme.dart';

class BalanceDisplayWidget extends StatelessWidget {
  final double totalBalance;
  final double changePercent;
  final double changeAmount;

  const BalanceDisplayWidget({
    super.key,
    required this.totalBalance,
    required this.changePercent,
    required this.changeAmount,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPositive = changePercent >= 0;

    return Column(
      children: [
        // Account chip selector — pill shape, skeleton extracted
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(100),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(20),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Main Account',
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: isPositive ? AppTheme.success : AppTheme.error,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Change indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isPositive
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 14,
              color: isPositive ? AppTheme.success : AppTheme.error,
            ),
            const SizedBox(width: 3),
            Text(
              '${changeAmount.toStringAsFixed(2)}%  ▲${changePercent.toStringAsFixed(2)}%',
              style: GoogleFonts.ibmPlexSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF777777),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Large balance — skeleton extracted: centered, dominant
        RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: '\$${totalBalance.toInt().toString()}',
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 44,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: -1,
                ),
              ),
              TextSpan(
                text:
                    '.${((totalBalance % 1) * 100).toInt().toString().padLeft(2, '0')}',
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 28,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFF888888),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
