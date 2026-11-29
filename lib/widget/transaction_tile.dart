import 'package:clock/clock.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One transaction row: category icon, title and time, amount and category.
///
/// Used by Home ("Recent Transactions") and the history screen so both
/// always look the same.
class TransactionTile extends ConsumerWidget {
  /// Creates a row for [transaction]; [onTap] usually opens the edit form.
  const TransactionTile({required this.transaction, this.onTap, super.key});

  /// The transaction to show.
  final TransactionEntry transaction;

  /// Called when the row is tapped.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final isCredit = transaction.isCredit;
    final isTransfer = transaction.type == TransactionType.transfer;
    final color = transaction.color;

    final amount = switch (transaction.type) {
      TransactionType.income => '+${money.format(transaction.amountMinor)}',
      TransactionType.expense => '-${money.format(transaction.amountMinor)}',
      TransactionType.transfer => money.format(transaction.amountMinor),
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      splashColor: AppTheme.primaryContainer.withAlpha(77),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withAlpha(31),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isTransfer
                    ? Icons.swap_horiz_rounded
                    : CategoryIcons.of(transaction.iconKey),
                size: 20,
                color: color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    LocalDate.relativeLabel(
                      transaction.occurredAt,
                      clock.now(),
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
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
                    color: isCredit
                        ? AppTheme.success
                        : theme.colorScheme.onSurface,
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
                        ? AppTheme.success.withAlpha(26)
                        : AppTheme.outlineVariantLight,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    transaction.subtitle,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: isCredit
                          ? AppTheme.success
                          : theme.colorScheme.onSurfaceVariant,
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
