import 'package:expensetracker/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Colour family of a [BannerCard].
enum BannerTone {
  /// Neutral information.
  info,

  /// Something needs attention soon.
  warning,

  /// Something is wrong.
  danger,

  /// Good news.
  success,
}

/// An inline banner: icon, title, message, optional action and dismiss.
class BannerCard extends StatelessWidget {
  /// Creates a banner.
  const BannerCard({
    required this.icon,
    required this.title,
    required this.message,
    this.tone = BannerTone.info,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    super.key,
  });

  /// Leading icon.
  final IconData icon;

  /// Bold first line.
  final String title;

  /// Explanation.
  final String message;

  /// Colour family.
  final BannerTone tone;

  /// Label of the action button (shown when [onAction] is set).
  final String? actionLabel;

  /// Action callback.
  final VoidCallback? onAction;

  /// Dismiss callback; shows a close button when set.
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final (accent, container) = switch (tone) {
      BannerTone.info => (colors.info, colors.surfaceMuted),
      BannerTone.warning => (colors.warning, colors.warningContainer),
      BannerTone.danger => (colors.danger, colors.dangerContainer),
      BannerTone.success => (colors.success, colors.successContainer),
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 10),
      decoration: BoxDecoration(
        color: container,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                if (actionLabel != null && onAction != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: onAction,
                      style: TextButton.styleFrom(
                        foregroundColor: accent,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(actionLabel!),
                    ),
                  ),
              ],
            ),
          ),
          if (onDismiss != null)
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: colors.textSecondary,
              ),
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}
