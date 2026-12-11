import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';

enum BadgeStatus { success, warning, error, neutral, info }

class StatusBadgeWidget extends StatelessWidget {
  final String label;
  final BadgeStatus status;

  const StatusBadgeWidget({
    super.key,
    required this.label,
    this.status = BadgeStatus.neutral,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (bgColor, textColor) = switch (status) {
      BadgeStatus.success => (colors.successContainer, colors.success),
      BadgeStatus.warning => (colors.warningContainer, colors.warning),
      BadgeStatus.error => (colors.dangerContainer, colors.danger),
      BadgeStatus.info => (colors.info.withValues(alpha: 0.14), colors.info),
      BadgeStatus.neutral => (colors.surfaceMuted, colors.textSecondary),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: AppFonts.ibmPlexSans(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: textColor,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
