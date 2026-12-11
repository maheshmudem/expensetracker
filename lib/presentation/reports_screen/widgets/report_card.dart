import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';

/// Rounded surface card every Analytics section sits in.
class ReportCard extends StatelessWidget {
  /// Creates a card around [child].
  const ReportCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    super.key,
  });

  /// Card content.
  final Widget child;

  /// Inner padding.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Card shown while a section's data is loading.
class ReportLoadingCard extends StatelessWidget {
  /// Creates a placeholder of the given [height].
  const ReportLoadingCard({required this.height, super.key});

  /// Height of the placeholder content.
  final double height;

  @override
  Widget build(BuildContext context) {
    return ReportCard(
      child: SizedBox(
        height: height,
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      ),
    );
  }
}

/// Card shown when a section's data could not be loaded.
class ReportErrorCard extends StatelessWidget {
  /// Creates the card with a short [message].
  const ReportErrorCard({required this.message, super.key});

  /// What could not be loaded.
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ReportCard(
      child: SizedBox(
        width: double.infinity,
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: AppFonts.ibmPlexSans(
            fontSize: 13,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }
}
