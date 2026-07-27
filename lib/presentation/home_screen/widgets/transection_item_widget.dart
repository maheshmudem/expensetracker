import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../home_screen.dart';
import '../../../theme/app_theme.dart';

class TransactionItemWidget extends StatelessWidget {
  final TransactionModel transaction;

  const TransactionItemWidget({super.key, required this.transaction});

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inDays == 0) {
      return 'Today · ${DateFormat('h:mm a').format(date)}';
    } else if (diff.inDays == 1) {
      return 'Yesterday · ${DateFormat('h:mm a').format(date)}';
    }
    return DateFormat('MMM d · h:mm a').format(date);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCredit = transaction.isCredit;

    // Skeleton extracted: Row — circular icon | title+subtitle | amount+sub
    return InkWell(
      onTap: () {},
      borderRadius: BorderRadius.circular(16),
      splashColor: AppTheme.primaryContainer.withAlpha(77),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            // Circular icon container
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: transaction.iconColor.withAlpha(31),
                shape: BoxShape.circle,
              ),
              child: Icon(
                _iconFromName(transaction.categoryIcon),
                size: 20,
                color: transaction.iconColor,
              ),
            ),
            const SizedBox(width: 12),
            // Title + subtitle column
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.merchant,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDate(transaction.date),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Amount column
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isCredit ? '+' : '-'}\$${transaction.amount.toStringAsFixed(2)}',
                  style: GoogleFonts.ibmPlexSans(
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
                    transaction.category,
                    style: GoogleFonts.ibmPlexSans(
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

  IconData _iconFromName(String name) {
    switch (name) {
      case 'shopping_basket':
        return Icons.shopping_basket_rounded;
      case 'directions_car':
        return Icons.directions_car_rounded;
      case 'play_circle':
        return Icons.play_circle_rounded;
      case 'account_balance':
        return Icons.account_balance_rounded;
      case 'local_pharmacy':
        return Icons.local_pharmacy_rounded;
      case 'local_cafe':
        return Icons.local_cafe_rounded;
      default:
        return Icons.receipt_rounded;
    }
  }
}
