import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';

/// Bottom sheet that sets or removes the monthly limit of one category.
///
/// Saves through the budget repository and closes itself. A failed save
/// closes the sheet and reports the reason in a SnackBar.
class EditLimitSheet extends ConsumerStatefulWidget {
  /// Creates the sheet for [status] in [month].
  const EditLimitSheet({required this.status, required this.month, super.key});

  /// The category being edited with its current limit and spending.
  final CategoryBudgetStatus status;

  /// The month from which the new limit applies.
  final YearMonth month;

  @override
  ConsumerState<EditLimitSheet> createState() => _EditLimitSheetState();
}

class _EditLimitSheetState extends ConsumerState<EditLimitSheet> {
  static const List<int> _quickAmounts = [100, 200, 300, 500, 1000];

  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final status = widget.status;
    _controller = TextEditingController(
      text: status.hasBudget
          ? ref.read(moneyFormatterProvider).formatPlain(status.limit)
          : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final money = ref.read(moneyFormatterProvider);
    final limitMinor = MoneyParser.tryParse(
      _controller.text,
      decimalDigits: money.currency.decimalDigits,
    );
    if (limitMinor == null) {
      setState(() => _error = 'Enter a valid amount');
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final result = await ref
        .read(budgetRepositoryProvider)
        .setLimit(
          categoryId: widget.status.category.id,
          month: widget.month,
          limitMinor: limitMinor,
        );
    if (!mounted) return;
    navigator.pop();
    final failure = result.failureOrNull;
    if (failure != null) {
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final money = ref.watch(moneyFormatterProvider);
    final symbol = money.currency.symbol;
    final status = widget.status;
    final category = status.category;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(5.w, 2.h, 5.w, 3.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.outlineLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            SizedBox(height: 2.h),

            // Category header
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: category.color.withAlpha(20),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    CategoryIcons.of(category.iconKey),
                    color: category.color,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1A1A1A),
                        ),
                      ),
                      Text(
                        'Current spend: ${money.format(status.spentMinor)}',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 12,
                          color: const Color(0xFF777777),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 2.5.h),

            Text(
              'Monthly Limit',
              style: AppFonts.ibmPlexSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF444444),
              ),
            ),
            SizedBox(height: 1.h),

            TextField(
              key: const Key('budget_limit_field'),
              controller: _controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              autofocus: true,
              style: AppFonts.ibmPlexSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1A1A1A),
              ),
              decoration: InputDecoration(
                prefixText: '$symbol ',
                prefixStyle: AppFonts.ibmPlexSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
                hintText: '0',
                helperText:
                    'Applies from ${widget.month.longLabel}. '
                    'Enter 0 to remove the limit.',
                helperMaxLines: 2,
                errorText: _error,
                filled: true,
                fillColor: AppTheme.surfaceVariantLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.primary,
                    width: 2,
                  ),
                ),
              ),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _save(),
            ),

            SizedBox(height: 1.h),

            // Quick amount chips
            Wrap(
              spacing: 8,
              children: [
                for (final amount in _quickAmounts)
                  ActionChip(
                    label: Text('$symbol$amount'),
                    onPressed: () {
                      _controller.text = amount.toString();
                      setState(() => _error = null);
                    },
                    backgroundColor: AppTheme.surfaceVariantLight,
                    labelStyle: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.primary,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: const BorderSide(color: AppTheme.outlineLight),
                    ),
                  ),
              ],
            ),

            SizedBox(height: 2.h),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: const BorderSide(color: AppTheme.outlineLight),
                    ),
                    child: Text(
                      'Cancel',
                      style: AppFonts.ibmPlexSans(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF555555),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _saving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      'Save Limit',
                      style: AppFonts.ibmPlexSans(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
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
