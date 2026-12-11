import 'package:clock/clock.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Maximum tag pills shown on a single row before collapsing into `+N`.
const int _maxVisibleTags = 3;

/// One transaction row: category icon, title and time, amount, category and
/// optional tag, receipt and recurring badges.
///
/// Used by Home ("Recent Transactions") and the history screen so both
/// always look the same. Pass [heroTag] only from a single route at a time so
/// overlapping routes (such as Home under Transactions) never collide.
class TransactionTile extends ConsumerWidget {
  /// Creates a row for [transaction]; [onTap] usually opens the edit form.
  const TransactionTile({
    required this.transaction,
    this.onTap,
    this.heroTag,
    super.key,
  });

  /// The transaction to show.
  final TransactionEntry transaction;

  /// Called when the row is tapped.
  final VoidCallback? onTap;

  /// Optional Hero tag for the category icon circle.
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final isCredit = transaction.isCredit;
    final isTransfer = transaction.type == TransactionType.transfer;
    final color = transaction.color;

    final amount = switch (transaction.type) {
      TransactionType.income => '+${money.format(transaction.amountMinor)}',
      TransactionType.expense => '-${money.format(transaction.amountMinor)}',
      TransactionType.transfer => money.format(transaction.amountMinor),
    };

    Widget iconBadge = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(
        isTransfer
            ? Icons.swap_horiz_rounded
            : CategoryIcons.of(transaction.iconKey),
        size: 20,
        color: color,
      ),
    );
    if (heroTag != null) {
      iconBadge = Hero(tag: heroTag!, child: iconBadge);
    }

    final hasReceipt = transaction.attachmentCount > 0;
    final isRecurring = transaction.recurringId != null;
    final tags = transaction.tags;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      splashColor: colors.brandContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            iconBadge,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          LocalDate.relativeLabel(
                            transaction.occurredAt,
                            clock.now(),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                      if (hasReceipt) ...[
                        const SizedBox(width: 5),
                        Tooltip(
                          message: 'Has receipt',
                          child: Semantics(
                            label: 'Has receipt',
                            child: Icon(
                              Icons.attach_file_rounded,
                              size: 14,
                              color: colors.textTertiary,
                            ),
                          ),
                        ),
                      ],
                      if (isRecurring) ...[
                        const SizedBox(width: 4),
                        Tooltip(
                          message: 'Recurring',
                          child: Semantics(
                            label: 'Recurring',
                            child: Icon(
                              Icons.repeat_rounded,
                              size: 14,
                              color: colors.textTertiary,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _TagChipRow(tags: tags),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amount,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isCredit ? colors.success : colors.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isCredit
                        ? colors.successContainer
                        : colors.surfaceMuted,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    transaction.subtitle,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: isCredit ? colors.success : colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TagChipRow extends StatelessWidget {
  const _TagChipRow({required this.tags});

  final List<Tag> tags;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final visible = tags.take(_maxVisibleTags).toList();
    final overflow = tags.length - visible.length;

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final tag in visible)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: tag.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 96),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: tag.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      tag.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (overflow > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surfaceMuted,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '+$overflow',
              style: AppFonts.ibmPlexSans(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: colors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }
}
