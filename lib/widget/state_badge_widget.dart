import 'package:flutter/material.dart';
import 'package:expensetracker/theme/app_fonts.dart';

import '../theme/app_theme.dart';

enum BadgeStatus { success, warning, error, neutral, info }

class StatusBadgeWidget extends StatelessWidget {
  final String label;
  final BadgeStatus status;

  const StatusBadgeWidget({
    super.key,
    required this.label,
    this.status = BadgeStatus.neutral,
  });

  Color _bgColor() {
    switch (status) {
      case BadgeStatus.success:
        return AppTheme.success.withAlpha(31);
      case BadgeStatus.warning:
        return AppTheme.warning.withAlpha(31);
      case BadgeStatus.error:
        return AppTheme.error.withAlpha(31);
      case BadgeStatus.info:
        return AppTheme.secondary.withAlpha(31);
      case BadgeStatus.neutral:
        return const Color(0xFFF0F0F0);
    }
  }

  Color _textColor() {
    switch (status) {
      case BadgeStatus.success:
        return AppTheme.success;
      case BadgeStatus.warning:
        return AppTheme.warning;
      case BadgeStatus.error:
        return AppTheme.error;
      case BadgeStatus.info:
        return AppTheme.secondary;
      case BadgeStatus.neutral:
        return const Color(0xFF555555);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: _bgColor(),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: AppFonts.ibmPlexSans(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: _textColor(),
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
